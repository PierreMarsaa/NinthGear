// Exact ShipCatalog, ShipRoster, ShipTuning, EngineVoice, and procedural 3D ship mesh builder
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const { Vec3 } = NL;

  // 6 selectable neon paint liveries
  const SHIP_LIVERIES = [
    {
      id: 'cyber_cyan',
      name: 'CYBER CYAN',
      hull: [0.30, 0.38, 0.56],
      secondary: [0.16, 0.22, 0.36],
      trim: [0.10, 0.95, 1.00],
      exhaust: [1.00, 0.48, 0.12],
      canopy: [0.08, 0.28, 0.45],
      hex: '#19f2ff',
    },
    {
      id: 'magenta_pulse',
      name: 'MAGENTA PULSE',
      hull: [0.44, 0.22, 0.54],
      secondary: [0.24, 0.12, 0.34],
      trim: [1.00, 0.18, 0.78],
      exhaust: [0.20, 0.95, 1.00],
      canopy: [0.35, 0.10, 0.38],
      hex: '#ff2ec7',
    },
    {
      id: 'solar_gold',
      name: 'SOLAR GOLD',
      hull: [0.56, 0.42, 0.20],
      secondary: [0.32, 0.22, 0.11],
      trim: [1.00, 0.84, 0.24],
      exhaust: [1.00, 0.38, 0.10],
      canopy: [0.25, 0.18, 0.08],
      hex: '#ffcc33',
    },
    {
      id: 'crimson_fury',
      name: 'CRIMSON FURY',
      hull: [0.58, 0.18, 0.24],
      secondary: [0.30, 0.10, 0.15],
      trim: [1.00, 0.25, 0.35],
      exhaust: [1.00, 0.68, 0.15],
      canopy: [0.28, 0.08, 0.12],
      hex: '#ff3852',
    },
    {
      id: 'emerald_volt',
      name: 'EMERALD VOLT',
      hull: [0.20, 0.46, 0.38],
      secondary: [0.11, 0.26, 0.23],
      trim: [0.22, 1.00, 0.56],
      exhaust: [0.15, 0.92, 1.00],
      canopy: [0.08, 0.32, 0.26],
      hex: '#38ff8f',
    },
    {
      id: 'glacier_white',
      name: 'GLACIER SPEC',
      hull: [0.84, 0.89, 0.96],
      secondary: [0.46, 0.54, 0.66],
      trim: [0.22, 0.85, 1.00],
      exhaust: [1.00, 0.38, 0.72],
      canopy: [0.10, 0.22, 0.38],
      hex: '#e2f1ff',
    },
  ];

  // Exact binary specs from ShipCatalog_cctor.asm, ShipRoster_cctor.asm, EngineVoice_cctor.asm
  // ShipTuning tuple: (thrust, drag, lateralAccel, boostAccel, boostCeiling, boostDuration, boostCost, wallDamageScale)
  // ShipStyle tuple: (driftSlip, turnGrip, airbrakeStrength, hullArmor)
  const SHIP_SPECS = [
    {
      id: 'vector',
      name: 'VECTOR',
      variant: 'Dart',
      tagline: 'BALANCED INTERCEPTOR',
      description: 'Crisp all-around prototype dart tuned for agile apex control and stable boost runs.',
      cost: 0,
      defaultLivery: 'cyber_cyan',
      tuning: {
        thrust: 44.0,
        drag: 0.340,
        lateralAccel: 40.0,
        boostAccel: 150.0,
        boostCeiling: 195.0,
        boostDuration: 1.7,
        boostCost: 8.0,
        wallDamageScale: 1.00,
      },
      style: { driftSlip: 1.00, turnGrip: 1.00, airbrakeStrength: 1.00, hullArmor: 1.00 },
      voice: { baseHz: 65, spanHz: 300, boostHz: 45, clusterRatio: 1.017, auxRatio: 1.50 },
    },
    {
      id: 'raptor',
      name: 'RAPTOR',
      variant: 'SplitWing',
      tagline: 'HIGH-SPEED STRIKER',
      description: 'Twin-prong split-wing racer built for sustained terminal velocity and sweeping curves.',
      cost: 250,
      defaultLivery: 'crimson_fury',
      tuning: {
        thrust: 46.5,
        drag: 0.346,
        lateralAccel: 35.0,
        boostAccel: 150.0,
        boostCeiling: 205.0,
        boostDuration: 1.7,
        boostCost: 8.0,
        wallDamageScale: 1.00,
      },
      style: { driftSlip: 1.12, turnGrip: 1.02, airbrakeStrength: 1.05, hullArmor: 0.92 },
      voice: { baseHz: 68, spanHz: 310, boostHz: 48, clusterRatio: 1.026, auxRatio: 0.75 },
    },
    {
      id: 'titan',
      name: 'TITAN',
      variant: 'Fortress',
      tagline: 'ARMORED BRAWLER',
      description: 'Heavy reinforced twin-hull fortress with maximum lateral grip and battle-hardened armor.',
      cost: 350,
      defaultLivery: 'solar_gold',
      tuning: {
        thrust: 44.5,
        drag: 0.340,
        lateralAccel: 46.0,
        boostAccel: 150.0,
        boostCeiling: 196.0,
        boostDuration: 1.7,
        boostCost: 8.0,
        wallDamageScale: 0.85,
      },
      style: { driftSlip: 0.88, turnGrip: 1.12, airbrakeStrength: 0.95, hullArmor: 1.30 },
      voice: { baseHz: 52, spanHz: 245, boostHz: 34, clusterRatio: 0.986, auxRatio: 1.014 },
    },
    {
      id: 'nova',
      name: 'NOVA',
      variant: 'Delta',
      tagline: 'OVERDRIVE HYPER-BOOST',
      description: 'Experimental delta frame equipped with extended 2.0s nitro burst and 215 m/s boost ceiling.',
      cost: 500,
      defaultLivery: 'magenta_pulse',
      tuning: {
        thrust: 45.0,
        drag: 0.340,
        lateralAccel: 40.0,
        boostAccel: 184.0,
        boostCeiling: 215.0,
        boostDuration: 2.0,
        boostCost: 7.0,
        wallDamageScale: 1.00,
      },
      style: { driftSlip: 1.18, turnGrip: 0.95, airbrakeStrength: 1.00, hullArmor: 0.70 },
      voice: { baseHz: 57, spanHz: 282, boostHz: 62, clusterRatio: 1.004, auxRatio: 0.50 },
    },
    {
      id: 'aegis',
      name: 'AEGIS',
      variant: 'Hammerhead',
      tagline: 'PRECISION SHIELD-HULL',
      description: 'Forward-canard hammerhead engineered for razor cornering grip and ultra-low impact damage.',
      cost: 650,
      defaultLivery: 'emerald_volt',
      tuning: {
        thrust: 45.5,
        drag: 0.341,
        lateralAccel: 36.0,
        boostAccel: 150.0,
        boostCeiling: 200.0,
        boostDuration: 1.7,
        boostCost: 8.0,
        wallDamageScale: 0.70,
      },
      style: { driftSlip: 0.82, turnGrip: 1.28, airbrakeStrength: 0.70, hullArmor: 1.25 },
      voice: { baseHz: 55, spanHz: 255, boostHz: 32, clusterRatio: 0.994, auxRatio: 1.006 },
    },
    {
      id: 'wraith',
      name: 'WRAITH',
      variant: 'Needle',
      tagline: 'APEX DRIFT PHANTOM',
      description: 'Maximum cruise thrust and ferocious airbrake snap-drift for fearless F9000 pilots.',
      cost: 850,
      defaultLivery: 'glacier_white',
      tuning: {
        thrust: 49.0,
        drag: 0.352,
        lateralAccel: 50.0,
        boostAccel: 162.0,
        boostCeiling: 210.0,
        boostDuration: 1.7,
        boostCost: 8.0,
        wallDamageScale: 1.15,
      },
      style: { driftSlip: 1.35, turnGrip: 0.78, airbrakeStrength: 1.35, hullArmor: 0.80 },
      voice: { baseHz: 58, spanHz: 332, boostHz: 58, clusterRatio: 1.031, auxRatio: 0.50 },
    },
    {
      id: 'genexis',
      name: 'GENEXIS',
      variant: 'Genexis',
      tagline: 'GALAXY SIGNATURE MK-X',
      description: 'Championship signature hull blending responsive turn-in with balanced drift control.',
      cost: 1100,
      defaultLivery: 'cyber_cyan',
      tuning: {
        thrust: 44.0,
        drag: 0.340,
        lateralAccel: 40.0,
        boostAccel: 150.0,
        boostCeiling: 195.0,
        boostDuration: 1.7,
        boostCost: 8.0,
        wallDamageScale: 1.00,
      },
      style: { driftSlip: 1.08, turnGrip: 1.08, airbrakeStrength: 1.00, hullArmor: 0.82 },
      voice: { baseHz: 66, spanHz: 302, boostHz: 45, clusterRatio: 1.008, auxRatio: 1.25 },
    },
  ];

  // Derived normalized 0..100 stat bars for Garage display
  for (const s of SHIP_SPECS) {
    const cruise = s.tuning.thrust / s.tuning.drag;
    s.cruiseSpeed = cruise;
    s.bars = {
      speed: Math.round(Math.min(100, Math.max(45, ((cruise - 124) / 17) * 55 + 45))),
      handling: Math.round(Math.min(100, Math.max(45, (s.tuning.lateralAccel / 50) * 65 + s.style.turnGrip * 28))),
      boost: Math.round(Math.min(100, Math.max(45, ((s.tuning.boostCeiling - 188) / 30) * 60 + s.tuning.boostDuration * 18))),
      armor: Math.round(Math.min(100, Math.max(40, s.style.hullArmor * 72 + (1.2 - s.tuning.wallDamageScale) * 20))),
    };
  }

  function getShipSpec(id) {
    return SHIP_SPECS.find((s) => s.id === id) || SHIP_SPECS[0];
  }

  function getLivery(id) {
    return SHIP_LIVERIES.find((l) => l.id === id) || SHIP_LIVERIES[0];
  }

  // =========================================================================
  // Procedural 3D Hovercraft Mesh Builder (inspired by VectorShipMeshBuilder)
  // Generates crisp flat-shaded triangles: { positions, normals, colors, emissive, vertexCount }
  // Local space: +Z = forward (nose), +Y = up, +X = right
  // =========================================================================
  class MeshAcc {
    constructor() {
      this.pos = [];
      this.nrm = [];
      this.col = [];
      this.emi = [];
    }
    tri(a, b, c, color, emissive = 0.0) {
      const ab = Vec3.sub(b, a);
      const ac = Vec3.sub(c, a);
      const n = Vec3.normalize(Vec3.cross(ab, ac));
      for (const p of [a, b, c]) {
        this.pos.push(p.x, p.y, p.z);
        this.nrm.push(n.x, n.y, n.z);
        this.col.push(color[0], color[1], color[2]);
        this.emi.push(emissive);
      }
    }
    quad(a, b, c, d, color, emissive = 0.0) {
      this.tri(a, b, c, color, emissive);
      this.tri(a, c, d, color, emissive);
    }
    // Mirror a triangle across X=0 (reverses winding so normals point outward!)
    triMirror(a, b, c, color, emissive = 0.0) {
      this.tri(a, b, c, color, emissive);
      const ma = { x: -a.x, y: a.y, z: a.z };
      const mb = { x: -b.x, y: b.y, z: b.z };
      const mc = { x: -c.x, y: c.y, z: c.z };
      this.tri(ma, mc, mb, color, emissive);
    }
    quadMirror(a, b, c, d, color, emissive = 0.0) {
      this.triMirror(a, b, c, color, emissive);
      this.triMirror(a, c, d, color, emissive);
    }
    // Box helper (x0..x1, y0..y1, z0..z1)
    box(cx, cy, cz, hx, hy, hz, color, emissive = 0.0) {
      const v = [
        { x: cx - hx, y: cy - hy, z: cz - hz },
        { x: cx + hx, y: cy - hy, z: cz - hz },
        { x: cx + hx, y: cy + hy, z: cz - hz },
        { x: cx - hx, y: cy + hy, z: cz - hz },
        { x: cx - hx, y: cy - hy, z: cz + hz },
        { x: cx + hx, y: cy - hy, z: cz + hz },
        { x: cx + hx, y: cy + hy, z: cz + hz },
        { x: cx - hx, y: cy + hy, z: cz + hz },
      ];
      this.quad(v[3], v[2], v[6], v[7], color, emissive); // top
      this.quad(v[0], v[4], v[5], v[1], color, emissive); // bottom
      this.quad(v[4], v[7], v[6], v[5], color, emissive); // front +Z
      this.quad(v[1], v[2], v[3], v[0], color, emissive); // back -Z
      this.quad(v[1], v[5], v[6], v[2], color, emissive); // right +X
      this.quad(v[0], v[3], v[7], v[4], color, emissive); // left -X
    }
    toData(scale = 1.0) {
      const positions = new Float32Array(this.pos.length);
      for (let i = 0; i < this.pos.length; i++) positions[i] = this.pos[i] * scale;
      return {
        positions,
        normals: new Float32Array(this.nrm),
        colors: new Float32Array(this.col),
        emissive: new Float32Array(this.emi),
        vertexCount: this.pos.length / 3,
      };
    }
  }

  function buildShipMesh(variant, livery, scale = 1.6) {
    const m = new MeshAcc();
    // Exact IosBaselineVisuals HullDark stealth metallic carbon with subtle livery tint
    const hull = [0.065 + livery.hull[0] * 0.16, 0.070 + livery.hull[1] * 0.16, 0.115 + livery.hull[2] * 0.16];
    const sec = [0.040 + livery.secondary[0] * 0.12, 0.045 + livery.secondary[1] * 0.12, 0.075 + livery.secondary[2] * 0.12];
    const trim = livery.trim;
    const exhaust = livery.exhaust;
    const canopy = [
      Math.min(1, livery.trim[0] * 0.55 + 0.12),
      Math.min(1, livery.trim[1] * 0.55 + 0.15),
      Math.min(1, livery.trim[2] * 0.55 + 0.20),
    ];
    const dark = [0.025, 0.028, 0.048];
    const rearBar = [1.0, 0.18, 0.30];

    const isNeedle = variant === 'Needle';
    const isDelta = variant === 'Delta';
    const isFortress = variant === 'Fortress';
    const isSplit = variant === 'SplitWing';
    const isHammer = variant === 'Hammerhead';
    const isGenexis = variant === 'Genexis';

    // Exact VectorShipMeshBuilder.BuildHull proportions:
    // nose=(0, 0.14, 2.05), rearWing=(±0.95, 0.02, -1.35), spineTop=(0, 0.62, -1.15), keel=(0, -0.22, -1.05)
    const noseZ = isNeedle ? 2.55 : isDelta ? 2.15 : isFortress ? 1.85 : isHammer ? 1.95 : isGenexis ? 2.25 : 2.05;
    const rearZ = -1.35;
    const wingX = isDelta ? 1.38 : isGenexis ? 1.24 : isSplit ? 1.18 : isFortress ? 1.15 : isNeedle ? 0.88 : 1.02;
    const spineY = isFortress ? 0.56 : isNeedle ? 0.44 : 0.52;

    const pNose = { x: 0, y: 0.12, z: noseZ };
    const pSpineMid = { x: 0, y: spineY, z: -0.15 };
    const pSpineRear = { x: 0, y: spineY * 0.82, z: rearZ + 0.12 };
    const pKeelMid = { x: 0, y: -0.22, z: -0.20 };
    const pKeelRear = { x: 0, y: -0.18, z: rearZ + 0.18 };
    const pWingOut = { x: wingX, y: 0.02, z: rearZ };
    const pWingMid = { x: wingX * 0.52, y: 0.16, z: 0.15 };
    const pWingBot = { x: wingX * 0.88, y: -0.10, z: rearZ + 0.08 };
    const pRearIn = { x: wingX * 0.46, y: 0.24, z: rearZ + 0.06 };
    const pRearBot = { x: wingX * 0.46, y: -0.14, z: rearZ + 0.10 };

    // 1. Razor-sharp Stealth Carbon Dart Hull
    m.triMirror(pNose, pSpineMid, pWingMid, hull);
    m.triMirror(pNose, pWingMid, pWingOut, sec);
    m.triMirror(pSpineMid, pSpineRear, pRearIn, hull);
    m.triMirror(pSpineMid, pRearIn, pWingMid, sec);
    m.triMirror(pWingMid, pRearIn, pWingOut, hull);

    // Lower hull & beveled belly
    m.triMirror(pNose, pWingOut, pWingBot, dark);
    m.triMirror(pNose, pWingBot, pKeelMid, dark);
    m.quadMirror(pKeelMid, pWingBot, pRearBot, pKeelRear, dark);
    m.triMirror(pWingBot, pWingOut, pRearBot, dark);

    // Rear transom bulkhead
    m.triMirror(pSpineRear, pRearBot, pRearIn, dark);
    m.triMirror(pSpineRear, pKeelRear, pRearBot, dark);
    m.triMirror(pRearIn, pRearBot, pWingOut, dark);

    // 2. Signature VectorShip Conformal Glowing Neon Trim Lines (visible clearly from chase cam!)
    // Twin bright V-chevron strips sweeping along the upper fuselage & outer leading wing edges
    const addStripe = (a, b, width, lift, col) => {
      const ab = Vec3.sub(b, a);
      const len = Math.max(1e-4, Vec3.len(ab));
      const dir = Vec3.scale(ab, 1 / len);
      const side = Vec3.normalize(Vec3.cross({ x: 0, y: 1, z: 0 }, dir));
      const hw = width * 0.5;
      const aL = { x: a.x - side.x * hw, y: a.y + lift, z: a.z - side.z * hw };
      const aR = { x: a.x + side.x * hw, y: a.y + lift, z: a.z + side.z * hw };
      const bR = { x: b.x + side.x * hw, y: b.y + lift, z: b.z + side.z * hw };
      const bL = { x: b.x - side.x * hw, y: b.y + lift, z: b.z - side.z * hw };
      m.quadMirror(aL, bL, bR, aR, col, 1.0);
    };

    // Outer wing leading-edge neon blade (iconic Vector V-outline!)
    addStripe(
      { x: 0.05, y: 0.15, z: noseZ - 0.14 },
      { x: wingX - 0.04, y: 0.05, z: rearZ + 0.06 },
      0.11,
      0.025,
      trim
    );
    // Inner dorsal racing rail converging from nose to rear engines
    addStripe(
      { x: 0.14, y: 0.24, z: noseZ * 0.52 },
      { x: wingX * 0.44, y: 0.27, z: rearZ + 0.10 },
      0.09,
      0.025,
      trim
    );
    // Rear trailing-edge wing neon accent (super crisp from chase camera!)
    m.quadMirror(
      { x: wingX * 0.42, y: 0.24, z: rearZ + 0.04 },
      { x: wingX * 0.98, y: 0.04, z: rearZ - 0.01 },
      { x: wingX * 0.98, y: 0.09, z: rearZ - 0.01 },
      { x: wingX * 0.42, y: 0.29, z: rearZ + 0.04 },
      trim,
      1.0
    );

    // 3. Glowing Smoked-Neon Cockpit Canopy (exact VectorShipMeshBuilder.BuildCanopy)
    const cFront = { x: 0, y: 0.30, z: 1.05 };
    const cPeak = { x: 0, y: spineY + 0.16, z: 0.05 };
    const cRear = { x: 0, y: spineY - 0.04, z: -0.92 };
    const cSide = { x: 0.28, y: 0.30, z: -0.10 };
    m.triMirror(cFront, cPeak, cSide, canopy, 0.72);
    m.triMirror(cPeak, cRear, cSide, canopy, 0.65);

    // 4. Variant-Specific Silhouettes (SplitWing prongs, Fortress twin-pods, Hammerhead canard, Genexis neon arcs)
    if (isSplit || isGenexis) {
      const fBaseIn = { x: 0.44, y: 0.06, z: 0.45 };
      const fBaseOut = { x: 0.76, y: 0.04, z: 0.25 };
      const fTip = { x: 0.62, y: 0.08, z: noseZ + 0.22 };
      m.triMirror(fTip, fBaseIn, fBaseOut, hull);
      m.triMirror(fTip, fBaseOut, { x: 0.62, y: -0.08, z: 0.32 }, dark);
      addStripe(fTip, { x: 0.60, y: 0.07, z: rearZ + 0.25 }, 0.08, 0.03, isGenexis ? [0.22, 1.0, 0.56] : trim);
    } else if (isFortress) {
      for (const sx of [-1, 1]) {
        m.box(sx * 0.94, 0.06, -0.35, 0.26, 0.22, 0.96, sec);
        m.box(sx * 0.94, 0.30, -0.35, 0.10, 0.03, 0.88, trim, 1.0);
      }
    } else if (isHammer) {
      const hInF = { x: 0.14, y: 0.06, z: noseZ - 0.10 };
      const hInR = { x: 0.32, y: 0.06, z: noseZ - 0.72 };
      const hOutF = { x: 1.08, y: 0.04, z: noseZ - 0.28 };
      const hOutR = { x: 1.02, y: 0.04, z: noseZ - 0.64 };
      m.quadMirror(hInF, hInR, hOutR, hOutF, hull);
      addStripe(hInF, hOutF, 0.08, 0.03, trim);
    }

    // Sleek Low-Profile Cantilever Tailfins (angled twin vector fins)
    const finX = isFortress ? 0.92 : wingX * 0.62;
    const finTilt = isNeedle ? 0.24 : 0.14;
    const fBaseF = { x: finX, y: 0.12, z: -0.35 };
    const fBaseR = { x: finX, y: 0.10, z: rearZ - 0.02 };
    const fTopR = { x: finX + finTilt, y: 0.54, z: rearZ - 0.14 };
    const fTopF = { x: finX + finTilt * 0.65, y: 0.44, z: -0.88 };
    m.quadMirror(fBaseF, fBaseR, fTopR, fTopF, sec);
    m.quadMirror(fBaseR, fBaseF, fTopF, fTopR, hull);
    // Bright neon dorsal fin edge
    addStripe(fTopF, fTopR, 0.055, 0.02, trim);

    // 5. Exact VectorShipMeshBuilder.BuildEngines (Tight Luminous Rectangular Rear Thruster Blocks!)
    const exX = isFortress ? 0.56 : isNeedle ? 0.24 : 0.32;
    const exW = isFortress ? 0.20 : 0.16;
    const exH = 0.12;
    const exZ = rearZ - 0.04;
    for (const sx of [-1, 1]) {
      const cx = sx * exX;
      // Dark thruster housing collar
      m.box(cx, 0.04, rearZ + 0.02, exW + 0.04, exH + 0.04, 0.08, dark);
      // Blinding white-hot inner plasma port facing rear (-Z)
      m.quad(
        { x: cx - exW, y: 0.04 - exH, z: exZ },
        { x: cx - exW, y: 0.04 + exH, z: exZ },
        { x: cx + exW, y: 0.04 + exH, z: exZ },
        { x: cx + exW, y: 0.04 - exH, z: exZ },
        exhaust,
        1.0
      );
      m.quad(
        { x: cx - exW * 0.62, y: 0.04 - exH * 0.55, z: exZ - 0.02 },
        { x: cx - exW * 0.62, y: 0.04 + exH * 0.55, z: exZ - 0.02 },
        { x: cx + exW * 0.62, y: 0.04 + exH * 0.55, z: exZ - 0.02 },
        { x: cx + exW * 0.62, y: 0.04 - exH * 0.55, z: exZ - 0.02 },
        [0.95, 0.99, 1.0],
        1.0
      );
    }

    // 6. Exact VectorShipMeshBuilder.BuildRearLight (Crisp Luminous Rear Tail Light Bar!)
    m.quad(
      { x: -0.26, y: 0.24, z: rearZ + 0.04 },
      { x: -0.26, y: 0.30, z: rearZ + 0.04 },
      { x: 0.26, y: 0.30, z: rearZ + 0.04 },
      { x: 0.26, y: 0.24, z: rearZ + 0.04 },
      rearBar,
      1.0
    );

    return m.toData(scale);
  }

  NL.SHIP_LIVERIES = SHIP_LIVERIES;
  NL.SHIP_SPECS = SHIP_SPECS;
  NL.getShipSpec = getShipSpec;
  NL.getLivery = getLivery;
  NL.buildShipMesh = buildShipMesh;
})(typeof window !== 'undefined' ? window : globalThis);
