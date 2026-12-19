// Master game loop, 120Hz fixed-step simulation, Cup/TimeAttack/Elimination modes, and persistence
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const {
    League,
    LEAGUE_NAMES,
    LeagueRules,
    CameraViewMode,
    RaceMode,
    ItemKind,
    ITEM_META,
    GameMath,
    VisualConstants,
    TRACK_DEFS,
    CUPS,
    ZONE_THEMES,
    buildTrack,
    getTrackDef,
    getCup,
    SHIP_SPECS,
    SHIP_LIVERIES,
    getShipSpec,
    getLivery,
    ShipState,
    ShipPhysics,
    RaceCombat,
    AI_PILOT_PROFILES,
    AIDriver,
    NiteloreAudio,
    Renderer3D,
  } = NL;

  const SAVE_KEY = 'nitelore_galaxy_save_v1';
  const GP_POINTS = [10, 6, 4, 3, 2, 1];
  const GP_PAYOUTS = [140, 100, 75, 55, 40, 25];

  const GameState = {
    ATTRACT: 'ATTRACT',
    GARAGE: 'GARAGE',
    COUNTDOWN: 'COUNTDOWN',
    RACING: 'RACING',
    PAUSED: 'PAUSED',
    FINISHED: 'FINISHED',
    CUP_STANDINGS: 'CUP_STANDINGS',
  };

  class NiteloreGame {
    constructor(canvas, ui) {
      this.canvas = canvas;
      this.ui = ui;
      this.renderer = canvas ? new Renderer3D(canvas) : null;
      this.audio = new NiteloreAudio();
      this.combat = new RaceCombat();

      this.save = this.loadSave();
      this.state = GameState.ATTRACT;

      // Active session config
      this.mode = RaceMode.QuickRace;
      this.league = this.save.league;
      this.mirrored = this.save.mirrored;
      this.activeCup = null;
      this.cupRaceIndex = 0;
      this.cupScores = [];

      // Active race entities
      this.track = null;
      this.ships = [];
      this.playerShip = null;
      this.raceTime = 0;
      this.countdownTimer = 0;
      this.lastCountdownDigit = 4;
      this.totalLaps = 3;
      this.elimLapCount = 0;
      this.lastRaceSummary = null;

      // Time Attack Ghost (10 Hz recording/playback)
      this.ghostRecording = [];
      this.ghostRecordAccum = 0;
      this.ghostPlayback = null;
      this.ghostCursor = null;

      // Simulation loop timing
      this.simAccum = 0;
      this.wallTime = 0;
      this.lastFrameTs = 0;
      this.rafId = null;

      // Live input state
      this.keys = new Set();
      this.touchInput = {
        left: false,
        right: false,
        boost: false,
        fire: false,
        airbrakeLeft: false,
        airbrakeRight: false,
        brake: false,
      };
      this.fireLatch = false;
      this.boostLatch = false;

      if (this.renderer) {
        this.renderer.cameraMode = this.save.cameraMode;
      }
      this.audio.setMusicEnabled(this.save.musicEnabled);
      this.audio.setSfxEnabled(this.save.sfxEnabled);
    }

    // =========================================================================
    // Persistent Save Management
    // =========================================================================
    loadSave() {
      const defaults = {
        credits: 300,
        unlockedShips: ['vector'],
        selectedShip: 'vector',
        selectedLivery: 'cyber_cyan',
        league: League.F6000,
        mirrored: false,
        autoAccel: true,
        cameraMode: CameraViewMode.Chase,
        musicEnabled: true,
        sfxEnabled: true,
        bestTimes: {},
        bestGhosts: {},
        medals: {},
        cupTrophies: {},
      };
      try {
        if (typeof localStorage === 'undefined') return defaults;
        const raw = localStorage.getItem(SAVE_KEY);
        if (!raw) return defaults;
        const parsed = JSON.parse(raw);
        return { ...defaults, ...parsed };
      } catch (_) {
        return defaults;
      }
    }

    persistSave() {
      try {
        if (typeof localStorage === 'undefined') return;
        localStorage.setItem(SAVE_KEY, JSON.stringify(this.save));
      } catch (_) {}
    }

    recordKey(trackId, league, mirrored) {
      return `${trackId}_${league}_${mirrored ? 'M' : 'N'}`;
    }

    // =========================================================================
    // Lifecycle & Attract Demo Setup
    // =========================================================================
    start() {
      this._bindInputs();
      this.startAttractDemo('neon_vale');
      this.lastFrameTs = performance.now();
      const loop = (ts) => {
        const dt = Math.min(0.05, Math.max(0.001, (ts - this.lastFrameTs) / 1000));
        this.lastFrameTs = ts;
        this.tick(dt);
        this.rafId = requestAnimationFrame(loop);
      };
      this.rafId = requestAnimationFrame(loop);
    }

    startAttractDemo(trackId = 'neon_vale') {
      this.state = GameState.ATTRACT;
      this.mode = RaceMode.QuickRace;
      this.track = buildTrack(trackId, false);
      this.totalLaps = 99;
      this._spawnGrid(true);
      this.raceTime = 0;
      this.combat.reset();
      if (this.renderer) {
        this.renderer.loadTrack(this.track);
        this.renderer.resetCamera(this.ships[0]);
      }
      this.audio.setMusicIntensity(0.38, TRACK_DEFS.findIndex((t) => t.id === trackId));
      this.audio.updateEngine(null, false);
      if (this.ui) this.ui.onStateChange(this.state);
    }

    enterGarage() {
      this.state = GameState.GARAGE;
      this.garagePreviewShipId = this.save.selectedShip;
      this.audio.setMusicIntensity(0.30, 1);
      this.audio.updateEngine(null, false);
      if (this.ui) this.ui.onStateChange(this.state);
    }

    // =========================================================================
    // Race Launchers (Quick Race, Grand Prix Cup, Time Attack, Elimination)
    // =========================================================================
    startQuickRace(trackId, mode = RaceMode.QuickRace) {
      this.audio.init();
      this.mode = mode;
      this.activeCup = null;
      this._launchTrack(trackId);
    }

    startCup(cupId) {
      this.audio.init();
      this.mode = RaceMode.GrandPrix;
      this.activeCup = getCup(cupId);
      this.cupRaceIndex = 0;

      // Initialize championship points table across all 6 pilots
      const playerSpec = getShipSpec(this.save.selectedShip);
      this.cupScores = [
        { id: 'player', name: 'YOU', shipName: playerSpec.name, isPlayer: true, points: 0, lastPoints: 0, lastRank: 1 },
      ];
      const aiSpecs = SHIP_SPECS.filter((s) => s.id !== playerSpec.id).slice(0, 5);
      for (let i = 0; i < 5; i++) {
        this.cupScores.push({
          id: `ai_${i}`,
          name: AI_PILOT_PROFILES[i].name,
          shipName: aiSpecs[i % aiSpecs.length].name,
          isPlayer: false,
          points: 0,
          lastPoints: 0,
          lastRank: i + 2,
        });
      }
      this._launchTrack(this.activeCup.trackIds[0]);
    }

    advanceCupRace() {
      if (!this.activeCup) return;
      this.cupRaceIndex++;
      if (this.cupRaceIndex < this.activeCup.trackIds.length) {
        this._launchTrack(this.activeCup.trackIds[this.cupRaceIndex]);
      } else {
        this.startAttractDemo(this.activeCup.trackIds[0]);
      }
    }

    restartRace() {
      if (!this.track) return;
      this._launchTrack(this.track.def.id);
    }

    _launchTrack(trackId) {
      this.track = buildTrack(trackId, this.mirrored);
      const isTimeAttack = this.mode === RaceMode.TimeAttack;
      const isElim = this.mode === RaceMode.Elimination;

      this.totalLaps = isElim ? 5 : this.track.laps;
      this.elimLapCount = 0;
      this.raceTime = 0;
      this.simAccum = 0;
      this.countdownTimer = 3.2;
      this.lastCountdownDigit = 4;
      this.lastRaceSummary = null;
      this.combat.reset();

      // Ghost setup for Time Attack
      this.ghostRecording = [];
      this.ghostRecordAccum = 0;
      const rKey = this.recordKey(this.track.def.id, this.league, this.mirrored);
      this.ghostPlayback = isTimeAttack && this.save.bestGhosts[rKey] ? this.save.bestGhosts[rKey] : null;
      this.ghostCursor = null;

      this._spawnGrid(false);
      this.state = GameState.COUNTDOWN;

      if (this.renderer) {
        this.renderer.loadTrack(this.track);
        this.renderer.resetCamera(this.playerShip);
      }
      const trackIdx = TRACK_DEFS.findIndex((t) => t.id === trackId);
      this.audio.setMusicIntensity(0.95, Math.max(0, trackIdx));
      if (this.ui) {
        this.ui.onStateChange(this.state);
        this.ui.showToast(`${this.track.def.name} • ${LEAGUE_NAMES[this.league]}${this.mirrored ? ' MIRROR' : ''}`, 'info');
      }
    }

    _spawnGrid(isAttract) {
      this.ships = [];
      const playerSpec = getShipSpec(this.save.selectedShip);
      const playerLivery = getLivery(this.save.selectedLivery);
      const isTimeAttack = !isAttract && this.mode === RaceMode.TimeAttack;

      // Grid slots staggered cleanly behind start line (player starts P4 in races, P1 in Time Attack)
      const count = isTimeAttack ? 1 : 6;
      const aiPool = SHIP_SPECS.filter((s) => s.id !== playerSpec.id);
      const liveryPool = SHIP_LIVERIES.filter((l) => l.id !== playerLivery.id);

      const slots = [];
      for (let i = 0; i < count; i++) {
        const row = Math.floor(i / 2);
        const col = i % 2 === 0 ? -1 : 1;
        slots.push({
          s: isAttract ? this.track.length * 0.08 + i * 16 : this.track.length - 18 - row * 12,
          totalDist: isAttract ? this.track.length * 0.08 + i * 16 : -18 - row * 12,
          lat: isTimeAttack ? 0 : col * Math.min(4.8, this.track.halfWidth * 0.36),
        });
      }

      if (isTimeAttack) {
        const p = new ShipState({
          id: 'player',
          name: 'YOU',
          isPlayer: true,
          spec: playerSpec,
          livery: playerLivery,
          league: this.league,
          startS: 0,
          startLat: 0,
        });
        p.totalDistance = 0;
        this.ships.push(p);
        this.playerShip = p;
      } else {
        // Place 5 AI ships + 1 Player (or 6 AI in Attract mode)
        const playerSlotIdx = 3; // Grid position 4
        let aiIdx = 0;
        for (let i = 0; i < count; i++) {
          const sl = slots[i];
          const isPlayer = !isAttract && i === playerSlotIdx;
          const spec = isPlayer ? playerSpec : aiPool[aiIdx % aiPool.length];
          const liv = isPlayer ? playerLivery : liveryPool[aiIdx % liveryPool.length];
          const prof = AI_PILOT_PROFILES[aiIdx % AI_PILOT_PROFILES.length];
          const ship = new ShipState({
            id: isPlayer ? 'player' : `ai_${aiIdx}`,
            name: isPlayer ? 'YOU' : prof.name,
            isPlayer,
            spec,
            livery: liv,
            league: this.league,
            aiIndex: isPlayer ? -1 : aiIdx,
            startS: sl.s,
            startLat: sl.lat,
          });
          ship.totalDistance = sl.totalDist;
          if (isAttract) ship.speed = ship.cruiseSpeed * 0.92;
          ShipPhysics.updateWorldTransform(ship, this.track, 0, 0);
          this.ships.push(ship);
          if (isPlayer) this.playerShip = ship;
          else aiIdx++;
        }
        if (isAttract) this.playerShip = this.ships[0];
      }

      for (const s of this.ships) ShipPhysics.updateWorldTransform(s, this.track, 0, 0);
      this._updateRanks();
    }

    // =========================================================================
    // Main Frame Tick (120 Hz Fixed-Step Accumulator + Render + HUD)
    // =========================================================================
    tick(dt) {
      this.wallTime += dt;

      if (this.state === GameState.GARAGE) {
        if (this.renderer) {
          const spec = getShipSpec(this.garagePreviewShipId || this.save.selectedShip);
          const liv = getLivery(this.save.selectedLivery);
          this.renderer.renderGarage(spec, liv, ZONE_THEMES.Neon, this.wallTime);
        }
        return;
      }

      if (this.state === GameState.COUNTDOWN) {
        this.countdownTimer -= dt;
        const digit = Math.ceil(this.countdownTimer);
        if (digit < this.lastCountdownDigit && digit >= 1 && digit <= 3) {
          this.lastCountdownDigit = digit;
          this.audio.playCountdown(false);
          if (this.ui) this.ui.showCountdown(String(digit));
        }
        if (this.countdownTimer <= 0) {
          this.state = GameState.RACING;
          this.audio.playCountdown(true);
          if (this.ui) {
            this.ui.showCountdown('GO!');
            this.ui.onStateChange(this.state);
          }
        }
        // Subtle hover idle bob while waiting on starting grid
        for (const s of this.ships) ShipPhysics.updateWorldTransform(s, this.track, this.wallTime, 0);
        this.audio.updateEngine(this.playerShip, true);
      } else if (this.state === GameState.RACING || this.state === GameState.ATTRACT || this.state === GameState.FINISHED) {
        this.simAccum = Math.min(0.08, this.simAccum + dt);
        const step = VisualConstants.STEP_SIZE;
        while (this.simAccum >= step) {
          this.stepSimulation(step);
          this.simAccum -= step;
        }
        this.audio.updateEngine(this.playerShip, this.state === GameState.RACING);
      } else if (this.state === GameState.PAUSED) {
        this.audio.updateEngine(null, false);
      }

      if (this.renderer && this.track) {
        const focus = this.state === GameState.ATTRACT ? this.ships[0] : this.playerShip;
        this.renderer.renderRace(
          this.track,
          this.ships,
          this.combat,
          focus,
          this.ghostCursor,
          this.wallTime,
          dt,
          this.state === GameState.ATTRACT
        );
      }

      if (this.ui && (this.state === GameState.RACING || this.state === GameState.COUNTDOWN || this.state === GameState.FINISHED)) {
        this.ui.updateHud(this);
      }
    }

    // =========================================================================
    // Single 120 Hz Deterministic Physics + Combat + AI Step
    // =========================================================================
    stepSimulation(dt) {
      this.raceTime += dt;
      const isAttract = this.state === GameState.ATTRACT;

      const events = {
        onBoostStart: (ship, isOverdrive) => {
          if (ship.isPlayer && !isAttract) {
            this.audio.playBoost();
            if (this.renderer) this.renderer.triggerShake(0.45, 0.22);
            if (isOverdrive && this.ui) this.ui.showToast('HULL OVERDRIVE BOOST!', 'warn');
          }
        },
        onBoostPad: (ship) => {
          if (ship.isPlayer && !isAttract) {
            this.audio.playBoostPad();
            if (this.renderer) this.renderer.triggerShake(0.32, 0.16);
          }
        },
        onJump: (ship) => {
          if (ship.isPlayer && !isAttract) this.audio.playJump();
        },
        onLand: (ship) => {
          if (ship.isPlayer && !isAttract) {
            this.audio.playLand();
            if (this.renderer) this.renderer.triggerShake(0.4, 0.18);
          }
        },
        onWallHit: (ship, sign, vel) => {
          this.combat.particles.spawnBurst(ship.worldPos, [1.0, 0.72, 0.22], 8, 16, 0.28, 0.45);
          if (ship.isPlayer && !isAttract && vel > 4) {
            this.audio.playWallHit();
            if (this.renderer) this.renderer.triggerShake(0.45, 0.16);
          }
        },
        onItemPad: (ship) => {
          if (this.mode === RaceMode.TimeAttack) return;
          ship.heldItem = this.combat.rollItem(ship.rank, this.ships.length);
          if (ship.isPlayer && !isAttract) {
            this.audio.playItemPickup();
            const meta = ITEM_META[ship.heldItem];
            if (this.ui) this.ui.showToast(`PICKUP: ${meta.name}`, 'item');
          }
        },
        onCoin: (ship) => {
          if (ship.isPlayer && !isAttract) {
            this.audio.playCoin();
          }
        },
        onWreck: (ship) => {
          this.combat.particles.spawnBurst(ship.worldPos, [1.0, 0.35, 0.10], 36, 32, 0.75, 1.0);
          if (ship.isPlayer && !isAttract) {
            this.audio.playExplosion();
            if (this.renderer) this.renderer.triggerShake(1.2, 0.45);
            if (this.ui) this.ui.showToast('HULL BREACH! EMERGENCY RESPAWN...', 'danger');
          }
        },
        onRespawn: (ship) => {
          if (ship.isPlayer && !isAttract && this.ui) {
            this.ui.showToast('SHIELD ONLINE — BACK IN RACE', 'info');
          }
        },
        onLapComplete: (ship, completedLap, lapTime) => {
          if (isAttract) return;
          // Elimination Mode: when leader finishes a lap, eliminate last active ship!
          if (this.mode === RaceMode.Elimination && completedLap > this.elimLapCount) {
            this.elimLapCount = completedLap;
            const alive = this.ships.filter((s) => !s.eliminated);
            if (alive.length > 1) {
              alive.sort((a, b) => b.totalDistance - a.totalDistance);
              const last = alive[alive.length - 1];
              last.eliminated = true;
              last.finished = true;
              last.finishTime = this.raceTime;
              this.combat.particles.spawnBurst(last.worldPos, [1.0, 0.2, 0.25], 32, 26, 0.7, 0.9);
              if (this.ui) this.ui.showToast(`${last.name} ELIMINATED!`, last.isPlayer ? 'danger' : 'warn');
              if (last.isPlayer) {
                this._finishRace();
                return;
              }
              const remaining = this.ships.filter((s) => !s.eliminated);
              if (remaining.length === 1 && remaining[0].isPlayer) {
                this.playerShip.finished = true;
                this.playerShip.finishTime = this.raceTime;
                this._finishRace();
                return;
              }
            }
          }

          if (completedLap >= this.totalLaps) {
            ship.finished = true;
            ship.finishTime = this.raceTime;
            if (ship.isPlayer) {
              this._finishRace();
            }
          } else if (ship.isPlayer) {
            const isFinal = completedLap === this.totalLaps - 1;
            this.audio.playLap(isFinal);
            if (this.ui) {
              this.ui.showToast(
                isFinal ? `FINAL LAP! (${GameMath.formatTime(lapTime)})` : `LAP ${completedLap + 1}/${this.totalLaps} • ${GameMath.formatTime(lapTime)}`,
                isFinal ? 'warn' : 'info'
              );
            }
          }
        },
        onWeaponFire: (ship, kind, target) => {
          if (isAttract) return;
          if (ship.isPlayer) {
            if (kind === ItemKind.Missile) this.audio.playMissile();
            else if (kind === ItemKind.Shield) this.audio.playShield();
            else if (kind === ItemKind.Mine || kind === ItemKind.OilSlick) this.audio.playDropHazard();
            else if (kind === ItemKind.PulseCannon) this.audio.playPulseShot();
          }
          if (target && target.isPlayer && kind === ItemKind.Missile && this.ui) {
            this.ui.showToast('WARNING: INCOMING MISSILE!', 'danger');
          }
        },
        onPulseShot: () => {
          if (!isAttract) this.audio.playPulseShot();
        },
        onWeaponHit: (victim, attacker, kind) => {
          if (isAttract) return;
          if (victim.isPlayer) {
            this.audio.playExplosion();
            if (this.renderer) this.renderer.triggerShake(1.0, 0.35);
            if (this.ui) this.ui.showToast(`HIT BY ${attacker.name}'S ${ITEM_META[kind].short}!`, 'danger');
          } else if (attacker && attacker.isPlayer) {
            if (kind !== ItemKind.PulseCannon) {
              this.audio.playExplosion();
              if (this.ui) this.ui.showToast(`DIRECT HIT ON ${victim.name}!`, 'good');
            }
          }
        },
        onHitBlocked: (victim) => {
          if (victim.isPlayer && !isAttract) {
            this.audio.playShield();
            if (this.ui) this.ui.showToast('SHIELD DEFLECTED ATTACK!', 'good');
          }
        },
        onShipContact: (a, b) => {
          if ((a.isPlayer || b.isPlayer) && !isAttract) {
            this.audio.playWallHit();
            if (this.renderer) this.renderer.triggerShake(0.35, 0.14);
          }
        },
      };

      // Step each ship
      for (const ship of this.ships) {
        let input;
        if (ship.isPlayer && this.state === GameState.RACING && !ship.finished && !ship.eliminated) {
          input = this._readPlayerInput();
        } else {
          input = AIDriver.computeInput(ship, this.playerShip, this.ships, this.track, this.combat, this.raceTime);
        }

        if (input.useItem && !isAttract && this.mode !== RaceMode.TimeAttack) {
          this.combat.useItem(ship, this.ships, this.track, events);
        }

        ShipPhysics.step(ship, input, this.track, this.raceTime, dt, events);
      }

      // Step combat & ship contacts
      this.combat.step(this.ships, this.track, dt, events);

      // Update race rankings
      this._updateRanks();

      // Time Attack ghost recording & playback
      if (this.state === GameState.RACING && this.mode === RaceMode.TimeAttack && this.playerShip) {
        this.ghostRecordAccum += dt;
        if (this.ghostRecordAccum >= 0.1) {
          this.ghostRecordAccum -= 0.1;
          if (this.ghostRecording.length < 3600) {
            this.ghostRecording.push([Math.round(this.playerShip.s * 10) / 10, Math.round(this.playerShip.lateral * 10) / 10]);
          }
        }
        if (this.ghostPlayback && this.ghostPlayback.length > 1) {
          const fIdx = this.raceTime * 10.0;
          const i0 = Math.min(this.ghostPlayback.length - 1, Math.floor(fIdx));
          const i1 = Math.min(this.ghostPlayback.length - 1, i0 + 1);
          const frac = fIdx - Math.floor(fIdx);
          const a = this.ghostPlayback[i0];
          const b = this.ghostPlayback[i1];
          const dS = GameMath.wrappedDelta(a[0], b[0], this.track.length);
          this.ghostCursor = {
            s: this.track.spline.wrapS(a[0] + dS * frac),
            lateral: GameMath.lerp(a[1], b[1], frac),
          };
        }
      }
    }

    _updateRanks() {
      const sorted = this.ships.slice().sort((a, b) => {
        if (a.eliminated !== b.eliminated) return a.eliminated ? 1 : -1;
        if (a.finished && b.finished) return a.finishTime - b.finishTime;
        if (a.finished !== b.finished) return a.finished ? -1 : 1;
        return b.totalDistance - a.totalDistance;
      });
      for (let i = 0; i < sorted.length; i++) sorted[i].rank = i + 1;
    }

    // =========================================================================
    // Race Completion, Medals, Credits, & Cup Standings
    // =========================================================================
    _finishRace() {
      if (this.state === GameState.FINISHED || this.state === GameState.CUP_STANDINGS) return;
      this.state = GameState.FINISHED;
      this.audio.playFinish();
      this.audio.setMusicIntensity(0.45, 0);

      // Extrapolate finish times for any AI still on track so the results table is complete
      this._updateRanks();
      const totalRaceDist = this.track.length * this.totalLaps;
      for (const s of this.ships) {
        if (!s.finished) {
          const rem = Math.max(0, totalRaceDist - s.totalDistance);
          s.finishTime = this.raceTime + rem / Math.max(40, s.speed || s.cruiseSpeed * 0.9);
        }
      }
      this._updateRanks();

      const p = this.playerShip;
      const rank = p.rank;
      const rKey = this.recordKey(this.track.def.id, this.league, this.mirrored);
      const medalScale = LeagueRules.medalScale(this.league);
      const goldTarget = this.track.def.gold * medalScale;
      const silverTarget = this.track.def.silver * medalScale;
      const bronzeTarget = this.track.def.bronze * medalScale;

      let medal = null;
      if (!p.eliminated) {
        if (p.finishTime <= goldTarget) medal = 'GOLD';
        else if (p.finishTime <= silverTarget) medal = 'SILVER';
        else if (p.finishTime <= bronzeTarget) medal = 'BRONZE';
      }

      // Update personal best & ghost
      const prevBest = this.save.bestTimes[rKey];
      const isNewRecord = !p.eliminated && (!prevBest || p.finishTime < prevBest);
      if (isNewRecord) {
        this.save.bestTimes[rKey] = p.finishTime;
        if (this.mode === RaceMode.TimeAttack && this.ghostRecording.length > 20) {
          this.save.bestGhosts[rKey] = this.ghostRecording;
        }
      }
      if (medal) {
        const order = { BRONZE: 1, SILVER: 2, GOLD: 3 };
        if (!this.save.medals[rKey] || order[medal] > order[this.save.medals[rKey]]) {
          this.save.medals[rKey] = medal;
        }
      }

      // Compute credit reward (exact LeagueRules.payoutScale!)
      const basePayout =
        this.mode === RaceMode.TimeAttack
          ? medal === 'GOLD'
            ? 160
            : medal === 'SILVER'
            ? 110
            : medal === 'BRONZE'
            ? 70
            : 35
          : GP_PAYOUTS[Math.min(GP_PAYOUTS.length - 1, rank - 1)];
      const coinBonus = p.coinsCollected * 10;
      const earnedCredits = Math.round(basePayout * LeagueRules.payoutScale(this.league)) + coinBonus;
      this.save.credits += earnedCredits;

      // Update Grand Prix Cup Championship Standings
      let cupBonus = 0;
      let cupFinished = false;
      if (this.mode === RaceMode.GrandPrix && this.activeCup) {
        for (const s of this.ships) {
          const entry = this.cupScores.find((e) => e.id === s.id);
          if (entry) {
            const pts = GP_POINTS[Math.min(GP_POINTS.length - 1, s.rank - 1)];
            entry.lastPoints = pts;
            entry.lastRank = s.rank;
            entry.points += pts;
          }
        }
        this.cupScores.sort((a, b) => b.points - a.points);
        cupFinished = this.cupRaceIndex >= this.activeCup.trackIds.length - 1;
        if (cupFinished) {
          const cupRank = this.cupScores.findIndex((e) => e.isPlayer) + 1;
          if (cupRank <= 3) {
            const trophy = cupRank === 1 ? 'GOLD' : cupRank === 2 ? 'SILVER' : 'BRONZE';
            const cKey = `${this.activeCup.id}_${this.league}`;
            const order = { BRONZE: 1, SILVER: 2, GOLD: 3 };
            if (!this.save.cupTrophies[cKey] || order[trophy] > order[this.save.cupTrophies[cKey]]) {
              this.save.cupTrophies[cKey] = trophy;
            }
            cupBonus = Math.round((this.activeCup.baseReward / cupRank) * LeagueRules.payoutScale(this.league));
            this.save.credits += cupBonus;
          }
        }
      }

      this.persistSave();

      this.lastRaceSummary = {
        mode: this.mode,
        track: this.track.def,
        league: this.league,
        mirrored: this.mirrored,
        rank,
        finishTime: p.finishTime,
        bestLap: Number.isFinite(p.bestLapTime) ? p.bestLapTime : p.finishTime / this.totalLaps,
        topSpeedKmh: Math.round(p.maxSpeedReached * 3.6),
        boostPadsHit: p.boostPadsHit,
        coinsCollected: p.coinsCollected,
        medal,
        medalTargets: { gold: goldTarget, silver: silverTarget, bronze: bronzeTarget },
        isNewRecord,
        earnedCredits,
        cupBonus,
        cupFinished,
        eliminated: p.eliminated,
        standings: this.ships
          .slice()
          .sort((a, b) => a.rank - b.rank)
          .map((s) => ({
            rank: s.rank,
            name: s.name,
            shipName: s.spec.name,
            isPlayer: s.isPlayer,
            time: s.finishTime,
            eliminated: s.eliminated,
          })),
        cupScores: this.activeCup ? this.cupScores.slice() : null,
        cupRaceIndex: this.cupRaceIndex,
        cupTotalRaces: this.activeCup ? this.activeCup.trackIds.length : 0,
      };

      if (this.ui) this.ui.onStateChange(this.state);
    }

    // =========================================================================
    // Garage & Settings Actions
    // =========================================================================
    selectShip(shipId) {
      const spec = getShipSpec(shipId);
      if (!this.save.unlockedShips.includes(spec.id)) return false;
      this.save.selectedShip = spec.id;
      this.persistSave();
      this.audio.playUiClick();
      return true;
    }

    buyShip(shipId) {
      const spec = getShipSpec(shipId);
      if (this.save.unlockedShips.includes(spec.id)) return this.selectShip(spec.id);
      if (this.save.credits < spec.cost) return false;
      this.save.credits -= spec.cost;
      this.save.unlockedShips.push(spec.id);
      this.save.selectedShip = spec.id;
      this.save.selectedLivery = spec.defaultLivery;
      this.persistSave();
      this.audio.playItemPickup();
      return true;
    }

    unlockAllShips() {
      this.save.unlockedShips = SHIP_SPECS.map((s) => s.id);
      this.persistSave();
      this.audio.playItemPickup();
    }

    selectLivery(liveryId) {
      const liv = getLivery(liveryId);
      this.save.selectedLivery = liv.id;
      this.persistSave();
      this.audio.playUiClick();
    }

    setLeague(league) {
      this.league = league;
      this.save.league = league;
      this.persistSave();
      this.audio.playUiClick();
    }

    setMirrored(mirrored) {
      this.mirrored = Boolean(mirrored);
      this.save.mirrored = this.mirrored;
      this.persistSave();
      this.audio.playUiClick();
    }

    setAutoAccel(enabled) {
      this.save.autoAccel = Boolean(enabled);
      this.persistSave();
      this.audio.playUiClick();
    }

    cycleCamera() {
      this.save.cameraMode = (this.save.cameraMode + 1) % 3;
      if (this.renderer) this.renderer.cameraMode = this.save.cameraMode;
      this.persistSave();
      const names = ['CHASE CAM', 'TIGHT CAM', 'COCKPIT CAM'];
      if (this.ui) this.ui.showToast(names[this.save.cameraMode], 'info');
    }

    togglePause() {
      if (this.state === GameState.RACING) {
        this.state = GameState.PAUSED;
        if (this.ui) this.ui.onStateChange(this.state);
      } else if (this.state === GameState.PAUSED) {
        this.state = GameState.RACING;
        this.lastFrameTs = performance.now();
        if (this.ui) this.ui.onStateChange(this.state);
      }
    }

    // =========================================================================
    // Input Binding & Polling (Keyboard + Touch)
    // =========================================================================
    _bindInputs() {
      if (typeof window === 'undefined') return;

      window.addEventListener('keydown', (e) => {
        const code = e.code;
        if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space'].includes(code)) {
          if (this.state === GameState.RACING || this.state === GameState.COUNTDOWN) {
            e.preventDefault();
          }
        }
        this.audio.init();
        this.keys.add(code);

        if (code === 'KeyC' && (this.state === GameState.RACING || this.state === GameState.COUNTDOWN)) {
          this.cycleCamera();
        } else if ((code === 'Escape' || code === 'KeyP') && (this.state === GameState.RACING || this.state === GameState.PAUSED)) {
          this.togglePause();
        }
      });

      window.addEventListener('keyup', (e) => {
        this.keys.delete(e.code);
      });

      window.addEventListener('blur', () => {
        this.keys.clear();
      });
    }

    _readPlayerInput() {
      const k = this.keys;
      const t = this.touchInput;

      const left = k.has('ArrowLeft') || k.has('KeyA') || t.left;
      const right = k.has('ArrowRight') || k.has('KeyD') || t.right;
      const steer = (right ? 1 : 0) - (left ? 1 : 0);

      const brake = k.has('ArrowDown') || k.has('KeyS') || t.brake;
      const manualGas = k.has('ArrowUp') || k.has('KeyW');
      const throttle = brake ? 0.0 : this.save.autoAccel || manualGas ? 1.0 : 0.0;

      const airbrakeLeft = k.has('KeyQ') || t.airbrakeLeft;
      const airbrakeRight = k.has('KeyE') || t.airbrakeRight;

      const boostPressed = k.has('Space') || k.has('ShiftLeft') || k.has('ShiftRight') || t.boost;
      const firePressed = k.has('KeyF') || k.has('KeyX') || k.has('Enter') || t.fire;

      const useItem = firePressed && !this.fireLatch;
      this.fireLatch = firePressed;

      const boost = boostPressed && !this.boostLatch;
      this.boostLatch = boostPressed;

      return {
        throttle,
        brake,
        steer,
        airbrakeLeft,
        airbrakeRight,
        boost,
        useItem,
      };
    }
  }

  NL.GameState = GameState;
  NL.GP_POINTS = GP_POINTS;
  NL.NiteloreGame = NiteloreGame;
})(typeof window !== 'undefined' ? window : globalThis);
