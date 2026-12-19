// Exact RaceCombat, RaceItems, PulseCannonTuning, Particle bursts, and AIDriver
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const { Vec3, GameMath, LeagueRules, ItemKind, ITEM_META, ShipPhysics } = NL;

  // Exact binary constants from RaceCombat.asm, RaceItems.asm, PulseCannonTuning
  const COMBAT_CFG = {
    MISSILE_MIN_SPEED: 175.0,
    MISSILE_SPEED_MULT: 1.35,
    MISSILE_HOMING_DAMP: 4.0,
    MISSILE_MAX_AGE: 4.5,
    MISSILE_HIT_S: 3.5,
    MISSILE_HIT_LAT: 2.4,
    MISSILE_DMG: 0.25,
    MISSILE_SPIN: 1.2,

    PULSE_DURATION: 4.25,
    PULSE_RATE: 8.0, // 8 rounds/sec
    PULSE_MIN_SPEED: 300.0,
    PULSE_ADD_SPEED: 210.0,
    PULSE_LIFE: 1.35,
    PULSE_HIT_RAD: 2.4,
    PULSE_DMG: 0.025, // 0.1x missile damage

    MINE_BACK_OFFSET: 7.0,
    MINE_LIFE: 60.0,
    MINE_HIT_S: 3.0,
    MINE_HIT_LAT: 2.6,
    MINE_DMG: 0.20, // 0.8x missile damage
    MINE_SPIN: 1.05,

    SHIELD_DURATION: 6.0,

    OIL_BACK_OFFSET: 6.5,
    OIL_LIFE: 45.0,
    OIL_HIT_S: 3.4,
    OIL_HIT_LAT: 2.4,
    OIL_SPIN: 1.15,
    OIL_SPEED_MULT: 0.80,

    CONTACT_S: 5.0,
    CONTACT_LAT: 2.8,
    CONTACT_SHOVE: 5.5,
    CONTACT_SCRUB_A: 0.988,
    CONTACT_SCRUB_B: 0.996,
    CONTACT_DMG: 0.02,
    CONTACT_COOLDOWN: 0.6,
  };

  class ParticleSystem {
    constructor() {
      this.particles = [];
    }
    clear() {
      this.particles.length = 0;
    }
    spawnBurst(pos, color, count = 18, speed = 22, life = 0.55, size = 0.65) {
      for (let i = 0; i < count; i++) {
        if (this.particles.length > 360) this.particles.shift();
        const th = Math.random() * Math.PI * 2;
        const ph = (Math.random() - 0.3) * Math.PI;
        const sp = speed * (0.35 + Math.random() * 0.85);
        this.particles.push({
          pos: Vec3.clone(pos),
          vel: {
            x: Math.cos(th) * Math.cos(ph) * sp,
            y: Math.sin(ph) * sp + 4.0,
            z: Math.sin(th) * Math.cos(ph) * sp,
          },
          color,
          life,
          maxLife: life * (0.7 + Math.random() * 0.5),
          size: size * (0.65 + Math.random() * 0.7),
        });
      }
    }
    update(dt) {
      for (let i = this.particles.length - 1; i >= 0; i--) {
        const p = this.particles[i];
        p.life -= dt;
        if (p.life <= 0) {
          this.particles.splice(i, 1);
          continue;
        }
        p.pos.x += p.vel.x * dt;
        p.pos.y += p.vel.y * dt;
        p.pos.z += p.vel.z * dt;
        p.vel.y -= 18.0 * dt;
        p.vel.x *= Math.exp(-1.5 * dt);
        p.vel.z *= Math.exp(-1.5 * dt);
      }
    }
  }

  class RaceCombat {
    constructor() {
      this.missiles = [];
      this.bolts = [];
      this.mines = [];
      this.oils = [];
      this.particles = new ParticleSystem();
      this.nextId = 1;
    }

    reset() {
      this.missiles.length = 0;
      this.bolts.length = 0;
      this.mines.length = 0;
      this.oils.length = 0;
      this.particles.clear();
    }

    // Weighted rank-aware item pickup (exact RaceItems behavior)
    rollItem(rank, totalShips = 6) {
      const r = Math.random();
      if (rank <= 1) {
        // Leader gets defensive / rear-deploy items
        if (r < 0.34) return ItemKind.Shield;
        if (r < 0.67) return ItemKind.Mine;
        return ItemKind.OilSlick;
      }
      if (rank >= totalShips - 1) {
        // Back of pack favors offensive missiles & pulse cannon
        if (r < 0.45) return ItemKind.Missile;
        if (r < 0.80) return ItemKind.PulseCannon;
        return ItemKind.Shield;
      }
      if (r < 0.28) return ItemKind.Missile;
      if (r < 0.52) return ItemKind.PulseCannon;
      if (r < 0.70) return ItemKind.Shield;
      if (r < 0.86) return ItemKind.Mine;
      return ItemKind.OilSlick;
    }

    useItem(ship, ships, track, events = null) {
      if (ship.heldItem === ItemKind.None || ship.wreckTimer > 0 || ship.eliminated) return false;
      const kind = ship.heldItem;
      ship.heldItem = ItemKind.None;

      if (kind === ItemKind.Shield) {
        ship.shieldTimer = COMBAT_CFG.SHIELD_DURATION;
        this.particles.spawnBurst(ship.worldPos, [0.22, 1.0, 0.56], 16, 16, 0.45, 0.7);
        if (events && events.onWeaponFire) events.onWeaponFire(ship, kind, null);
        return true;
      }

      if (kind === ItemKind.PulseCannon) {
        ship.pulseTimer = COMBAT_CFG.PULSE_DURATION;
        ship.pulseFireCooldown = 0;
        if (events && events.onWeaponFire) events.onWeaponFire(ship, kind, null);
        return true;
      }

      if (kind === ItemKind.Missile) {
        // Find nearest rival ahead within 320m
        let bestTarget = null;
        let bestDist = 340.0;
        for (const other of ships) {
          if (other === ship || other.eliminated || other.wreckTimer > 0) continue;
          const dS = GameMath.posMod(other.s - ship.s, track.length);
          if (dS > 4.0 && dS < bestDist) {
            bestDist = dS;
            bestTarget = other;
          }
        }
        const mSpeed = Math.max(COMBAT_CFG.MISSILE_MIN_SPEED, ship.speed * COMBAT_CFG.MISSILE_SPEED_MULT);
        this.missiles.push({
          id: this.nextId++,
          owner: ship,
          target: bestTarget,
          s: track.spline.wrapS(ship.s + 4.5),
          lateral: ship.lateral,
          speed: mSpeed,
          age: 0,
          worldPos: Vec3.clone(ship.worldPos),
        });
        this.particles.spawnBurst(ship.worldPos, [1.0, 0.35, 0.20], 10, 14, 0.35, 0.55);
        if (events && events.onWeaponFire) events.onWeaponFire(ship, kind, bestTarget);
        return true;
      }

      if (kind === ItemKind.Mine) {
        const dropS = track.spline.wrapS(ship.s - COMBAT_CFG.MINE_BACK_OFFSET);
        this.mines.push({
          id: this.nextId++,
          owner: ship,
          s: dropS,
          lateral: ship.lateral,
          age: 0,
          armTimer: 0.35,
          worldPos: track.spline.roadPosition(dropS, ship.lateral, 0.9),
        });
        if (events && events.onWeaponFire) events.onWeaponFire(ship, kind, null);
        return true;
      }

      if (kind === ItemKind.OilSlick) {
        const dropS = track.spline.wrapS(ship.s - COMBAT_CFG.OIL_BACK_OFFSET);
        this.oils.push({
          id: this.nextId++,
          owner: ship,
          s: dropS,
          lateral: ship.lateral,
          age: 0,
          armTimer: 0.35,
          worldPos: track.spline.roadPosition(dropS, ship.lateral, 0.12),
        });
        if (events && events.onWeaponFire) events.onWeaponFire(ship, kind, null);
        return true;
      }

      return false;
    }

    step(ships, track, dt, events = null) {
      const len = track.length;

      // 1. Active Pulse Cannon bursts (8 rps)
      for (const ship of ships) {
        if (ship.pulseTimer > 0 && ship.wreckTimer <= 0 && !ship.eliminated) {
          ship.pulseTimer = Math.max(0, ship.pulseTimer - dt);
          ship.pulseFireCooldown -= dt;
          if (ship.pulseFireCooldown <= 0) {
            ship.pulseFireCooldown = 1.0 / COMBAT_CFG.PULSE_RATE;
            const bSpeed = Math.max(COMBAT_CFG.PULSE_MIN_SPEED, ship.speed + COMBAT_CFG.PULSE_ADD_SPEED);
            const side = Math.floor(ship.pulseTimer * 16) % 2 === 0 ? -0.9 : 0.9;
            const spawnS = track.spline.wrapS(ship.s + 3.8);
            const lat = ship.lateral + side;
            this.bolts.push({
              owner: ship,
              s: spawnS,
              lateral: lat,
              speed: bSpeed,
              age: 0,
              worldPos: track.spline.roadPosition(spawnS, lat, 1.15),
            });
            if (events && events.onPulseShot && ship.isPlayer) events.onPulseShot(ship);
          }
        }
      }

      // 2. Step Homing Missiles
      for (let i = this.missiles.length - 1; i >= 0; i--) {
        const m = this.missiles[i];
        m.age += dt;
        if (m.age >= COMBAT_CFG.MISSILE_MAX_AGE) {
          this.particles.spawnBurst(m.worldPos, [1.0, 0.5, 0.15], 10, 14, 0.35, 0.5);
          this.missiles.splice(i, 1);
          continue;
        }
        m.s = track.spline.wrapS(m.s + m.speed * dt);
        if (m.target && !m.target.eliminated && m.target.wreckTimer <= 0) {
          m.lateral += (m.target.lateral - m.lateral) * GameMath.damp(COMBAT_CFG.MISSILE_HOMING_DAMP, dt);
        }
        m.worldPos = track.spline.roadPosition(m.s, m.lateral, 1.25);

        let hit = false;
        for (const s of ships) {
          if (s === m.owner || s.eliminated || s.wreckTimer > 0) continue;
          const dS = Math.abs(GameMath.wrappedDelta(m.s, s.s, len));
          if (dS <= COMBAT_CFG.MISSILE_HIT_S && Math.abs(m.lateral - s.lateral) <= COMBAT_CFG.MISSILE_HIT_LAT) {
            hit = true;
            if (s.shieldTimer > 0) {
              this.particles.spawnBurst(s.worldPos, [0.25, 1.0, 0.6], 20, 22, 0.45, 0.7);
              if (events && events.onHitBlocked) events.onHitBlocked(s, m.owner, ItemKind.Missile);
            } else {
              const dmg = COMBAT_CFG.MISSILE_DMG / s.spec.style.hullArmor;
              ShipPhysics.applyDamage(s, dmg, 'missile', events);
              s.spinoutTimer = Math.max(s.spinoutTimer, COMBAT_CFG.MISSILE_SPIN);
              s.speed *= 0.78;
              this.particles.spawnBurst(s.worldPos, [1.0, 0.25, 0.15], 28, 28, 0.6, 0.85);
              if (events && events.onWeaponHit) events.onWeaponHit(s, m.owner, ItemKind.Missile);
            }
            break;
          }
        }
        if (hit) this.missiles.splice(i, 1);
      }

      // 3. Step Pulse Cannon Bolts
      for (let i = this.bolts.length - 1; i >= 0; i--) {
        const b = this.bolts[i];
        b.age += dt;
        if (b.age >= COMBAT_CFG.PULSE_LIFE) {
          this.bolts.splice(i, 1);
          continue;
        }
        b.s = track.spline.wrapS(b.s + b.speed * dt);
        b.worldPos = track.spline.roadPosition(b.s, b.lateral, 1.15);

        let hit = false;
        for (const s of ships) {
          if (s === b.owner || s.eliminated || s.wreckTimer > 0) continue;
          const dS = Math.abs(GameMath.wrappedDelta(b.s, s.s, len));
          if (dS <= 4.2 && Math.abs(b.lateral - s.lateral) <= COMBAT_CFG.PULSE_HIT_RAD) {
            hit = true;
            if (s.shieldTimer <= 0) {
              ShipPhysics.applyDamage(s, COMBAT_CFG.PULSE_DMG / s.spec.style.hullArmor, 'pulse', events);
              s.speed *= 0.965;
              this.particles.spawnBurst(s.worldPos, [0.22, 0.85, 1.0], 8, 16, 0.3, 0.45);
              if (events && events.onWeaponHit) events.onWeaponHit(s, b.owner, ItemKind.PulseCannon);
            } else {
              this.particles.spawnBurst(s.worldPos, [0.25, 1.0, 0.6], 6, 12, 0.25, 0.4);
            }
            break;
          }
        }
        if (hit) this.bolts.splice(i, 1);
      }

      // 4. Step Plasma Mines
      for (let i = this.mines.length - 1; i >= 0; i--) {
        const mine = this.mines[i];
        mine.age += dt;
        if (mine.armTimer > 0) mine.armTimer -= dt;
        if (mine.age >= COMBAT_CFG.MINE_LIFE) {
          this.mines.splice(i, 1);
          continue;
        }
        let triggered = false;
        for (const s of ships) {
          if (s.eliminated || s.wreckTimer > 0 || s.airborne) continue;
          if (s === mine.owner && mine.armTimer > 0) continue;
          const dS = Math.abs(GameMath.wrappedDelta(mine.s, s.s, len));
          if (dS <= COMBAT_CFG.MINE_HIT_S && Math.abs(mine.lateral - s.lateral) <= COMBAT_CFG.MINE_HIT_LAT) {
            triggered = true;
            if (s.shieldTimer > 0) {
              this.particles.spawnBurst(mine.worldPos, [0.25, 1.0, 0.6], 18, 22, 0.45, 0.7);
              if (events && events.onHitBlocked) events.onHitBlocked(s, mine.owner, ItemKind.Mine);
            } else {
              ShipPhysics.applyDamage(s, COMBAT_CFG.MINE_DMG / s.spec.style.hullArmor, 'mine', events);
              s.spinoutTimer = Math.max(s.spinoutTimer, COMBAT_CFG.MINE_SPIN);
              s.speed *= 0.76;
              this.particles.spawnBurst(mine.worldPos, [1.0, 0.62, 0.12], 26, 26, 0.55, 0.85);
              if (events && events.onWeaponHit) events.onWeaponHit(s, mine.owner, ItemKind.Mine);
            }
            break;
          }
        }
        if (triggered) this.mines.splice(i, 1);
      }

      // 5. Step Oil Slicks
      for (let i = this.oils.length - 1; i >= 0; i--) {
        const oil = this.oils[i];
        oil.age += dt;
        if (oil.armTimer > 0) oil.armTimer -= dt;
        if (oil.age >= COMBAT_CFG.OIL_LIFE) {
          this.oils.splice(i, 1);
          continue;
        }
        for (const s of ships) {
          if (s.eliminated || s.wreckTimer > 0 || s.airborne) continue;
          if (s === oil.owner && oil.armTimer > 0) continue;
          const dS = Math.abs(GameMath.wrappedDelta(oil.s, s.s, len));
          if (dS <= COMBAT_CFG.OIL_HIT_S && Math.abs(oil.lateral - s.lateral) <= COMBAT_CFG.OIL_HIT_LAT) {
            if (s.shieldTimer <= 0 && s.spinoutTimer <= 0.1) {
              s.spinoutTimer = COMBAT_CFG.OIL_SPIN;
              s.speed *= COMBAT_CFG.OIL_SPEED_MULT;
              this.particles.spawnBurst(s.worldPos, [0.78, 0.42, 1.0], 14, 16, 0.45, 0.6);
              if (events && events.onWeaponHit) events.onWeaponHit(s, oil.owner, ItemKind.OilSlick);
            }
            this.oils.splice(i, 1);
            break;
          }
        }
      }

      // 6. Ship-to-Ship Contact Shove + Slipstream Drafting
      for (const s of ships) s.draftLevel = 0;

      for (let i = 0; i < ships.length; i++) {
        const a = ships[i];
        if (a.eliminated || a.wreckTimer > 0) continue;

        for (let j = i + 1; j < ships.length; j++) {
          const b = ships[j];
          if (b.eliminated || b.wreckTimer > 0) continue;

          const dS = GameMath.wrappedDelta(a.s, b.s, len); // >0 if b is ahead of a
          const absS = Math.abs(dS);
          const dLat = b.lateral - a.lateral;
          const absLat = Math.abs(dLat);

          // Slipstream drafting check (6m..55m behind within 3.4m)
          if (absLat < 3.4 && absS >= 6.0 && absS <= 55.0) {
            const strength = 1.0 - (absS - 6.0) / 49.0;
            if (dS > 0 && !a.airborne) a.draftLevel = Math.max(a.draftLevel, strength);
            if (dS < 0 && !b.airborne) b.draftLevel = Math.max(b.draftLevel, strength);
          }

          // Physical ship contact (5.0m x 2.8m exact!)
          if (absS < COMBAT_CFG.CONTACT_S && absLat < COMBAT_CFG.CONTACT_LAT && Math.abs(a.height - b.height) < 2.2) {
            const pushSign = dLat >= 0 ? 1 : -1;
            const overlap = COMBAT_CFG.CONTACT_LAT - absLat;
            a.lateral -= pushSign * overlap * 0.5;
            b.lateral += pushSign * overlap * 0.5;
            a.lateralVel -= pushSign * COMBAT_CFG.CONTACT_SHOVE;
            b.lateralVel += pushSign * COMBAT_CFG.CONTACT_SHOVE;
            a.speed *= COMBAT_CFG.CONTACT_SCRUB_A;
            b.speed *= COMBAT_CFG.CONTACT_SCRUB_B;

            if (a.contactCooldown <= 0 || b.contactCooldown <= 0) {
              a.contactCooldown = COMBAT_CFG.CONTACT_COOLDOWN;
              b.contactCooldown = COMBAT_CFG.CONTACT_COOLDOWN;
              ShipPhysics.applyDamage(a, COMBAT_CFG.CONTACT_DMG / a.spec.style.hullArmor, 'contact', events);
              ShipPhysics.applyDamage(b, COMBAT_CFG.CONTACT_DMG / b.spec.style.hullArmor, 'contact', events);
              const mid = Vec3.lerp(a.worldPos, b.worldPos, 0.5);
              this.particles.spawnBurst(mid, [1.0, 0.9, 0.35], 12, 18, 0.35, 0.5);
              if (events && events.onShipContact) events.onShipContact(a, b);
            }
          }
        }
      }

      this.particles.update(dt);
    }
  }

  // =========================================================================
  // Competitive AI Driver (reverse-engineered from AIDriver.asm + LeagueRules)
  // =========================================================================
  const AI_PILOT_PROFILES = [
    { name: 'VEX',     skill: 1.005, aggression: 0.78, preferredLane: -0.35 },
    { name: 'KAIROS',  skill: 0.985, aggression: 0.65, preferredLane:  0.30 },
    { name: 'NYX',     skill: 0.965, aggression: 0.85, preferredLane: -0.15 },
    { name: 'ORION',   skill: 0.945, aggression: 0.55, preferredLane:  0.42 },
    { name: 'SOLARIS', skill: 0.925, aggression: 0.70, preferredLane:  0.00 },
  ];

  class AIDriver {
    static computeInput(ship, playerShip, allShips, track, combat, raceTime) {
      const profile = AI_PILOT_PROFILES[ship.aiIndex % AI_PILOT_PROFILES.length] || AI_PILOT_PROFILES[0];
      const hw = track.halfWidth - 2.6;
      const len = track.length;

      // 1. Anticipate curvature ahead to hug corner apexes
      const kNear = track.spline.lateralCurvatureAt(ship.s + 32.0);
      const kFar = track.spline.lateralCurvatureAt(ship.s + 78.0);
      const avgK = kNear * 0.6 + kFar * 0.4;
      let targetLat = GameMath.clamp(avgK * 360.0 + profile.preferredLane * hw * 0.35, -hw * 0.82, hw * 0.82);

      // 2. Actively hunt Emerald Energy Strip if hull is low (< 58%)
      if (ship.energy < 0.58) {
        for (const st of track.energyStrips) {
          const dS = GameMath.posMod(st.sStart - ship.s, len);
          if (dS < 130 || GameMath.posMod(ship.s - st.sStart, len) < st.length) {
            targetLat = st.lateral;
            break;
          }
        }
      } else {
        // Seek nearest Boost Pad ahead (15..110m)
        let bestPadDist = 115;
        for (const pad of track.boostPads) {
          const dS = GameMath.posMod(pad.s - ship.s, len);
          if (dS > 12 && dS < bestPadDist) {
            bestPadDist = dS;
            targetLat = pad.lateral;
          }
        }
        // Or seek Item Pad if empty-handed
        if (ship.heldItem === ItemKind.None && bestPadDist > 75) {
          for (const ip of track.itemPads) {
            const dS = GameMath.posMod(ip.s - ship.s, len);
            if (dS > 10 && dS < 85) {
              targetLat = ip.lateral;
              break;
            }
          }
        }
      }

      // 3. Dodge deployed Mines & Oil Slicks ahead
      for (const haz of [...combat.mines, ...combat.oils]) {
        const dS = GameMath.posMod(haz.s - ship.s, len);
        if (dS > 4 && dS < 65 && Math.abs(haz.lateral - targetLat) < 4.2) {
          targetLat = haz.lateral > 0 ? Math.max(-hw * 0.78, haz.lateral - 6.0) : Math.min(hw * 0.78, haz.lateral + 6.0);
        }
      }

      // 4. Clean overtaking around slower ships directly ahead
      for (const other of allShips) {
        if (other === ship || other.eliminated) continue;
        const dS = GameMath.posMod(other.s - ship.s, len);
        if (dS > 3 && dS < 32 && Math.abs(other.lateral - ship.lateral) < 3.6) {
          const passDir = other.lateral > 0 ? -1 : 1;
          targetLat = GameMath.clamp(other.lateral + passDir * 5.2, -hw * 0.85, hw * 0.85);
        }
      }

      // 5. PD steering controller + airbrake snap in sharp corners
      const latErr = targetLat - ship.lateral;
      const steer = GameMath.clamp(latErr * 0.24 - ship.lateralVel * 0.055, -1.0, 1.0);
      const airbrakeLeft = steer < -0.72 && Math.abs(kNear) > 0.009;
      const airbrakeRight = steer > 0.72 && Math.abs(kNear) > 0.009;

      // 6. Rubber-banding & League Ace Bonus (exact LeagueRules bounds!)
      let throttle = profile.skill + LeagueRules.rivalAceBonus(ship.league);
      if (playerShip && !playerShip.eliminated && !ship.finished) {
        const distGap = ship.totalDistance - playerShip.totalDistance; // >0 means AI ahead
        const lo = LeagueRules.rubberBandLo(ship.league);
        const hi = LeagueRules.rubberBandHi(ship.league);
        if (distGap > 65) {
          const factor = GameMath.clamp((distGap - 65) / 260, 0, 1);
          throttle = GameMath.lerp(throttle, lo, factor);
        } else if (distGap < -55) {
          const factor = GameMath.clamp((-distGap - 55) / 240, 0, 1);
          throttle = GameMath.lerp(throttle, hi, factor);
        }
      }
      // Gentle start-line stagger + speed modulation
      throttle = GameMath.clamp(throttle + Math.sin(raceTime * 0.65 + ship.aiIndex * 1.9) * 0.025, 0.84, 1.08);

      // 7. Tactical Boost on straights
      const boost =
        ship.boostMeter > 0.62 &&
        Math.abs(kNear) < 0.007 &&
        Math.abs(kFar) < 0.009 &&
        raceTime > 2.5 &&
        (playerShip ? ship.totalDistance - playerShip.totalDistance < 120 : true);

      // 8. Tactical Weapon Usage
      let useItem = false;
      if (ship.heldItem !== ItemKind.None && raceTime > 4.0) {
        if (ship.heldItem === ItemKind.Shield && (ship.energy < 0.65 || Math.random() < 0.01)) {
          useItem = true;
        } else if (ship.heldItem === ItemKind.Missile || ship.heldItem === ItemKind.PulseCannon) {
          // Fire when a rival is 15..160m ahead
          for (const other of allShips) {
            if (other === ship || other.eliminated) continue;
            const dS = GameMath.posMod(other.s - ship.s, len);
            if (dS > 14 && dS < 165 && Math.abs(other.lateral - ship.lateral) < 6.0) {
              useItem = Math.random() < 0.04 * profile.aggression;
              break;
            }
          }
        } else if (ship.heldItem === ItemKind.Mine || ship.heldItem === ItemKind.OilSlick) {
          // Drop when a rival is 10..65m directly behind
          for (const other of allShips) {
            if (other === ship || other.eliminated) continue;
            const dS = GameMath.posMod(ship.s - other.s, len);
            if (dS > 10 && dS < 65 && Math.abs(other.lateral - ship.lateral) < 5.5) {
              useItem = Math.random() < 0.05 * profile.aggression;
              break;
            }
          }
        }
      }

      return {
        throttle: Math.min(1.0, throttle),
        brake: false,
        steer,
        airbrakeLeft,
        airbrakeRight,
        boost,
        useItem,
      };
    }
  }

  NL.COMBAT_CFG = COMBAT_CFG;
  NL.ParticleSystem = ParticleSystem;
  NL.RaceCombat = RaceCombat;
  NL.AI_PILOT_PROFILES = AI_PILOT_PROFILES;
  NL.AIDriver = AIDriver;
})(typeof window !== 'undefined' ? window : globalThis);
