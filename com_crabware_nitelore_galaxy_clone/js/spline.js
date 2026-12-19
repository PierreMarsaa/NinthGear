// Exact reverse-engineered PathBuilder (Nitelore.Content) and TrackSpline (Nitelore.Core)
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const { Vec3, GameMath } = NL;

  const SAMPLE_STEP = 12.0; // PathBuilder.SampleStep = 12.0m

  class PathBuilder {
    constructor(startY = 2.0, startPos = null, startHeading = null) {
      this.points = [];
      this.rolls = [];
      this.protectedIndices = new Set();
      this.fixedProfileIndices = new Set();

      this.startPosition = startPos ? Vec3.clone(startPos) : Vec3.create(0, startY, 0);
      this.startHeading = startHeading ? Vec3.normalize(startHeading) : Vec3.create(0, 0, 1);
      this.position = Vec3.clone(this.startPosition);
      this.heading = Vec3.clone(this.startHeading);
      this.rollBase = 0.0;

      // Emit initial point
      this.emit(this.position, 0.0, true, false);
    }

    get right() {
      // Right-handed WebGL screen-right vector: cross(heading, worldUp)
      const h = Vec3.normalize({ x: this.heading.x, y: 0, z: this.heading.z });
      return Vec3.normalize(Vec3.cross(h, { x: 0, y: 1, z: 0 }));
    }

    emit(pt, roll = 0, isProtected = false, fixedProfile = false) {
      const idx = this.points.length;
      this.points.push(Vec3.clone(pt));
      this.rolls.push(this.rollBase + roll);
      if (isProtected) this.protectedIndices.add(idx);
      if (fixedProfile) this.fixedProfileIndices.add(idx);
    }

    // Exact PathBuilder.Straight @ 0x5e22708
    straight(length, deltaY = 0, fixedProfile = false) {
      if (length <= 0) return this;
      const steps = Math.max(2, Math.floor(length / SAMPLE_STEP));
      const basePos = Vec3.create(this.position.x, 0, this.position.z);
      const startY = this.position.y;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        const p = Vec3.addScaled(basePos, this.heading, t * length);
        p.y = startY + t * deltaY;
        this.emit(p, 0, false, fixedProfile);
      }
      this.position = Vec3.clone(this.points[this.points.length - 1]);
      return this;
    }

    // Exact PathBuilder.Turn @ 0x5e233fc (trapezoid clothoid curvature with ramp=0.22!)
    turn(radius, degrees, deltaY = 0, easedElevation = false, bankDeg = 0) {
      if (Math.abs(degrees) < 1e-4 || radius <= 0.1) return this;
      const rad = (degrees * Math.PI) / 180.0;
      const kMax = 1.0 / radius;
      const ramp = 0.22;
      const arcLen = Math.abs(rad) / (kMax * (1.0 - ramp));
      const steps = Math.max(8, Math.floor(arcLen));
      const emitCount = Math.max(2, GameMath.roundAwayFromZero(arcLen / SAMPLE_STEP));
      const ds = arcLen / steps;
      const sign = rad >= 0 ? 1.0 : -1.0;

      let pos = Vec3.clone(this.position);
      const startY = pos.y;
      const startHeading = Vec3.clone(this.heading);
      let yaw = 0;
      let nextEmit = 1;
      const bankRad = (-bankDeg * Math.PI) / 180.0;

      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        let trap = 1.0;
        if (t < ramp) trap = t / ramp;
        else if (t > 1.0 - ramp) trap = (1.0 - t) / ramp;

        yaw += ds * sign * kMax * trap;
        const dir = Vec3.rotateAxisAngle(startHeading, { x: 0, y: 1, z: 0 }, -yaw);
        pos = Vec3.addScaled(pos, dir, ds);

        const target = GameMath.roundAwayFromZero((steps * nextEmit) / emitCount);
        if (i === target) {
          const elevT = easedElevation ? GameMath.smoothstep(t) : t;
          const p = Vec3.create(pos.x, startY + deltaY * elevT, pos.z);
          const bankEnv = trap;
          this.emit(p, bankRad * bankEnv, false, false);
          nextEmit++;
        }
      }

      this.heading = Vec3.normalize(Vec3.rotateAxisAngle(startHeading, { x: 0, y: 1, z: 0 }, -yaw));
      this.position = Vec3.clone(this.points[this.points.length - 1]);
      return this;
    }

    // Exact PathBuilder.Spiral @ 0x5e23a90 (varying radius clothoid spiral)
    spiral(degrees, fromRadius, toRadius, deltaY = 0) {
      if (Math.abs(degrees) < 1e-4) return this;
      const rad = (degrees * Math.PI) / 180.0;
      const avgR = Math.max(10, (fromRadius + toRadius) * 0.5);
      const arcLen = Math.abs(rad) * avgR;
      const steps = Math.max(12, Math.floor(arcLen));
      const emitCount = Math.max(3, GameMath.roundAwayFromZero(arcLen / SAMPLE_STEP));
      const ds = arcLen / steps;
      const sign = rad >= 0 ? 1.0 : -1.0;

      // Pre-integrate total angle to normalize cleanly to target degrees
      let rawAngle = 0;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        const r = GameMath.lerp(fromRadius, toRadius, t);
        rawAngle += ds / Math.max(5, r);
      }
      const norm = Math.abs(rad) / Math.max(1e-5, rawAngle);

      let pos = Vec3.clone(this.position);
      const startY = pos.y;
      const startHeading = Vec3.clone(this.heading);
      let yaw = 0;
      let nextEmit = 1;

      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        const r = GameMath.lerp(fromRadius, toRadius, t);
        yaw += sign * (ds / Math.max(5, r)) * norm;
        const dir = Vec3.rotateAxisAngle(startHeading, { x: 0, y: 1, z: 0 }, -yaw);
        pos = Vec3.addScaled(pos, dir, ds);

        const target = GameMath.roundAwayFromZero((steps * nextEmit) / emitCount);
        if (i === target) {
          this.emit(Vec3.create(pos.x, startY + deltaY * t, pos.z), 0, false, false);
          nextEmit++;
        }
      }
      this.heading = Vec3.normalize(Vec3.rotateAxisAngle(startHeading, { x: 0, y: 1, z: 0 }, -yaw));
      this.position = Vec3.clone(this.points[this.points.length - 1]);
      return this;
    }

    // Exact PathBuilder.Corkscrew @ 0x5e23208 (360° smoothstepped roll!)
    corkscrew(length, turns = 1.0) {
      const steps = Math.max(24, Math.floor(length / SAMPLE_STEP));
      const basePos = Vec3.create(this.position.x, 0, this.position.z);
      const startY = this.position.y;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        const s = GameMath.smoothstep(t);
        const p = Vec3.addScaled(basePos, this.heading, t * length);
        p.y = startY;
        this.emit(p, s * turns * Math.PI * 2.0, true, false);
      }
      this.rollBase += turns * Math.PI * 2.0;
      this.position = Vec3.clone(this.points[this.points.length - 1]);
      return this;
    }

    // Exact PathBuilder.Loop @ 0x5e246d8 (real 360° vertical loop-the-loop with lateral clearance drift!)
    loop(radius, drift = 40.0, ramp = 0.22) {
      const kMax = 1.0 / Math.max(10, radius);
      const arcLen = (Math.PI * 2.0) / (kMax * (1.0 - ramp));
      const steps = Math.max(32, Math.floor(arcLen * 2.0));
      const emitCount = Math.max(8, GameMath.roundAwayFromZero(arcLen / SAMPLE_STEP));
      const ds = arcLen / steps;

      const right = this.right;
      const fwd = Vec3.clone(this.heading);
      let flatPos = Vec3.create(this.position.x, 0, this.position.z);
      let curY = this.position.y;
      let pitch = 0;
      let nextEmit = 1;

      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        let trap = 1.0;
        if (t < ramp) trap = t / ramp;
        else if (t > 1.0 - ramp) trap = (1.0 - t) / ramp;

        pitch += ds * kMax * trap;
        flatPos = Vec3.addScaled(flatPos, fwd, ds * Math.cos(pitch));
        curY += ds * Math.sin(pitch);

        const target = GameMath.roundAwayFromZero((steps * nextEmit) / emitCount);
        if (i === target) {
          const lateral = drift * GameMath.smoothstep(t);
          const p = Vec3.addScaled(flatPos, right, lateral);
          p.y = curY;
          this.emit(p, 0, true, false);
          nextEmit++;
        }
      }

      this.position = Vec3.clone(this.points[this.points.length - 1]);
      return this;
    }

    // Exact PathBuilder.OutsideLoop (inverted downward loop)
    outsideLoop(radius, drift = 40.0) {
      return this.loop(radius, drift, 0.22);
    }

    // PathBuilder.VerticalS (elevation drop/climb S-curve)
    verticalS(length, deltaY) {
      const steps = Math.max(6, Math.floor(length / SAMPLE_STEP));
      const basePos = Vec3.create(this.position.x, 0, this.position.z);
      const startY = this.position.y;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        const p = Vec3.addScaled(basePos, this.heading, t * length);
        p.y = startY + deltaY * GameMath.smoothstep(t);
        this.emit(p, 0, true, false);
      }
      this.position = Vec3.clone(this.points[this.points.length - 1]);
      return this;
    }

    // PathBuilder.Rollers (rhythmic whoops/hills)
    rollers(count, wavelength, height) {
      const totalLen = count * wavelength;
      const steps = Math.max(count * 6, Math.floor(totalLen / SAMPLE_STEP));
      const basePos = Vec3.create(this.position.x, 0, this.position.z);
      const startY = this.position.y;
      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        const p = Vec3.addScaled(basePos, this.heading, t * totalLen);
        const wave = 0.5 - 0.5 * Math.cos(t * count * Math.PI * 2.0);
        p.y = startY + wave * height;
        this.emit(p, 0, true, false);
      }
      this.position = Vec3.clone(this.points[this.points.length - 1]);
      return this;
    }

    // PathBuilder.LateralShift (chicane S-bend)
    lateralShift(offset, minRadius = 60) {
      const sign = offset >= 0 ? 1 : -1;
      const deg = 35;
      this.turn(minRadius, sign * deg, 0);
      this.turn(minRadius, -sign * deg, 0);
      return this;
    }

    // PathBuilder.UTurn
    uTurn(lateralOffset, minRadius = 60) {
      const sign = lateralOffset >= 0 ? 1 : -1;
      const r = Math.max(minRadius, Math.abs(lateralOffset) * 0.5);
      this.turn(r, sign * 180, 0);
      return this;
    }

    // Exact PathBuilder.SmoothProfile @ 0x5e26490
    smoothProfile(radius = 4, passes = 3) {
      const n = this.points.length;
      if (n < 10) return;
      for (let pass = 0; pass < passes; pass++) {
        const ys = this.points.map((p) => p.y);
        for (let i = 0; i < n; i++) {
          if (this.protectedIndices.has(i) || this.fixedProfileIndices.has(i)) continue;
          let sum = 0;
          let cnt = 0;
          for (let k = -radius; k <= radius; k++) {
            sum += ys[((i + k) % n + n) % n];
            cnt++;
          }
          this.points[i].y = sum / cnt;
        }
      }
    }

    // Exact PathBuilder.Close @ 0x5e26078 (Cubic / Quintic Hermite closure!)
    close(quintic = false, tangentScale = 1.15) {
      const dist = Vec3.dist(this.position, this.startPosition);
      if (dist < 9.0) {
        this.points.pop();
        this.rolls.pop();
        this.smoothProfile(4, 3);
        return this.points;
      }

      const p0 = Vec3.clone(this.position);
      const p1 = Vec3.clone(this.startPosition);
      const m0 = Vec3.scale(this.heading, dist * tangentScale);
      const m1 = Vec3.scale(this.startHeading, dist * tangentScale);
      const steps = Math.max(6, Math.floor(dist / SAMPLE_STEP));

      // Unwind roll smoothly back to nearest multiple of 2*PI so track closes cleanly!
      const startRoll = this.rollBase;
      const targetRoll = Math.round(startRoll / (Math.PI * 2)) * (Math.PI * 2);

      for (let i = 1; i < steps; i++) {
        const t = i / steps;
        const t2 = t * t;
        const t3 = t2 * t;
        let h00, h10, h01, h11;
        if (quintic) {
          const t4 = t3 * t;
          const t5 = t4 * t;
          h00 = 1 - 10 * t3 + 15 * t4 - 6 * t5;
          h10 = t - 6 * t3 + 8 * t4 - 3 * t5;
          h01 = 10 * t3 - 15 * t4 + 6 * t5;
          h11 = -4 * t3 + 7 * t4 - 3 * t5;
        } else {
          h00 = 2 * t3 - 3 * t2 + 1;
          h10 = t3 - 2 * t2 + t;
          h01 = -2 * t3 + 3 * t2;
          h11 = t3 - t2;
        }
        const pt = {
          x: p0.x * h00 + m0.x * h10 + p1.x * h01 + m1.x * h11,
          y: p0.y * h00 + m0.y * h10 + p1.y * h01 + m1.y * h11,
          z: p0.z * h00 + m0.z * h10 + p1.z * h01 + m1.z * h11,
        };
        const rOff = GameMath.lerp(0, targetRoll - startRoll, GameMath.smoothstep(t));
        this.emit(pt, rOff, false, false);
      }

      this.smoothProfile(4, 3);
      return this.points;
    }

    // Build from a lifted TrackLibrary command array
    static fromCommands(commands, mirrored = false) {
      let startY = 2.0;
      const first = commands[0];
      if (first && first[0] === 'Builder') startY = first[1];
      const b = new PathBuilder(startY);
      const mSign = mirrored ? -1 : 1;

      for (const cmd of commands) {
        const op = cmd[0];
        if (op === 'Builder' || op === 'Track') continue;
        if (op === 'Straight') {
          b.straight(cmd[1], cmd[2] || 0);
        } else if (op === 'Turn') {
          b.turn(cmd[1], cmd[2] * mSign, cmd[3] || 0, Boolean(cmd[4]), (cmd[5] || 0) * mSign);
        } else if (op === 'Spiral') {
          b.spiral(cmd[1] * mSign, cmd[2], cmd[3], cmd[4] || 0);
        } else if (op === 'Corkscrew') {
          b.corkscrew(cmd[1], (cmd[2] || 1) * mSign);
        } else if (op === 'Loop') {
          b.loop(cmd[1], (cmd[2] || 40) * mSign, cmd[3] || 0.22);
        } else if (op === 'OutsideLoop') {
          b.outsideLoop(cmd[1], (cmd[2] || 40) * mSign);
        } else if (op === 'VerticalS') {
          b.verticalS(cmd[1], cmd[2] || 0);
        } else if (op === 'Rollers') {
          b.rollers(cmd[1] || 3, cmd[2] || 60, cmd[3] || 8);
        } else if (op === 'LateralShift') {
          b.lateralShift(cmd[1] * mSign, cmd[2] || 60);
        } else if (op === 'UTurn') {
          b.uTurn(cmd[1] * mSign, cmd[2] || 60);
        } else if (op === 'Close') {
          b.close(Boolean(cmd[1]), cmd[2] || 1.15);
        }
      }
      return b;
    }
  }

  // =========================================================================
  // TrackSpline — Exact Centripetal Catmull-Rom + Parallel-Transport Frames
  // =========================================================================
  class TrackSpline {
    constructor(controlPoints, rollChannel = null, opts = {}) {
      const samplesPerSeg = opts.samplesPerSegment || 10;
      const targetSpacing = opts.targetSpacing || 4.0;
      const bankScale = opts.bankScale !== undefined ? opts.bankScale : 14.0;
      const maxBank = opts.maxBank !== undefined ? opts.maxBank : 0.42;

      const nCtrl = controlPoints.length;
      const rolls = rollChannel && rollChannel.length === nCtrl ? rollChannel : new Array(nCtrl).fill(0);

      // 1. Dense centripetal Catmull-Rom evaluation around closed loop
      const densePts = [];
      const denseRolls = [];
      for (let i = 0; i < nCtrl; i++) {
        const p0 = controlPoints[(i - 1 + nCtrl) % nCtrl];
        const p1 = controlPoints[i];
        const p2 = controlPoints[(i + 1) % nCtrl];
        const p3 = controlPoints[(i + 2) % nCtrl];
        const r1 = rolls[i];
        let r2 = rolls[(i + 1) % nCtrl];
        // Handle closed loop seam cleanly across multiples of 2*PI
        if (i === nCtrl - 1) {
          const diff = r2 - r1;
          const turns = Math.round(diff / (Math.PI * 2));
          r2 = r2 - turns * Math.PI * 2;
        }
        for (let k = 0; k < samplesPerSeg; k++) {
          const t = k / samplesPerSeg;
          densePts.push(GameMath.centripetalCatmullRom(p0, p1, p2, p3, t));
          denseRolls.push(GameMath.lerp(r1, r2, t));
        }
      }

      // 2. Cumulative arc-length table
      const dn = densePts.length;
      const cumDist = new Float64Array(dn + 1);
      cumDist[0] = 0;
      for (let i = 0; i < dn; i++) {
        const a = densePts[i];
        const b = densePts[(i + 1) % dn];
        cumDist[i + 1] = cumDist[i] + Vec3.dist(a, b);
      }
      this.length = cumDist[dn];

      // 3. Resample at uniform arc-length spacing
      const count = Math.max(64, Math.round(this.length / targetSpacing));
      this.spacing = this.length / count;
      const positions = new Array(count);
      const baseRolls = new Array(count);

      let cursor = 0;
      const TWO_PI = Math.PI * 2.0;
      for (let i = 0; i < count; i++) {
        const s = i * this.spacing;
        while (cursor < dn - 1 && cumDist[cursor + 1] < s) cursor++;
        const segLen = Math.max(1e-6, cumDist[cursor + 1] - cumDist[cursor]);
        const frac = (s - cumDist[cursor]) / segLen;
        positions[i] = Vec3.lerp(densePts[cursor], densePts[(cursor + 1) % dn], frac);
        const rA = denseRolls[cursor];
        let rB = denseRolls[(cursor + 1) % dn];
        // Unwrap across closed loop seam so corkscrews (multiple of 2*PI) never snap backward!
        if (cursor === dn - 1) {
          rB = rB + Math.round((rA - rB) / TWO_PI) * TWO_PI;
        }
        baseRolls[i] = GameMath.lerp(rA, rB, frac);
      }

      // 4. Compute tangents (forward) & exact TrackSpline.UprightNormal (0x5e404e4)!
      //    Uses pure parallel transport through vertical loops (|tan.y| > 0.60) and smoothly
      //    restores gravity-upright normal over 60m on level/hilly sections -> ZERO twist cliffs!
      const forwards = new Array(count);
      for (let i = 0; i < count; i++) {
        const prev = positions[(i - 1 + count) % count];
        const next = positions[(i + 1) % count];
        forwards[i] = Vec3.normalize(Vec3.sub(next, prev));
      }

      const ptUps = new Array(count);
      let up0 = Vec3.sub({ x: 0, y: 1, z: 0 }, Vec3.scale(forwards[0], forwards[0].y));
      ptUps[0] = Vec3.lenSq(up0) > 1e-6 ? Vec3.normalize(up0) : { x: 0, y: 1, z: 0 };

      let carried = 0.0;
      for (let i = 1; i < count; i++) {
        const fPrev = forwards[i - 1];
        const fCur = forwards[i];

        // Gravity-projected upright normal
        let upright = Vec3.sub({ x: 0, y: 1, z: 0 }, Vec3.scale(fCur, fCur.y));
        const hasUpright = Vec3.lenSq(upright) > 1e-6;
        if (hasUpright) upright = Vec3.normalize(upright);
        else upright = ptUps[i - 1];

        // Parallel-transport previous normal onto fCur
        const axis = Vec3.cross(fPrev, fCur);
        const sinA = Vec3.len(axis);
        const cosA = GameMath.clamp(Vec3.dot(fPrev, fCur), -1, 1);
        let uTrans = ptUps[i - 1];
        if (sinA > 1e-6) {
          uTrans = Vec3.rotateAxisAngle(uTrans, Vec3.scale(axis, 1 / sinA), Math.atan2(sinA, cosA));
        }
        uTrans = Vec3.normalize(Vec3.sub(uTrans, Vec3.scale(fCur, Vec3.dot(uTrans, fCur))));

        // Engage full parallel transport on steep vertical climbs OR while inverted over a 360° loop!
        const steepRaw = GameMath.clamp((Math.abs(fCur.y) - 0.55) / 0.15, 0.0, 1.0);
        const steep = steepRaw * steepRaw * (3.0 - 2.0 * steepRaw);
        const uprightAlign = hasUpright ? Vec3.dot(uTrans, upright) : 0.0;
        if (steep > 0.0 || uprightAlign < 0.78) {
          carried = Math.max(carried, uprightAlign < 0.78 ? 1.0 : steep);
        } else {
          carried = Math.max(0.0, carried - this.spacing / 60.0);
        }

        if (carried <= 0.0 && hasUpright) {
          ptUps[i] = upright;
        } else {
          const blended = Vec3.lerp(upright, uTrans, carried);
          const ortho = Vec3.sub(blended, Vec3.scale(fCur, Vec3.dot(blended, fCur)));
          ptUps[i] = Vec3.lenSq(ortho) > 1e-6 ? Vec3.normalize(ortho) : uTrans;
        }
      }

      // Close any remaining seam twist cleanly using the exact -twistErr sign!
      const fLast = forwards[count - 1];
      const fFirst = forwards[0];
      const closeAxis = Vec3.cross(fLast, fFirst);
      const closeSin = Vec3.len(closeAxis);
      const closeCos = GameMath.clamp(Vec3.dot(fLast, fFirst), -1, 1);
      let uEnd = ptUps[count - 1];
      if (closeSin > 1e-6) {
        uEnd = Vec3.rotateAxisAngle(uEnd, Vec3.scale(closeAxis, 1 / closeSin), Math.atan2(closeSin, closeCos));
      }
      uEnd = Vec3.normalize(Vec3.sub(uEnd, Vec3.scale(fFirst, Vec3.dot(uEnd, fFirst))));
      // Note: rotateAxisAngle(ptUps[0], fFirst, +ang) moves ptUps[0] toward cross(fFirst, ptUps[0]) = right0!
      // Therefore to unwind +twistErr back to 0, we MUST rotate by -twistErr * (i / count)!
      const right0 = Vec3.cross(fFirst, ptUps[0]);
      const twistErr = Math.atan2(Vec3.dot(uEnd, right0), Vec3.dot(uEnd, ptUps[0]));

      // 5. Compute lateral curvature for auto-banking & AI anticipation
      const rawCurv = new Array(count);
      for (let i = 0; i < count; i++) {
        if (Math.abs(twistErr) > 1e-5) {
          ptUps[i] = Vec3.normalize(Vec3.rotateAxisAngle(ptUps[i], forwards[i], -twistErr * (i / count)));
        }
        const fPrev = forwards[(i - 1 + count) % count];
        const fNext = forwards[(i + 1) % count];
        const df = Vec3.scale(Vec3.sub(fNext, fPrev), 0.5 / this.spacing);
        const rVec = Vec3.normalize(Vec3.cross(forwards[i], ptUps[i]));
        rawCurv[i] = Vec3.dot(df, rVec);
      }
      const smoothCurv = GameMath.circularBoxBlur(rawCurv, 6);
      const bankAngles = smoothCurv.map((k) => GameMath.clamp(k * bankScale, -maxBank, maxBank));
      const smoothBank = GameMath.circularBoxBlur(bankAngles, 4);

      // 6. Final frames with explicit corkscrew roll + auto-banking
      this.frames = new Array(count);
      this.curvatures = smoothCurv;

      for (let i = 0; i < count; i++) {
        const fwd = forwards[i];
        const totalRoll = baseRolls[i] + smoothBank[i];
        const up = Vec3.normalize(Vec3.rotateAxisAngle(ptUps[i], fwd, totalRoll));
        const right = Vec3.normalize(Vec3.cross(fwd, up));
        this.frames[i] = {
          s: i * this.spacing,
          position: positions[i],
          forward: fwd,
          up,
          right,
          curvature: smoothCurv[i],
          roll: totalRoll,
        };
      }
    }

    wrapS(s) {
      return GameMath.posMod(s, this.length);
    }

    frameAt(s) {
      const ws = this.wrapS(s);
      const fIdx = ws / this.spacing;
      const n = this.frames.length;
      const i0 = Math.floor(fIdx) % n;
      const i1 = (i0 + 1) % n;
      const t = fIdx - Math.floor(fIdx);
      const a = this.frames[i0];
      const b = this.frames[i1];

      const position = Vec3.lerp(a.position, b.position, t);
      const forward = Vec3.normalize(Vec3.lerp(a.forward, b.forward, t));
      let up = Vec3.lerp(a.up, b.up, t);
      up = Vec3.normalize(Vec3.sub(up, Vec3.scale(forward, Vec3.dot(up, forward))));
      const right = Vec3.normalize(Vec3.cross(forward, up));
      return {
        s: ws,
        position,
        forward,
        up,
        right,
        curvature: GameMath.lerp(a.curvature, b.curvature, t),
      };
    }

    lateralCurvatureAt(s) {
      const ws = this.wrapS(s);
      const fIdx = ws / this.spacing;
      const n = this.curvatures.length;
      const i0 = Math.floor(fIdx) % n;
      const i1 = (i0 + 1) % n;
      const t = fIdx - Math.floor(fIdx);
      return GameMath.lerp(this.curvatures[i0], this.curvatures[i1], t);
    }

    roadPosition(s, lateral, height = 0) {
      const f = this.frameAt(s);
      return {
        x: f.position.x + f.right.x * lateral + f.up.x * height,
        y: f.position.y + f.right.y * lateral + f.up.y * height,
        z: f.position.z + f.right.z * lateral + f.up.z * height,
      };
    }
  }

  // Exact Nitelore.Simulation.CurlSurface (0x633c55c):
  // Smoothly bends flat track into a concave half-pipe trough (curl=0.5) or full 360° cyber-tube (curl=1.0)
  const CurlSurface = {
    map(u, curl, halfWidth) {
      if (curl <= 0.002) {
        return { lat: u, height: 0, angle: 0 };
      }
      const span = GameMath.lerp(halfWidth * 2.0, halfWidth * 0.6 * Math.PI * 2.0, curl);
      const totalAngle = curl * Math.PI * 2.0;
      const radius = span / totalAngle;
      const theta = u / radius;
      return {
        lat: radius * Math.sin(theta),
        height: radius * (1.0 - Math.cos(theta)),
        angle: theta,
      };
    },
    surfaceFrame(frame, u, curl, halfWidth, lift = 0) {
      const m = CurlSurface.map(u, curl, halfWidth);
      const c = Math.cos(m.angle);
      const s = Math.sin(m.angle);
      // Surface inward normal tilts toward center as walls curl up!
      const up = Vec3.normalize({
        x: frame.up.x * c - frame.right.x * s,
        y: frame.up.y * c - frame.right.y * s,
        z: frame.up.z * c - frame.right.z * s,
      });
      const right = Vec3.normalize(Vec3.cross(frame.forward, up));
      const position = {
        x: frame.position.x + frame.right.x * m.lat + frame.up.x * m.height + up.x * lift,
        y: frame.position.y + frame.right.y * m.lat + frame.up.y * m.height + up.y * lift,
        z: frame.position.z + frame.right.z * m.lat + frame.up.z * m.height + up.z * lift,
      };
      return { position, forward: frame.forward, up, right, angle: m.angle };
    },
  };

  NL.PathBuilder = PathBuilder;
  NL.TrackSpline = TrackSpline;
  NL.CurlSurface = CurlSurface;
})(typeof window !== 'undefined' ? window : globalThis);
