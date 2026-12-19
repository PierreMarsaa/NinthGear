// Exact 120Hz anti-gravity hovercraft physics reverse-engineered from ShipPhysics.Step
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const { Vec3, GameMath, LeagueRules, VisualConstants, ItemKind } = NL;

  const STEP_SIZE = VisualConstants.STEP_SIZE; // 1 / 120
  const GRAVITY = 9.81;
  const AERO_BRAKE_DRAG = 0.48;
  const AIRBRAKE_ATTACK = 18.0;
  const AIRBRAKE_RELEASE = 11.0;
  const STEER_DAMP = 12.0;
  const OVERSPEED_DECAY = 2.6;
  const SHIP_HALF_WIDTH = 1.65;

  class ShipState {
    constructor(opts) {
      this.id = opts.id;
      this.name = opts.name;
      this.isPlayer = Boolean(opts.isPlayer);
      this.spec = opts.spec;
      this.livery = opts.livery;
      this.league = opts.league;
      this.aiIndex = opts.aiIndex ?? -1;

      this.reset(opts.startS || 0, opts.startLat || 0);
    }

    reset(startS = 0, startLat = 0) {
      this.s = startS;
      this.totalDistance = startS;
      this.lateral = startLat;
      this.lateralVel = 0;
      this.speed = 0;
      this.height = 0;
      this.heightVel = 0;
      this.landingDip = 0;
      this.airborne = false;
      this.airborneTime = 0;

      // Control smoothing
      this.steerSmoothed = 0;
      this.airbrakeLeft = 0;
      this.airbrakeRight = 0;
      this.visualRoll = 0;
      this.visualYaw = 0;
      this.visualPitch = 0;
      this.hoverPhase = Math.random() * Math.PI * 2;

      // Boost & Energy
      this.energy = 1.0;       // Hull integrity [0..1]
      this.boostMeter = 0.65;  // Start with 65% turbo charge
      this.boostTimer = 0;
      this.boostCooldown = 0;
      this.boostIntensity = 0; // Smoothed [0..1] for camera FOV, exhaust flare, audio
      this.onBoostPad = false;
      this.boostPadLatched = false;
      this.onEnergyStrip = false;
      this.draftLevel = 0;

      // Combat & Status
      this.heldItem = ItemKind.None;
      this.shieldTimer = 0;
      this.pulseTimer = 0;
      this.pulseFireCooldown = 0;
      this.spinoutTimer = 0;
      this.spinoutAngle = 0;
      this.hitFlashTimer = 0;
      this.contactCooldown = 0;
      this.wallHitCooldown = 0;
      this.wallScraping = false;
      this.wreckTimer = 0;
      this.eliminated = false;

      // Race telemetry
      this.lap = 1;
      this.lapStartTime = 0;
      this.bestLapTime = Infinity;
      this.lastLapTime = 0;
      this.lapTimes = [];
      this.finished = false;
      this.finishTime = 0;
      this.rank = 1;
      this.maxSpeedReached = 0;
      this.boostPadsHit = 0;
      this.coinsCollected = 0;

      // Cached world-space basis for renderer & combat
      this.worldPos = Vec3.create(0, 0, 0);
      this.worldForward = Vec3.create(0, 0, 1);
      this.worldUp = Vec3.create(0, 1, 0);
      this.worldRight = Vec3.create(1, 0, 0);
      this.trailPoints = []; // Wingtip neon trail ring buffer
    }

    get cruiseSpeed() {
      const scale = LeagueRules.speedScale(this.league);
      return (this.spec.tuning.thrust * scale) / this.spec.tuning.drag;
    }

    get boostCeiling() {
      return this.spec.tuning.boostCeiling * LeagueRules.speedScale(this.league);
    }

    get speedKmh() {
      return Math.round(this.speed * 3.6);
    }
  }

  class ShipPhysics {
    static step(ship, input, track, raceTime, dt = STEP_SIZE, events = null) {
      const tuning = ship.spec.tuning;
      const style = ship.spec.style;
      const leagueScale = LeagueRules.speedScale(ship.league);
      const cruise = (tuning.thrust * leagueScale) / tuning.drag;
      const ceiling = tuning.boostCeiling * leagueScale;

      // Decrement status timers
      if (ship.shieldTimer > 0) ship.shieldTimer = Math.max(0, ship.shieldTimer - dt);
      if (ship.hitFlashTimer > 0) ship.hitFlashTimer = Math.max(0, ship.hitFlashTimer - dt);
      if (ship.contactCooldown > 0) ship.contactCooldown = Math.max(0, ship.contactCooldown - dt);
      if (ship.wallHitCooldown > 0) ship.wallHitCooldown = Math.max(0, ship.wallHitCooldown - dt);
      if (ship.boostCooldown > 0) ship.boostCooldown = Math.max(0, ship.boostCooldown - dt);

      // Handle wreck respawn countdown
      if (ship.wreckTimer > 0) {
        ship.wreckTimer -= dt;
        ship.speed *= Math.exp(-3.0 * dt);
        ship.lateralVel *= Math.exp(-4.0 * dt);
        if (ship.wreckTimer <= 0) {
          ship.wreckTimer = 0;
          ship.energy = 0.65;
          ship.lateral = 0;
          ship.lateralVel = 0;
          ship.speed = cruise * 0.45;
          ship.shieldTimer = 2.0;
          ship.spinoutTimer = 0;
          if (events && events.onRespawn) events.onRespawn(ship);
        }
        ShipPhysics.updateWorldTransform(ship, track, raceTime, dt);
        return;
      }

      if (ship.eliminated) {
        ship.speed *= Math.exp(-2.2 * dt);
        ShipPhysics.updateWorldTransform(ship, track, raceTime, dt);
        return;
      }

      // Spinout handling
      let controlAuth = 1.0;
      if (ship.spinoutTimer > 0) {
        ship.spinoutTimer = Math.max(0, ship.spinoutTimer - dt);
        ship.spinoutAngle += dt * 11.5;
        controlAuth = 0.25;
        ship.speed *= Math.exp(-0.55 * dt);
      } else {
        ship.spinoutAngle *= Math.exp(-10.0 * dt);
      }

      // 1. Airbrakes (attack 18/s, release 11/s — exact ShipPhysics.asm)
      const targetAbL = input.airbrakeLeft ? 1.0 : 0.0;
      const targetAbR = input.airbrakeRight ? 1.0 : 0.0;
      ship.airbrakeLeft += (targetAbL - ship.airbrakeLeft) * GameMath.damp(targetAbL > ship.airbrakeLeft ? AIRBRAKE_ATTACK : AIRBRAKE_RELEASE, dt);
      ship.airbrakeRight += (targetAbR - ship.airbrakeRight) * GameMath.damp(targetAbR > ship.airbrakeRight ? AIRBRAKE_ATTACK : AIRBRAKE_RELEASE, dt);
      const abNet = ship.airbrakeRight - ship.airbrakeLeft;
      const bothAirbrakes = ship.airbrakeLeft > 0.5 && ship.airbrakeRight > 0.5;

      // 2. Steering smoothing (damp rate 12.0 — exact ShipPhysics.asm)
      const rawSteer = GameMath.clamp(input.steer || 0, -1, 1) * controlAuth;
      ship.steerSmoothed += (rawSteer - ship.steerSmoothed) * GameMath.damp(STEER_DAMP, dt);

      // 3. Manual Turbo Boost trigger
      if (input.boost && ship.boostTimer <= 0 && ship.boostCooldown <= 0 && ship.spinoutTimer <= 0) {
        if (ship.boostMeter >= 0.20) {
          ship.boostTimer = tuning.boostDuration * Math.min(1.0, ship.boostMeter / 0.45);
          ship.boostMeter = Math.max(0, ship.boostMeter - 0.42);
          ship.boostCooldown = 0.35;
          if (events && events.onBoostStart) events.onBoostStart(ship, false);
        } else if (ship.energy > 0.28 && ship.isPlayer) {
          // Emergency overdrive draws exact ShipTuning.BoostCost (8% hull)
          ship.energy = Math.max(0.10, ship.energy - tuning.boostCost * 0.01);
          ship.boostTimer = tuning.boostDuration * 0.85;
          ship.boostCooldown = 0.55;
          if (events && events.onBoostStart) events.onBoostStart(ship, true);
        }
      }

      const boosting = ship.boostTimer > 0;
      if (boosting) {
        ship.boostTimer = Math.max(0, ship.boostTimer - dt);
      } else {
        // Passive boost trickle + drafting recharge (rewarding boost pads & drafting!)
        ship.boostMeter = Math.min(1.0, ship.boostMeter + (0.065 + ship.draftLevel * 0.22) * dt);
      }

      // 4. Longitudinal Acceleration (Thrust, Quadratic/Linear Drag, Aero Brake, Slope Gravity, Boost)
      const frame = track.spline.frameAt(ship.s);
      const throttle = ship.finished ? 0.55 : GameMath.clamp(input.throttle ?? 1.0, 0, 1);
      const brake = input.brake || bothAirbrakes ? 1.0 : 0.0;

      // Base thrust & drag equilibrium -> CruiseSpeed = thrust / drag
      let accel = throttle * tuning.thrust * leagueScale - tuning.drag * ship.speed;

      // Speed bonus when accelerating from low velocity (snappy launch)
      if (ship.speed < cruise * 0.55 && throttle > 0.1) {
        accel += tuning.thrust * leagueScale * 0.65 * (1.0 - ship.speed / (cruise * 0.55));
      }

      // Aerodynamic brake drag (0.48)
      if (brake > 0) {
        accel -= (AERO_BRAKE_DRAG * ship.speed + 22.0) * brake;
      }

      // Single airbrake slight cornering speed scrub
      if (!bothAirbrakes && Math.abs(abNet) > 0.05) {
        accel -= Math.abs(abNet) * 0.14 * ship.speed;
      }

      // Slope gravity along spline tangent
      accel -= GRAVITY * frame.forward.y * 1.35;

      // Drafting slipstream bonus
      if (ship.draftLevel > 0.02) {
        accel += ship.draftLevel * 16.0 * leagueScale;
      }

      // Active nitro boost impulse
      if (boosting) {
        accel += tuning.boostAccel * leagueScale;
      }

      // Apply velocity integration
      ship.speed += accel * dt;

      // Overspeed decay when above ceiling (exact 2.6 rate)
      const maxAllowed = boosting ? ceiling : cruise + ship.draftLevel * 12.0;
      if (!boosting && !ship.onBoostPad && ship.speed > maxAllowed) {
        ship.speed -= OVERSPEED_DECAY * (ship.speed - maxAllowed) * dt;
      }
      if (boosting && ship.speed > ceiling) {
        ship.speed -= OVERSPEED_DECAY * 2.2 * (ship.speed - ceiling) * dt;
      }
      ship.speed = Math.max(0, Math.min(ceiling * 1.08, ship.speed));

      // 5. Lateral Movement & Cornering Centrifugal Drift
      const speedSteerFactor = 0.5 + 0.5 * Math.min(1.0, ship.speed / Math.max(10, cruise));
      const steerForce = ship.steerSmoothed * tuning.lateralAccel * style.turnGrip * speedSteerFactor;
      const airbrakeForce = abNet * 36.0 * style.airbrakeStrength * speedSteerFactor;

      // Subtle centrifugal push outward in sharp curves (compensated by banking + airbrakes!)
      const centrifugal = -frame.curvature * ship.speed * ship.speed * 0.11 * style.driftSlip;

      // Lateral grip damping (lower when drifting/airbraking for slick AG slide)
      const latDamp = (4.6 * style.turnGrip) / Math.max(0.65, style.driftSlip) * (ship.airborne ? 0.35 : 1.0);
      const latAccel = (steerForce + airbrakeForce + centrifugal) * (ship.airborne ? 0.45 : 1.0) - ship.lateralVel * latDamp;
      ship.lateralVel += latAccel * dt;
      ship.lateral += ship.lateralVel * dt;

      // 6. Track Boundary Wall Clamping & Bounce Damage
      const maxLat = track.halfWidth - SHIP_HALF_WIDTH;
      ship.wallScraping = false;
      if (Math.abs(ship.lateral) > maxLat) {
        const sign = ship.lateral > 0 ? 1 : -1;
        const impactVel = Math.abs(ship.lateralVel);
        ship.lateral = sign * maxLat;
        ship.lateralVel = -sign * Math.min(11.0, Math.max(1.8, impactVel * 0.34));
        ship.speed *= Math.exp(-0.42 * dt);
        ship.wallScraping = true;

        if (ship.wallHitCooldown <= 0) {
          ship.wallHitCooldown = 0.28;
          if (impactVel > 4.0) ship.speed *= 0.95;
          const dmg =
            ship.shieldTimer > 0
              ? 0
              : GameMath.clamp((0.015 + impactVel * 0.0042) * (tuning.wallDamageScale / style.hullArmor), 0.012, 0.13);
          if (dmg > 0) {
            ShipPhysics.applyDamage(ship, dmg, 'wall', events);
          }
          if (events && events.onWallHit) events.onWallHit(ship, sign, impactVel);
        }
      }

      // 7. Advance Distance Along Closed Track Spline + Lap Detection
      const ds = ship.speed * dt;
      const prevTotal = ship.totalDistance;
      ship.totalDistance += ds;
      ship.s = track.spline.wrapS(ship.s + ds);
      if (ship.speed > ship.maxSpeedReached) ship.maxSpeedReached = ship.speed;

      // Check Lap Crossings (totalDistance crosses multiples of track.length)
      const prevLapIdx = Math.floor(prevTotal / track.length);
      const newLapIdx = Math.floor(ship.totalDistance / track.length);
      if (newLapIdx > prevLapIdx && !ship.finished && prevTotal > 20) {
        const lapTime = Math.max(1.0, raceTime - ship.lapStartTime);
        ship.lastLapTime = lapTime;
        ship.lapTimes.push(lapTime);
        if (lapTime < ship.bestLapTime) ship.bestLapTime = lapTime;
        ship.lapStartTime = raceTime;
        ship.lap = newLapIdx + 1;
        if (events && events.onLapComplete) events.onLapComplete(ship, newLapIdx, lapTime);
      }

      // 8. Track Features (Boost Pads, Energy Strips, Jump Ramps, Item Pads, Coins)
      ship.onBoostPad = false;
      ship.onEnergyStrip = false;

      if (!ship.airborne) {
        // Boost Pads (exact: +280 m/s^2, +0.60/s boostMeter)
        let hitPad = false;
        for (let i = 0; i < track.boostPads.length; i++) {
          const pad = track.boostPads[i];
          const dS = GameMath.wrappedDelta(pad.s, ship.s, track.length);
          if (Math.abs(dS) <= pad.length * 0.5 && Math.abs(ship.lateral - pad.lateral) <= pad.halfWidth + 1.0) {
            hitPad = true;
            ship.onBoostPad = true;
            ship.speed = Math.min(ceiling * 1.08, ship.speed + 280.0 * dt);
            ship.boostMeter = Math.min(1.0, ship.boostMeter + 0.60 * dt);
            break;
          }
        }
        if (hitPad && !ship.boostPadLatched) {
          ship.boostPadLatched = true;
          ship.boostPadsHit++;
          if (events && events.onBoostPad) events.onBoostPad(ship);
        } else if (!hitPad) {
          ship.boostPadLatched = false;
        }

        // Emerald Energy Strips (exact: +0.40/s hull repair, +0.25/s boostMeter)
        for (let i = 0; i < track.energyStrips.length; i++) {
          const st = track.energyStrips[i];
          const dS = GameMath.posMod(ship.s - st.sStart, track.length);
          if (dS <= st.length && Math.abs(ship.lateral - st.lateral) <= st.halfWidth + 0.8) {
            ship.onEnergyStrip = true;
            ship.energy = Math.min(1.0, ship.energy + 0.40 * dt);
            ship.boostMeter = Math.min(1.0, ship.boostMeter + 0.25 * dt);
            break;
          }
        }

        // Jump Gap Takeoff Lip (sleek low-altitude AG leap over open chasm — never skyrockets!)
        const activeGap = track.containsGap ? track.containsGap(ship.s) : null;
        if (activeGap) {
          ship.airborne = true;
          ship.airborneTime = 0;
          ship.height = Math.max(ship.height, activeGap.rampHeight);
          // Crisp bounded vertical takeoff: ~2.6m..3.8m peak height across all leagues!
          ship.heightVel = GameMath.clamp(ship.speed * 0.088, 10.6, 15.0);
          if (events && events.onJump) events.onJump(ship);
        }

        // Item Pads
        if (ship.heldItem === ItemKind.None && events && events.onItemPad) {
          for (let i = 0; i < track.itemPads.length; i++) {
            const ip = track.itemPads[i];
            const dS = GameMath.wrappedDelta(ip.s, ship.s, track.length);
            if (Math.abs(dS) <= ip.length * 0.55 && Math.abs(ship.lateral - ip.lateral) <= ip.halfWidth + 1.0) {
              events.onItemPad(ship, ip);
              break;
            }
          }
        }
      }

      // Coins (collectible by player, aerial or grounded within height 5m)
      if (ship.isPlayer && ship.height < 5.5) {
        for (let i = 0; i < track.coins.length; i++) {
          const c = track.coins[i];
          if (c.collected) continue;
          const dS = GameMath.wrappedDelta(c.s, ship.s, track.length);
          if (Math.abs(dS) <= 4.2 && Math.abs(ship.lateral - c.lateral) <= 3.6) {
            c.collected = true;
            ship.coinsCollected++;
            if (events && events.onCoin) events.onCoin(ship, c);
          }
        }
      }

      // 9. Airborne Vertical Physics, Magnetic Track Catch-Pull, & Hover Cushion Suspension
      if (ship.airborne) {
        ship.airborneTime += dt;
        const overGap = track.containsGap ? track.containsGap(ship.s) : null;
        // League-scaled AG gravity + magnetic landing-deck pull so jumps land crisply past the gap (~0.55s)
        let airGrav = 46.0 * Math.pow(leagueScale, 1.35);
        if (!overGap) airGrav += 18.0; // magnetic catch field once back over solid road deck!
        if (brake > 0) airGrav += 12.0; // brake dive to touch down early
        ship.heightVel -= airGrav * dt;
        ship.height += ship.heightVel * dt;

        if (overGap) {
          // If a very slow ship falls deep into the open chasm, auto-recover onto landing deck
          if (ship.height < -10.0) {
            ship.s = track.spline.wrapS(overGap.s + overGap.length + 6.0);
            ship.totalDistance += overGap.length * 0.5;
            ship.lateral *= 0.4;
            ship.lateralVel = 0;
            ship.height = 0;
            ship.heightVel = 0;
            ship.landingDip = -0.25;
            ship.airborne = false;
            ship.speed = Math.max(ship.speed, cruise * 0.6);
            ShipPhysics.applyDamage(ship, 0.12, 'gap', events);
            ship.shieldTimer = Math.max(ship.shieldTimer, 1.5);
          }
        } else {
          const deckLift = track.maxRampLift ? track.maxRampLift(ship.s) : 0;
          if (ship.height <= deckLift) {
            const impactDown = Math.abs(ship.heightVel);
            ship.height = deckLift;
            ship.heightVel = 0;
            ship.landingDip = -GameMath.clamp(impactDown * 0.015, 0.08, 0.28);
            ship.airborne = false;
            if (events && events.onLand) events.onLand(ship);
          }
        }
      } else {
        // Grounded: smoothly ride integrated cubic JumpGap approach ramps + settle hover cushion!
        ship.height = track.maxRampLift ? track.maxRampLift(ship.s) : 0;
        if (ship.landingDip) {
          ship.landingDip += (0 - ship.landingDip) * GameMath.damp(12.0, dt);
          if (Math.abs(ship.landingDip) < 0.002) ship.landingDip = 0;
        }
      }

      // 10. Visual Attitude & Boost Intensity Smoothing
      const targetBoostVis = boosting || ship.onBoostPad ? 1.0 : 0.0;
      ship.boostIntensity += (targetBoostVis - ship.boostIntensity) * GameMath.damp(8.0, dt);

      const targetRoll = GameMath.clamp(ship.steerSmoothed * 0.42 + abNet * 0.28, -0.68, 0.68);
      ship.visualRoll += (targetRoll - ship.visualRoll) * GameMath.damp(10.0, dt);

      const targetYaw = GameMath.clamp(ship.steerSmoothed * 0.14 + abNet * 0.20, -0.35, 0.35);
      ship.visualYaw += (targetYaw - ship.visualYaw) * GameMath.damp(9.0, dt);

      const slopePitch = track.rampSlopeAt ? track.rampSlopeAt(ship.s) : 0;
      const targetPitch = ship.airborne
        ? GameMath.clamp(ship.heightVel * 0.011, -0.14, 0.16)
        : slopePitch > 0.005
        ? slopePitch * 0.9
        : boosting
        ? 0.04
        : 0.0;
      ship.visualPitch += (targetPitch - ship.visualPitch) * GameMath.damp(9.0, dt);

      // Update world transform for rendering & combat
      ShipPhysics.updateWorldTransform(ship, track, raceTime, dt);
    }

    static applyDamage(ship, amount, source, events = null) {
      if (ship.shieldTimer > 0 || ship.wreckTimer > 0 || ship.eliminated || ship.finished) return false;
      ship.energy = Math.max(0, ship.energy - amount);
      ship.hitFlashTimer = 0.25;
      if (ship.energy <= 0) {
        ship.wreckTimer = 1.15;
        ship.boostTimer = 0;
        ship.pulseTimer = 0;
        if (events && events.onWreck) events.onWreck(ship, source);
        return true;
      }
      return false;
    }

    static updateWorldTransform(ship, track, raceTime, dt) {
      const bob = ship.airborne
        ? 0
        : Math.sin(raceTime * VisualConstants.HOVER_BOB_RATE + ship.hoverPhase) * VisualConstants.HOVER_BOB_AMP;
      const baseH = VisualConstants.HOVER_HEIGHT + bob + (ship.landingDip || 0);

      let fwd, up, right;
      const curl = track.curlAt ? track.curlAt(ship.s) : 0;
      if (curl > 0.002 && !ship.airborne && track.surfaceFrameAt) {
        // Ride seamlessly up curved CurlSurface half-pipe / cyber-tube walls!
        const sf = track.surfaceFrameAt(ship.s, ship.lateral, baseH);
        ship.worldPos = sf.position;
        fwd = sf.forward;
        up = sf.up;
        right = sf.right;
      } else {
        const f = track.spline.frameAt(ship.s);
        const totalH = baseH + ship.height;
        ship.worldPos = {
          x: f.position.x + f.right.x * ship.lateral + f.up.x * totalH,
          y: f.position.y + f.right.y * ship.lateral + f.up.y * totalH,
          z: f.position.z + f.right.z * ship.lateral + f.up.z * totalH,
        };
        fwd = f.forward;
        up = f.up;
        right = f.right;
      }

      const totalYaw = ship.visualYaw + ship.spinoutAngle;
      if (Math.abs(totalYaw) > 1e-4) {
        fwd = Vec3.rotateAxisAngle(fwd, up, -totalYaw);
        right = Vec3.normalize(Vec3.cross(fwd, up));
      }
      if (Math.abs(ship.visualPitch) > 1e-4) {
        fwd = Vec3.rotateAxisAngle(fwd, right, ship.visualPitch);
        up = Vec3.normalize(Vec3.cross(right, fwd));
      }
      if (Math.abs(ship.visualRoll) > 1e-4) {
        up = Vec3.rotateAxisAngle(up, fwd, ship.visualRoll);
        right = Vec3.normalize(Vec3.cross(fwd, up));
      }

      ship.worldForward = Vec3.normalize(fwd);
      ship.worldUp = Vec3.normalize(up);
      ship.worldRight = Vec3.normalize(right);

      // Update wingtip neon ribbon trail (sample every ~3.2m)
      if (dt > 0 && ship.speed > 15 && ship.wreckTimer <= 0) {
        const last = ship.trailPoints[ship.trailPoints.length - 1];
        if (!last || Vec3.dist(last.center, ship.worldPos) > 3.2) {
          const span = 2.0;
          const tail = Vec3.addScaled(ship.worldPos, ship.worldForward, -2.2);
          ship.trailPoints.push({
            center: Vec3.clone(tail),
            left: Vec3.addScaled(tail, ship.worldRight, -span),
            right: Vec3.addScaled(tail, ship.worldRight, span),
            boost: ship.boostIntensity,
          });
          if (ship.trailPoints.length > 24) ship.trailPoints.shift();
        }
      }
    }
  }

  NL.ShipState = ShipState;
  NL.ShipPhysics = ShipPhysics;
})(typeof window !== 'undefined' ? window : globalThis);
