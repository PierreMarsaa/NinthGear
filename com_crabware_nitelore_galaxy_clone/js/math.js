// Core 3D math, quaternions, matrices, and LeagueRules reverse-engineered from Nitelore.Core & Nitelore.Content
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});

  const League = {
    F3000: 0,
    F6000: 1,
    F9000: 2,
  };

  const LEAGUE_NAMES = ['F3000', 'F6000', 'F9000'];

  // Exact LeagueRules.asm constants
  const LeagueRules = {
    speedScale(league) {
      if (league === League.F3000) return 0.88;
      if (league === League.F9000) return 1.12;
      return 1.0;
    },
    payoutScale(league) {
      if (league === League.F3000) return 0.8;
      if (league === League.F9000) return 1.3;
      return 1.0;
    },
    medalScale(league) {
      if (league === League.F3000) return 1.0 / 0.88;
      if (league === League.F9000) return 1.0 / 1.12;
      return 1.0;
    },
    rivalAceBonus(league) {
      return league === League.F9000 ? 0.015 : 0.0;
    },
    rubberBandLo(league) {
      return league === League.F3000 ? 0.90 : league === League.F9000 ? 0.96 : 0.93;
    },
    rubberBandHi(league) {
      return league === League.F3000 ? 1.04 : league === League.F9000 ? 1.08 : 1.06;
    },
  };

  const CameraViewMode = {
    Chase: 0,
    Tight: 1,
    Cockpit: 2,
  };

  const RaceMode = {
    GrandPrix: 'grand_prix',
    QuickRace: 'quick_race',
    TimeAttack: 'time_attack',
    Elimination: 'elimination',
  };

  const ItemKind = {
    None: 0,
    Missile: 1,
    PulseCannon: 2,
    Mine: 3,
    Shield: 4,
    OilSlick: 5,
  };

  const ITEM_META = {
    [ItemKind.None]: { name: 'NONE', short: '---', color: '#475569' },
    [ItemKind.Missile]: { name: 'HOMING MISSILE', short: 'MSL', color: '#ff3b5c' },
    [ItemKind.PulseCannon]: { name: 'PULSE CANNON', short: 'PLS', color: '#38bdf8' },
    [ItemKind.Mine]: { name: 'PLASMA MINE', short: 'MNE', color: '#f59e0b' },
    [ItemKind.Shield]: { name: 'ENERGY SHIELD', short: 'SHD', color: '#34d399' },
    [ItemKind.OilSlick]: { name: 'OIL SLICK', short: 'OIL', color: '#c084fc' },
  };

  // Exact Nitelore.Core.Float3 utilities
  const Vec3 = {
    create(x = 0, y = 0, z = 0) {
      return { x, y, z };
    },
    clone(a) {
      return { x: a.x, y: a.y, z: a.z };
    },
    add(a, b) {
      return { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z };
    },
    sub(a, b) {
      return { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z };
    },
    scale(a, s) {
      return { x: a.x * s, y: a.y * s, z: a.z * s };
    },
    addScaled(a, b, s) {
      return { x: a.x + b.x * s, y: a.y + b.y * s, z: a.z + b.z * s };
    },
    dot(a, b) {
      return a.x * b.x + a.y * b.y + a.z * b.z;
    },
    cross(a, b) {
      return {
        x: a.y * b.z - a.z * b.y,
        y: a.z * b.x - a.x * b.z,
        z: a.x * b.y - a.y * b.x,
      };
    },
    lenSq(a) {
      return a.x * a.x + a.y * a.y + a.z * a.z;
    },
    len(a) {
      return Math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z);
    },
    dist(a, b) {
      const dx = a.x - b.x;
      const dy = a.y - b.y;
      const dz = a.z - b.z;
      return Math.sqrt(dx * dx + dy * dy + dz * dz);
    },
    normalize(a) {
      const l = Math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z);
      if (l < 1e-8) return { x: 0, y: 0, z: 1 };
      return { x: a.x / l, y: a.y / l, z: a.z / l };
    },
    lerp(a, b, t) {
      return {
        x: a.x + (b.x - a.x) * t,
        y: a.y + (b.y - a.y) * t,
        z: a.z + (b.z - a.z) * t,
      };
    },
    rotateAxisAngle(v, axis, angleRad) {
      const c = Math.cos(angleRad);
      const s = Math.sin(angleRad);
      const d = Vec3.dot(axis, v);
      const cr = Vec3.cross(axis, v);
      return {
        x: v.x * c + cr.x * s + axis.x * d * (1 - c),
        y: v.y * c + cr.y * s + axis.y * d * (1 - c),
        z: v.z * c + cr.z * s + axis.z * d * (1 - c),
      };
    },
  };

  // Column-major 4x4 matrices for WebGL
  const Mat4 = {
    identity() {
      const m = new Float32Array(16);
      m[0] = m[5] = m[10] = m[15] = 1;
      return m;
    },
    perspective(fovDeg, aspect, near, far) {
      const f = 1.0 / Math.tan((fovDeg * Math.PI) / 360.0);
      const nf = 1.0 / (near - far);
      const m = new Float32Array(16);
      m[0] = f / Math.max(0.01, aspect);
      m[5] = f;
      m[10] = (far + near) * nf;
      m[11] = -1;
      m[14] = 2 * far * near * nf;
      return m;
    },
    lookAt(eye, target, up) {
      // Right-handed camera matrix (WebGL standard: -Z forward)
      const z = Vec3.normalize(Vec3.sub(eye, target));
      let x = Vec3.cross(up, z);
      if (Vec3.lenSq(x) < 1e-8) {
        x = Vec3.cross({ x: 0, y: 1, z: 0 }, z);
        if (Vec3.lenSq(x) < 1e-8) x = { x: 1, y: 0, z: 0 };
      }
      x = Vec3.normalize(x);
      const y = Vec3.cross(z, x);

      const m = new Float32Array(16);
      m[0] = x.x; m[4] = x.y; m[8] = x.z;  m[12] = -Vec3.dot(x, eye);
      m[1] = y.x; m[5] = y.y; m[9] = y.z;  m[13] = -Vec3.dot(y, eye);
      m[2] = z.x; m[6] = z.y; m[10] = z.z; m[14] = -Vec3.dot(z, eye);
      m[3] = 0;   m[7] = 0;   m[11] = 0;   m[15] = 1;
      return m;
    },
    basis(right, up, forward, pos, scale = 1.0) {
      const m = new Float32Array(16);
      m[0] = right.x * scale;   m[1] = right.y * scale;   m[2] = right.z * scale;   m[3] = 0;
      m[4] = up.x * scale;      m[5] = up.y * scale;      m[6] = up.z * scale;      m[7] = 0;
      m[8] = forward.x * scale; m[9] = forward.y * scale; m[10] = forward.z * scale; m[11] = 0;
      m[12] = pos.x;            m[13] = pos.y;            m[14] = pos.z;            m[15] = 1;
      return m;
    },
    multiply(a, b) {
      const o = new Float32Array(16);
      for (let c = 0; c < 4; c++) {
        const b0 = b[c * 4 + 0];
        const b1 = b[c * 4 + 1];
        const b2 = b[c * 4 + 2];
        const b3 = b[c * 4 + 3];
        o[c * 4 + 0] = a[0] * b0 + a[4] * b1 + a[8] * b2 + a[12] * b3;
        o[c * 4 + 1] = a[1] * b0 + a[5] * b1 + a[9] * b2 + a[13] * b3;
        o[c * 4 + 2] = a[2] * b0 + a[6] * b1 + a[10] * b2 + a[14] * b3;
        o[c * 4 + 3] = a[3] * b0 + a[7] * b1 + a[11] * b2 + a[15] * b3;
      }
      return o;
    },
  };

  // Exact Nitelore.Core.GameMath utilities
  const GameMath = {
    clamp(v, lo, hi) {
      return v < lo ? lo : v > hi ? hi : v;
    },
    lerp(a, b, t) {
      return a + (b - a) * t;
    },
    damp(rate, dt) {
      return 1.0 - Math.exp(-rate * dt);
    },
    smoothstep(t) {
      const c = t < 0 ? 0 : t > 1 ? 1 : t;
      return c * c * (3 - 2 * c);
    },
    posMod(a, m) {
      if (m <= 0) return 0;
      const r = a % m;
      return r < 0 ? r + m : r;
    },
    wrappedDelta(a, b, length) {
      // Shortest signed distance from a to b on a ring of circumference length
      let d = (b - a) % length;
      if (d > length * 0.5) d -= length;
      if (d < -length * 0.5) d += length;
      return d;
    },
    roundAwayFromZero(v) {
      return v >= 0 ? Math.floor(v + 0.5) : Math.ceil(v - 0.5);
    },
    centripetalCatmullRom(p0, p1, p2, p3, t) {
      const alpha = 0.5;
      const d01 = Math.pow(Math.max(1e-5, Vec3.dist(p0, p1)), alpha);
      const d12 = Math.pow(Math.max(1e-5, Vec3.dist(p1, p2)), alpha);
      const d23 = Math.pow(Math.max(1e-5, Vec3.dist(p2, p3)), alpha);

      const t0 = 0;
      const t1 = d01;
      const t2 = t1 + d12;
      const t3 = t2 + d23;
      const u = t1 + (t2 - t1) * t;

      const lerpPt = (a, b, ta, tb) => {
        const w = (u - ta) / Math.max(1e-6, tb - ta);
        return Vec3.lerp(a, b, w);
      };
      const A1 = lerpPt(p0, p1, t0, t1);
      const A2 = lerpPt(p1, p2, t1, t2);
      const A3 = lerpPt(p2, p3, t2, t3);
      const B1 = lerpPt(A1, A2, t0, t2);
      const B2 = lerpPt(A2, A3, t1, t3);
      return lerpPt(B1, B2, t1, t2);
    },
    circularBoxBlur(values, radius) {
      const n = values.length;
      if (n === 0 || radius <= 0) return values.slice();
      const out = new Array(n);
      const inv = 1.0 / (radius * 2 + 1);
      for (let i = 0; i < n; i++) {
        let sum = 0;
        for (let k = -radius; k <= radius; k++) {
          sum += values[((i + k) % n + n) % n];
        }
        out[i] = sum * inv;
      }
      return out;
    },
    formatTime(sec) {
      if (!Number.isFinite(sec) || sec < 0) return '--:--.--';
      const mins = Math.floor(sec / 60);
      const rem = sec - mins * 60;
      const secs = Math.floor(rem);
      const cs = Math.floor((rem - secs) * 100);
      return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}.${String(cs).padStart(2, '0')}`;
    },
    ordinal(n) {
      if (n === 1) return '1ST';
      if (n === 2) return '2ND';
      if (n === 3) return '3RD';
      return `${n}TH`;
    },
    // Deterministic seeded PRNG for procedural scenery & AI
    mulberry32(seed) {
      let a = seed | 0;
      return function () {
        a |= 0;
        a = (a + 0x6d2b79f5) | 0;
        let t = Math.imul(a ^ (a >>> 15), 1 | a);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
      };
    },
  };

  // Exact IosBaselineVisuals camera & visual constants
  const VisualConstants = {
    FOG_START: 80.0,
    FOG_END_BASE: 760.0,
    SCENERY_FLOOR_Y: -14.0,
    CAMERA_NEAR: 0.3,
    CAMERA_FAR: 1600.0,
    CAMERA_HEIGHT: 2.7,
    CAMERA_BASE_DIST: 9.0,
    CAMERA_SPEED_DIST: 1.5,
    CAMERA_DAMP_RATE: 6.0,
    CAMERA_LOOK_AHEAD: 14.0,
    CAMERA_LOOK_HEIGHT: 0.9,
    CAMERA_BASE_FOV: 62.0,
    CAMERA_SPEED_FOV: 28.0,
    CAMERA_FLARE_FOV: 5.0,
    CAMERA_AIRBORNE_FOV: 6.0,
    HOVER_HEIGHT: 0.74,
    HOVER_BOB_AMP: 0.032,
    HOVER_BOB_RATE: 4.5,
    VECTOR_SCALE: 1.6,
    STEP_SIZE: 1.0 / 120.0,
  };

  NL.League = League;
  NL.LEAGUE_NAMES = LEAGUE_NAMES;
  NL.LeagueRules = LeagueRules;
  NL.CameraViewMode = CameraViewMode;
  NL.RaceMode = RaceMode;
  NL.ItemKind = ItemKind;
  NL.ITEM_META = ITEM_META;
  NL.Vec3 = Vec3;
  NL.Mat4 = Mat4;
  NL.GameMath = GameMath;
  NL.VisualConstants = VisualConstants;
})(typeof window !== 'undefined' ? window : globalThis);
