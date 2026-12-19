// Synthwave HUD, Live Minimap, Title/Cup/Track/Garage/Results Modals, and Touch Controls
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const {
    League,
    LEAGUE_NAMES,
    LeagueRules,
    RaceMode,
    ItemKind,
    ITEM_META,
    GameMath,
    TRACK_DEFS,
    CUPS,
    ZONE_THEMES,
    SHIP_SPECS,
    SHIP_LIVERIES,
    getShipSpec,
    getLivery,
    getTrackDef,
    GameState,
  } = NL;

  class NiteloreUI {
    constructor() {
      this.game = null;
      this.activeModal = 'main'; // 'main' | 'cups' | 'tracks' | 'settings' | 'none'
      this.trackSelectMode = RaceMode.QuickRace;
      this.toastTimer = 0;
      this.countdownTimeout = null;
      this._els = {};
      this.minimapCtx = null;
    }

    bind(game) {
      this.game = game;
      this._cacheElements();
      this._bindButtons();
      this._bindTouchControls();
      this.refreshHeader();
      this.onStateChange(game.state);
    }

    _cacheElements() {
      const id = (s) => document.getElementById(s);
      this._els = {
        topBar: id('top-bar'),
        creditsVal: id('credits-val'),
        activeShipPill: id('active-ship-pill'),
        leagueBtns: document.querySelectorAll('.league-btn'),
        mirrorToggle: id('mirror-toggle'),
        musicToggle: id('music-toggle'),
        sfxToggle: id('sfx-toggle'),

        // Modals
        mainMenu: id('modal-main'),
        cupsModal: id('modal-cups'),
        cupsGrid: id('cups-grid'),
        tracksModal: id('modal-tracks'),
        tracksTitle: id('tracks-modal-title'),
        tracksSubtitle: id('tracks-modal-subtitle'),
        tracksGrid: id('tracks-grid'),
        garageOverlay: id('overlay-garage'),
        garageShipList: id('garage-ship-list'),
        garageLiveryList: id('garage-livery-list'),
        garageDetail: id('garage-detail'),
        settingsModal: id('modal-settings'),
        pauseModal: id('modal-pause'),
        resultsModal: id('modal-results'),
        resultsBody: id('results-body'),

        // HUD
        hud: id('race-hud'),
        hudPos: id('hud-pos'),
        hudPosTotal: id('hud-pos-total'),
        hudLap: id('hud-lap'),
        hudTrackName: id('hud-track-name'),
        hudTime: id('hud-time'),
        hudBestLap: id('hud-best-lap'),
        hudSpeed: id('hud-speed'),
        hudSpeedBar: id('hud-speed-bar'),
        hudHullFill: id('hud-hull-fill'),
        hudHullPct: id('hud-hull-pct'),
        hudBoostFill: id('hud-boost-fill'),
        hudBoostPct: id('hud-boost-pct'),
        hudItemBox: id('hud-item-box'),
        hudItemCode: id('hud-item-code'),
        hudItemName: id('hud-item-name'),
        hudStatusBadges: id('hud-status-badges'),
        hudCountdown: id('hud-countdown'),
        hudToast: id('hud-toast'),
        hudMinimap: id('hud-minimap'),
        speedVignette: id('speed-vignette'),

        // Settings checkboxes
        setAutoAccel: id('set-auto-accel'),
        setMirror: id('set-mirror'),
        setMusic: id('set-music'),
        setSfx: id('set-sfx'),
      };
      if (this._els.hudMinimap) {
        this.minimapCtx = this._els.hudMinimap.getContext('2d');
      }
    }

    _bindButtons() {
      const click = (id, fn) => {
        const el = document.getElementById(id);
        if (el) {
          el.addEventListener('click', () => {
            this.game.audio.init();
            this.game.audio.playUiClick();
            fn();
          });
        }
      };

      // Top bar league buttons
      this._els.leagueBtns.forEach((btn) => {
        btn.addEventListener('click', () => {
          this.game.audio.init();
          this.game.setLeague(Number(btn.dataset.league));
          this.refreshHeader();
          if (this.activeModal === 'cups') this.renderCups();
          if (this.activeModal === 'tracks') this.renderTracks();
        });
      });

      click('mirror-toggle', () => {
        this.game.setMirrored(!this.game.mirrored);
        this.refreshHeader();
        if (this.activeModal === 'tracks') this.renderTracks();
      });

      click('music-toggle', () => {
        this.game.save.musicEnabled = !this.game.save.musicEnabled;
        this.game.audio.setMusicEnabled(this.game.save.musicEnabled);
        this.game.persistSave();
        this.refreshHeader();
      });

      click('sfx-toggle', () => {
        this.game.save.sfxEnabled = !this.game.save.sfxEnabled;
        this.game.audio.setSfxEnabled(this.game.save.sfxEnabled);
        this.game.persistSave();
        this.refreshHeader();
      });

      // Main Menu Navigation
      click('btn-grand-prix', () => this.openModal('cups'));
      click('btn-quick-race', () => {
        this.trackSelectMode = RaceMode.QuickRace;
        this.openModal('tracks');
      });
      click('btn-time-attack', () => {
        this.trackSelectMode = RaceMode.TimeAttack;
        this.openModal('tracks');
      });
      click('btn-elimination', () => {
        this.trackSelectMode = RaceMode.Elimination;
        this.openModal('tracks');
      });
      click('btn-garage', () => this.game.enterGarage());
      click('btn-settings', () => this.openModal('settings'));

      // Close / Back buttons
      click('btn-cups-back', () => this.openModal('main'));
      click('btn-tracks-back', () => this.openModal('main'));
      click('btn-settings-back', () => this.openModal('main'));
      click('btn-garage-back', () => this.game.startAttractDemo(this.game.track ? this.game.track.def.id : 'neon_vale'));
      click('btn-garage-race', () => {
        this.trackSelectMode = RaceMode.QuickRace;
        this.game.startAttractDemo('neon_vale');
        this.openModal('tracks');
      });

      // Settings controls
      click('btn-unlock-all', () => {
        this.game.unlockAllShips();
        this.showToast('ALL 7 HOVERCRAFT UNLOCKED!', 'good');
        this.refreshHeader();
      });

      if (this._els.setAutoAccel) {
        this._els.setAutoAccel.addEventListener('change', (e) => {
          this.game.setAutoAccel(e.target.checked);
        });
      }
      if (this._els.setMirror) {
        this._els.setMirror.addEventListener('change', (e) => {
          this.game.setMirrored(e.target.checked);
          this.refreshHeader();
        });
      }
      if (this._els.setMusic) {
        this._els.setMusic.addEventListener('change', (e) => {
          this.game.save.musicEnabled = e.target.checked;
          this.game.audio.setMusicEnabled(e.target.checked);
          this.game.persistSave();
          this.refreshHeader();
        });
      }
      if (this._els.setSfx) {
        this._els.setSfx.addEventListener('change', (e) => {
          this.game.save.sfxEnabled = e.target.checked;
          this.game.audio.setSfxEnabled(e.target.checked);
          this.game.persistSave();
          this.refreshHeader();
        });
      }

      // HUD quick buttons
      click('hud-btn-cam', () => this.game.cycleCamera());
      click('hud-btn-pause', () => this.game.togglePause());

      // Pause buttons
      click('btn-resume', () => this.game.togglePause());
      click('btn-restart', () => this.game.restartRace());
      click('btn-quit-menu', () => {
        this.game.startAttractDemo(this.game.track ? this.game.track.def.id : 'neon_vale');
        this.openModal('main');
      });
    }

    _bindTouchControls() {
      const bindHold = (id, key) => {
        const el = document.getElementById(id);
        if (!el) return;
        const on = (e) => {
          e.preventDefault();
          this.game.audio.init();
          this.game.touchInput[key] = true;
          el.classList.add('pressed');
        };
        const off = (e) => {
          e.preventDefault();
          this.game.touchInput[key] = false;
          el.classList.remove('pressed');
        };
        el.addEventListener('pointerdown', on);
        el.addEventListener('pointerup', off);
        el.addEventListener('pointercancel', off);
        el.addEventListener('pointerleave', off);
      };
      bindHold('touch-left', 'left');
      bindHold('touch-right', 'right');
      bindHold('touch-ab-l', 'airbrakeLeft');
      bindHold('touch-ab-r', 'airbrakeRight');
      bindHold('touch-boost', 'boost');
      bindHold('touch-fire', 'fire');
    }

    // =========================================================================
    // State Transitions & Modal Switching
    // =========================================================================
    onStateChange(state) {
      const e = this._els;
      const hideAll = () => {
        e.mainMenu.classList.add('hidden');
        e.cupsModal.classList.add('hidden');
        e.tracksModal.classList.add('hidden');
        e.garageOverlay.classList.add('hidden');
        e.settingsModal.classList.add('hidden');
        e.pauseModal.classList.add('hidden');
        e.resultsModal.classList.add('hidden');
        e.hud.classList.add('hidden');
        e.topBar.classList.add('hidden');
      };
      hideAll();
      this.refreshHeader();

      if (state === GameState.ATTRACT) {
        e.topBar.classList.remove('hidden');
        this.openModal(this.activeModal === 'none' ? 'main' : this.activeModal);
      } else if (state === GameState.GARAGE) {
        e.topBar.classList.remove('hidden');
        e.garageOverlay.classList.remove('hidden');
        this.renderGarage();
      } else if (state === GameState.COUNTDOWN || state === GameState.RACING) {
        this.activeModal = 'none';
        e.hud.classList.remove('hidden');
        if (this.game.track) {
          e.hudTrackName.textContent = `${this.game.track.def.name} • ${LEAGUE_NAMES[this.game.league]}${this.game.mirrored ? ' [M]' : ''}`;
        }
      } else if (state === GameState.PAUSED) {
        e.hud.classList.remove('hidden');
        e.pauseModal.classList.remove('hidden');
      } else if (state === GameState.FINISHED) {
        e.resultsModal.classList.remove('hidden');
        this.renderResults();
      }
    }

    openModal(name) {
      this.activeModal = name;
      const e = this._els;
      e.mainMenu.classList.toggle('hidden', name !== 'main');
      e.cupsModal.classList.toggle('hidden', name !== 'cups');
      e.tracksModal.classList.toggle('hidden', name !== 'tracks');
      e.settingsModal.classList.toggle('hidden', name !== 'settings');

      if (name === 'cups') this.renderCups();
      else if (name === 'tracks') this.renderTracks();
      else if (name === 'settings') this.syncSettingsUI();
    }

    refreshHeader() {
      const g = this.game;
      const e = this._els;
      if (!g) return;
      e.creditsVal.textContent = `${g.save.credits.toLocaleString()} CR`;
      const ship = getShipSpec(g.save.selectedShip);
      const liv = getLivery(g.save.selectedLivery);
      e.activeShipPill.innerHTML = `<span class="swatch-dot" style="background:${liv.hex}"></span>${ship.name}`;

      e.leagueBtns.forEach((btn) => {
        btn.classList.toggle('active', Number(btn.dataset.league) === g.league);
      });
      e.mirrorToggle.classList.toggle('active', g.mirrored);
      e.mirrorToggle.textContent = g.mirrored ? 'MIRROR: ON' : 'MIRROR: OFF';
      e.musicToggle.classList.toggle('active', g.save.musicEnabled);
      e.sfxToggle.classList.toggle('active', g.save.sfxEnabled);
    }

    syncSettingsUI() {
      const s = this.game.save;
      if (this._els.setAutoAccel) this._els.setAutoAccel.checked = s.autoAccel;
      if (this._els.setMirror) this._els.setMirror.checked = s.mirrored;
      if (this._els.setMusic) this._els.setMusic.checked = s.musicEnabled;
      if (this._els.setSfx) this._els.setSfx.checked = s.sfxEnabled;
    }

    // =========================================================================
    // Cup Select Rendering
    // =========================================================================
    renderCups() {
      const grid = this._els.cupsGrid;
      grid.innerHTML = '';
      for (const cup of CUPS) {
        const cKey = `${cup.id}_${this.game.league}`;
        const trophy = this.game.save.cupTrophies[cKey];
        const card = document.createElement('div');
        card.className = 'cup-card';
        const trackListHtml = cup.trackIds
          .map((tid, idx) => {
            const td = getTrackDef(tid);
            return `<span class="cup-track-pill">${idx + 1}. ${td.name}</span>`;
          })
          .join('');
        const reward = Math.round(cup.baseReward * LeagueRules.payoutScale(this.game.league));

        card.innerHTML = `
          <div class="cup-poster" style="background-image:url('${cup.poster}')">
            <div class="cup-poster-overlay"></div>
            <span class="cup-series">${cup.series}</span>
            ${trophy ? `<span class="medal-badge medal-${trophy.toLowerCase()}">${trophy}</span>` : ''}
          </div>
          <div class="cup-info">
            <h3>${cup.name}</h3>
            <p>${cup.description}</p>
            <div class="cup-tracks">${trackListHtml}</div>
            <div class="cup-footer">
              <span class="cup-reward">1ST PRIZE: +${reward} CR</span>
              <button class="btn-primary btn-sm">RACE CUP</button>
            </div>
          </div>
        `;
        card.querySelector('button').addEventListener('click', () => {
          this.game.startCup(cup.id);
        });
        grid.appendChild(card);
      }
    }

    // =========================================================================
    // Track Select Rendering (Quick Race / Time Attack / Elimination)
    // =========================================================================
    renderTracks() {
      const modeNames = {
        [RaceMode.QuickRace]: ['QUICK RACE', '6-SHIP COMBAT CIRCUIT • CHOOSE YOUR TRACK'],
        [RaceMode.TimeAttack]: ['TIME ATTACK', 'SOLO GHOST TRIAL • BEAT GOLD / SILVER / BRONZE TARGETS'],
        [RaceMode.Elimination]: ['ELIMINATION', '5 LAPS • LAST PILOT ELIMINATED EVERY LAP'],
      };
      const [title, sub] = modeNames[this.trackSelectMode] || modeNames[RaceMode.QuickRace];
      this._els.tracksTitle.textContent = title;
      this._els.tracksSubtitle.textContent = `${sub} (${LEAGUE_NAMES[this.game.league]}${this.game.mirrored ? ' • MIRROR' : ''})`;

      const grid = this._els.tracksGrid;
      grid.innerHTML = '';
      const mScale = LeagueRules.medalScale(this.game.league);

      for (const td of TRACK_DEFS) {
        const theme = ZONE_THEMES[td.zone] || ZONE_THEMES.Neon;
        const rKey = this.game.recordKey(td.id, this.game.league, this.game.mirrored);
        const best = this.game.save.bestTimes[rKey];
        const medal = this.game.save.medals[rKey];
        const goldTime = GameMath.formatTime(td.gold * mScale);

        const card = document.createElement('button');
        card.className = 'track-card';
        card.style.setProperty('--zone-accent', theme.accent);
        card.innerHTML = `
          <div class="track-card-top">
            <span class="track-zone">${theme.name}</span>
            ${medal ? `<span class="medal-badge medal-${medal.toLowerCase()}">${medal}</span>` : `<span class="track-diff">${'★'.repeat(td.difficulty)}</span>`}
          </div>
          <div class="track-name">${td.name}</div>
          <div class="track-sub">${td.subtitle}</div>
          <div class="track-tags">
            <span>${td.laps} LAPS</span>
            ${td.hasLoop ? '<span class="tag-feat">360° LOOP</span>' : ''}
            ${td.hasCorkscrew ? '<span class="tag-feat">CORKSCREW</span>' : ''}
          </div>
          <div class="track-times">
            <span>GOLD ${goldTime}</span>
            <span class="best-val">${best ? 'BEST ' + GameMath.formatTime(best) : 'NO RECORD'}</span>
          </div>
        `;
        card.addEventListener('click', () => {
          this.game.startQuickRace(td.id, this.trackSelectMode);
        });
        grid.appendChild(card);
      }
    }

    // =========================================================================
    // 3D Ship Garage Rendering
    // =========================================================================
    renderGarage() {
      const g = this.game;
      const list = this._els.garageShipList;
      list.innerHTML = '';

      for (const spec of SHIP_SPECS) {
        const unlocked = g.save.unlockedShips.includes(spec.id);
        const selected = g.save.selectedShip === spec.id;
        const btn = document.createElement('button');
        btn.className = `garage-ship-btn ${selected ? 'selected' : ''} ${unlocked ? '' : 'locked'}`;
        btn.innerHTML = `
          <div>
            <div class="g-ship-name">${spec.name}</div>
            <div class="g-ship-tag">${spec.tagline}</div>
          </div>
          <div class="g-ship-badge">${selected ? 'EQUIPPED' : unlocked ? 'OWNED' : spec.cost + ' CR'}</div>
        `;
        btn.addEventListener('click', () => {
          g.audio.init();
          g.garagePreviewShipId = spec.id;
          if (unlocked) {
            g.selectShip(spec.id);
            this.renderGarage();
            this.refreshHeader();
          } else {
            this._previewLockedShip(spec);
          }
        });
        list.appendChild(btn);
      }

      this._renderGarageDetail(getShipSpec(g.garagePreviewShipId || g.save.selectedShip));

      // Neon Liveries
      const livList = this._els.garageLiveryList;
      livList.innerHTML = '';
      for (const liv of SHIP_LIVERIES) {
        const btn = document.createElement('button');
        btn.className = `livery-swatch ${g.save.selectedLivery === liv.id ? 'active' : ''}`;
        btn.title = liv.name;
        btn.style.setProperty('--swatch', liv.hex);
        btn.innerHTML = `<span class="swatch-core"></span><span>${liv.name.split(' ')[0]}</span>`;
        btn.addEventListener('click', () => {
          g.selectLivery(liv.id);
          this.renderGarage();
          this.refreshHeader();
        });
        livList.appendChild(btn);
      }
    }

    _previewLockedShip(spec) {
      this.game.garagePreviewShipId = spec.id;
      this._renderGarageDetail(spec);
    }

    _renderGarageDetail(spec) {
      const g = this.game;
      const unlocked = g.save.unlockedShips.includes(spec.id);
      const canBuy = g.save.credits >= spec.cost;
      const scale = LeagueRules.speedScale(g.league);
      const cruiseKmh = Math.round(spec.cruiseSpeed * scale * 3.6);
      const boostKmh = Math.round(spec.tuning.boostCeiling * scale * 3.6);

      const bar = (label, val, col) => `
        <div class="stat-row">
          <span class="stat-lbl">${label}</span>
          <div class="stat-track"><div class="stat-fill" style="width:${val}%;background:${col}"></div></div>
          <span class="stat-num">${val}</span>
        </div>
      `;

      this._els.garageDetail.innerHTML = `
        <div class="gd-header">
          <div>
            <h2>${spec.name}</h2>
            <div class="gd-sub">${spec.variant.toUpperCase()} CHASSIS • ${spec.tagline}</div>
          </div>
          <span class="gd-league">${LEAGUE_NAMES[g.league]} SPEC</span>
        </div>
        <p class="gd-desc">${spec.description}</p>
        <div class="gd-bars">
          ${bar('TOP SPEED', spec.bars.speed, '#19f2ff')}
          ${bar('HANDLING', spec.bars.handling, '#38ff8f')}
          ${bar('NITRO BOOST', spec.bars.boost, '#ff7324')}
          ${bar('HULL ARMOR', spec.bars.armor, '#c084fc')}
        </div>
        <div class="gd-specs-grid">
          <div><span>CRUISE</span><strong>${cruiseKmh} KM/H</strong></div>
          <div><span>BOOST MAX</span><strong>${boostKmh} KM/H</strong></div>
          <div><span>BOOST DUR</span><strong>${spec.tuning.boostDuration.toFixed(1)}s</strong></div>
          <div><span>TURBINE</span><strong>${spec.voice.baseHz} Hz</strong></div>
        </div>
        ${
          !unlocked
            ? `<button id="btn-buy-ship" class="btn-primary full-w" ${canBuy ? '' : 'disabled'}>
                 ${canBuy ? `UNLOCK ${spec.name} FOR ${spec.cost} CR` : `NEED ${spec.cost} CR (HAVE ${g.save.credits} CR)`}
               </button>`
            : ''
        }
      `;

      const buyBtn = document.getElementById('btn-buy-ship');
      if (buyBtn) {
        buyBtn.addEventListener('click', () => {
          if (g.buyShip(spec.id)) {
            this.renderGarage();
            this.refreshHeader();
            this.showToast(`${spec.name} UNLOCKED & EQUIPPED!`, 'good');
          }
        });
      }
    }

    // =========================================================================
    // Results & Cup Standings Modal
    // =========================================================================
    renderResults() {
      const r = this.game.lastRaceSummary;
      if (!r) return;

      const title = r.eliminated
        ? 'ELIMINATED'
        : r.mode === RaceMode.TimeAttack
        ? r.medal
          ? `${r.medal} MEDAL!`
          : 'RUN COMPLETE'
        : `${GameMath.ordinal(r.rank)} PLACE`;

      const rowsHtml = r.standings
        .map(
          (s) => `
          <tr class="${s.isPlayer ? 'me-row' : ''}">
            <td>${GameMath.ordinal(s.rank)}</td>
            <td>${s.name}</td>
            <td>${s.shipName}</td>
            <td class="mono">${s.eliminated ? 'OUT' : GameMath.formatTime(s.time)}</td>
          </tr>
        `
        )
        .join('');

      let cupHtml = '';
      if (r.cupScores) {
        const cRows = r.cupScores
          .map(
            (c, i) => `
            <tr class="${c.isPlayer ? 'me-row' : ''}">
              <td>${GameMath.ordinal(i + 1)}</td>
              <td>${c.name}</td>
              <td>${c.shipName}</td>
              <td class="mono">+${c.lastPoints}</td>
              <td class="mono"><strong>${c.points} PTS</strong></td>
            </tr>
          `
          )
          .join('');
        cupHtml = `
          <div class="res-section">
            <h4>${this.game.activeCup.name} STANDINGS (RACE ${r.cupRaceIndex + 1}/${r.cupTotalRaces})</h4>
            <table class="res-table">
              <thead><tr><th>POS</th><th>PILOT</th><th>SHIP</th><th>RACE</th><th>TOTAL</th></tr></thead>
              <tbody>${cRows}</tbody>
            </table>
          </div>
        `;
      }

      const primaryAction =
        r.cupScores && !r.cupFinished
          ? `<button id="res-next" class="btn-primary">NEXT CIRCUIT →</button>`
          : `<button id="res-retry" class="btn-primary">RACE AGAIN</button>`;

      this._els.resultsBody.innerHTML = `
        <div class="res-header">
          <div>
            <div class="res-kicker">${r.track.name} • ${LEAGUE_NAMES[r.league]}${r.mirrored ? ' MIRROR' : ''}</div>
            <h2 class="res-title">${title}</h2>
          </div>
          <div class="res-badges">
            ${r.medal ? `<span class="medal-badge lg medal-${r.medal.toLowerCase()}">${r.medal}</span>` : ''}
            ${r.isNewRecord ? `<span class="record-pill">NEW RECORD!</span>` : ''}
          </div>
        </div>

        <div class="res-stats">
          <div><span>TOTAL TIME</span><strong class="mono">${GameMath.formatTime(r.finishTime)}</strong></div>
          <div><span>BEST LAP</span><strong class="mono">${GameMath.formatTime(r.bestLap)}</strong></div>
          <div><span>TOP SPEED</span><strong class="mono">${r.topSpeedKmh} KM/H</strong></div>
          <div><span>CREDITS EARNED</span><strong class="mono cr-gain">+${r.earnedCredits + r.cupBonus} CR</strong></div>
        </div>

        ${
          r.mode === RaceMode.TimeAttack
            ? `<div class="res-medals-bar">
                 <span class="medal-gold-txt">GOLD ≤ ${GameMath.formatTime(r.medalTargets.gold)}</span>
                 <span class="medal-silver-txt">SILVER ≤ ${GameMath.formatTime(r.medalTargets.silver)}</span>
                 <span class="medal-bronze-txt">BRONZE ≤ ${GameMath.formatTime(r.medalTargets.bronze)}</span>
               </div>`
            : `<div class="res-section">
                 <h4>RACE CLASSIFICATION</h4>
                 <table class="res-table">
                   <thead><tr><th>POS</th><th>PILOT</th><th>SHIP</th><th>TIME</th></tr></thead>
                   <tbody>${rowsHtml}</tbody>
                 </table>
               </div>`
        }

        ${cupHtml}

        <div class="res-actions">
          ${primaryAction}
          <button id="res-menu" class="btn-secondary">MAIN MENU</button>
        </div>
      `;

      const nextBtn = document.getElementById('res-next');
      if (nextBtn) nextBtn.addEventListener('click', () => this.game.advanceCupRace());
      const retryBtn = document.getElementById('res-retry');
      if (retryBtn) retryBtn.addEventListener('click', () => this.game.restartRace());
      const menuBtn = document.getElementById('res-menu');
      if (menuBtn) {
        menuBtn.addEventListener('click', () => {
          this.game.startAttractDemo(r.track.id);
          this.openModal('main');
        });
      }
    }

    // =========================================================================
    // Live In-Race HUD & 2D Track Minimap
    // =========================================================================
    showCountdown(text) {
      const el = this._els.hudCountdown;
      if (!el) return;
      el.textContent = text;
      el.classList.remove('hidden', 'pop', 'go');
      if (text === 'GO!') el.classList.add('go');
      void el.offsetWidth;
      el.classList.add('pop');
      clearTimeout(this.countdownTimeout);
      this.countdownTimeout = setTimeout(() => {
        el.classList.add('hidden');
      }, text === 'GO!' ? 900 : 820);
    }

    showToast(msg, kind = 'info') {
      const el = this._els.hudToast;
      if (!el) return;
      el.textContent = msg;
      el.className = `hud-toast show toast-${kind}`;
      clearTimeout(this.toastTimer);
      this.toastTimer = setTimeout(() => {
        el.classList.remove('show');
      }, 2400);
    }

    updateHud(game) {
      const p = game.playerShip;
      if (!p) return;
      const e = this._els;

      // Position & Lap
      const totalActive = game.mode === RaceMode.Elimination
        ? game.ships.filter((s) => !s.eliminated).length
        : game.ships.length;
      e.hudPos.textContent = GameMath.ordinal(p.rank);
      e.hudPosTotal.textContent = `/ ${totalActive}`;
      const lapShown = Math.min(game.totalLaps, Math.max(1, p.lap));
      e.hudLap.textContent = `LAP ${lapShown} / ${game.totalLaps}`;

      // Times
      e.hudTime.textContent = GameMath.formatTime(game.raceTime);
      e.hudBestLap.textContent = Number.isFinite(p.bestLapTime)
        ? `BEST ${GameMath.formatTime(p.bestLapTime)}`
        : game.mode === RaceMode.TimeAttack
        ? `GOLD ${GameMath.formatTime(game.track.def.gold * LeagueRules.medalScale(game.league))}`
        : `COINS ${p.coinsCollected}`;

      // Speedometer
      const kmh = p.speedKmh;
      e.hudSpeed.textContent = String(kmh).padStart(3, '0');
      const speedPct = Math.min(100, (p.speed / Math.max(10, p.boostCeiling)) * 100);
      e.hudSpeedBar.style.width = `${speedPct.toFixed(1)}%`;

      // Dynamic radial speed-lines / boost vignette
      if (e.speedVignette) {
        const vig = GameMath.clamp((p.boostIntensity || 0) * 0.65 + (p.speed > p.cruiseSpeed ? 0.25 : 0), 0, 0.85);
        e.speedVignette.style.opacity = vig.toFixed(2);
      }

      // Hull & Boost Gauges
      const hullPct = Math.round(p.energy * 100);
      e.hudHullFill.style.width = `${hullPct}%`;
      e.hudHullPct.textContent = `${hullPct}%`;
      e.hudHullFill.classList.toggle('low', hullPct < 32);

      const boostPct = Math.round(p.boostMeter * 100);
      e.hudBoostFill.style.width = `${boostPct}%`;
      e.hudBoostPct.textContent = p.boostTimer > 0 ? 'BOOST!' : `${boostPct}%`;
      e.hudBoostFill.classList.toggle('active', p.boostTimer > 0 || p.onBoostPad);

      // Held Item Slot
      const meta = ITEM_META[p.heldItem] || ITEM_META[ItemKind.None];
      e.hudItemCode.textContent = p.pulseTimer > 0 ? 'FIRING' : meta.short;
      e.hudItemName.textContent = p.pulseTimer > 0 ? `PULSE ${p.pulseTimer.toFixed(1)}s` : meta.name;
      e.hudItemBox.style.setProperty('--item-col', meta.color);
      e.hudItemBox.classList.toggle('armed', p.heldItem !== ItemKind.None || p.pulseTimer > 0);

      // Dynamic status badges
      const badges = [];
      if (p.shieldTimer > 0) badges.push(`<span class="st-badge st-shield">SHIELD ${p.shieldTimer.toFixed(1)}s</span>`);
      if (p.onEnergyStrip) badges.push(`<span class="st-badge st-heal">REPAIRING +</span>`);
      if (p.draftLevel > 0.25) badges.push(`<span class="st-badge st-draft">SLIPSTREAM</span>`);
      if (p.airborne) badges.push(`<span class="st-badge st-air">AIRBORNE</span>`);
      e.hudStatusBadges.innerHTML = badges.join('');

      // Live 2D Minimap
      this._renderMinimap(game);
    }

    _renderMinimap(game) {
      const ctx = this.minimapCtx;
      const track = game.track;
      if (!ctx || !track) return;
      const w = ctx.canvas.width;
      const h = ctx.canvas.height;
      const pad = 14;
      const drawW = w - pad * 2;
      const drawH = h - pad * 2;

      ctx.clearRect(0, 0, w, h);

      // Track ribbon outline
      ctx.beginPath();
      const pts = track.minimapPts;
      for (let i = 0; i < pts.length; i++) {
        const x = pad + pts[i].u * drawW;
        const y = pad + pts[i].v * drawH;
        if (i === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      }
      ctx.closePath();
      ctx.strokeStyle = 'rgba(25, 242, 255, 0.35)';
      ctx.lineWidth = 5;
      ctx.stroke();
      ctx.strokeStyle = track.theme.accent || '#19f2ff';
      ctx.lineWidth = 2;
      ctx.stroke();

      // Start/finish marker dot
      if (pts.length > 0) {
        ctx.fillStyle = '#ffffff';
        ctx.fillRect(pad + pts[0].u * drawW - 3, pad + pts[0].v * drawH - 3, 6, 6);
      }

      // Draw AI rivals first, then player on top
      for (const s of game.ships) {
        if (s.isPlayer || s.eliminated) continue;
        const mp = track.projectToMinimap(s.worldPos);
        ctx.beginPath();
        ctx.arc(pad + mp.u * drawW, pad + mp.v * drawH, 3.2, 0, Math.PI * 2);
        ctx.fillStyle = s.livery.hex || '#ff3870';
        ctx.fill();
      }
      if (game.playerShip) {
        const mp = track.projectToMinimap(game.playerShip.worldPos);
        const px = pad + mp.u * drawW;
        const py = pad + mp.v * drawH;
        ctx.beginPath();
        ctx.arc(px, py, 5.2, 0, Math.PI * 2);
        ctx.fillStyle = '#ffffff';
        ctx.fill();
        ctx.strokeStyle = '#19f2ff';
        ctx.lineWidth = 2;
        ctx.stroke();
      }
    }
  }

  NL.NiteloreUI = NiteloreUI;
})(typeof window !== 'undefined' ? window : globalThis);
