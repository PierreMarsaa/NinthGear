// Zero-dependency WebGL 3D Engine with Multi-Pass Gaussian HDR Bloom
// Faithfully reproduces Nitelore: Galaxy (IosBaselineVisuals, NeonValeTrackMeshBuilder, NeonValeSceneryBuilder)
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const { Vec3, Mat4, GameMath, VisualConstants, CameraViewMode, buildShipMesh } = NL;

  // =========================================================================
  // Shaders:
  // 1. Twilight Sky & Subtle Pinpoint Starfield (Alpha = 0 -> never blooms)
  // 2. Main 3D Scene (Lit + Architectural Window Grid + Fog, Alpha = Bloom Mask)
  // 3. Soft Radial Underglow / Mist Decal Shader
  // 4. Post-Processing: Bright Extract, 9-Tap Gaussian Blur, Filmic Bloom Composite
  // =========================================================================
  const FULLSCREEN_VS = `
    attribute vec2 aPos;
    varying vec2 vUv;
    void main() {
      vUv = aPos * 0.5 + 0.5;
      gl_Position = vec4(aPos, 0.9999, 1.0);
    }
  `;

  const SKY_FS = `
    precision mediump float;
    varying vec2 vUv;
    uniform vec3 uSkyTop;
    uniform vec3 uHorizon;
    uniform vec3 uMist;
    uniform float uYaw;
    uniform float uPitch;
    uniform float uTime;

    float hash21(vec2 p) {
      p = fract(p * vec2(123.34, 456.21));
      p += dot(p, p + 45.32);
      return fract(p.x * p.y);
    }

    void main() {
      // Smooth velvety twilight horizon gradient (authentic Nitelore night sky — no giant retro sun)
      float h = clamp(vUv.y - uPitch * 0.35, 0.0, 1.0);
      float skyT = pow(clamp((h - 0.34) / 0.66, 0.0, 1.0), 0.72);
      vec3 col = mix(uHorizon, uSkyTop, skyT);

      // Soft misty atmospheric horizon glow band
      float hazeBand = exp(-abs(h - 0.41) * 9.5);
      col += uMist * hazeBand * 0.32;

      // Subtle lower valley mist fade below horizon
      float below = smoothstep(0.42, 0.14, h);
      col = mix(col, uHorizon * 0.65 + uMist * 0.25, below * 0.55);

      // Subtle distant twilight glow dome on one side of sky
      float glowX = mod(uYaw * 0.22 + 0.68, 1.0);
      float glowD = length(vec2((vUv.x - glowX) * 1.4, (h - 0.45) * 1.8));
      col += uMist * exp(-glowD * 3.4) * 0.24;

      // Delicate pinpoint stars in upper twilight sky
      if (h > 0.45) {
        vec2 starUv = vec2(vUv.x * 135.0 + uYaw * 36.0, vUv.y * 78.0);
        vec2 cell = floor(starUv);
        vec2 local = fract(starUv) - 0.5;
        float rnd = hash21(cell);
        if (rnd > 0.972) {
          vec2 jit = vec2(hash21(cell + 19.1) - 0.5, hash21(cell + 73.7) - 0.5) * 0.52;
          float d = length(local - jit);
          float star = smoothstep(0.14, 0.02, d);
          float tw = 0.65 + 0.35 * sin(uTime * 2.4 + rnd * 120.0);
          float fade = smoothstep(0.45, 0.75, h);
          col += vec3(0.86, 0.91, 1.0) * star * tw * fade * 0.85;
        }
      }

      // Alpha = 0.0 so sky never bleeds into neon bloom pass
      gl_FragColor = vec4(col, 0.0);
    }
  `;

  const SCENE_VS = `
    attribute vec3 aPos;
    attribute vec3 aNorm;
    attribute vec3 aCol;
    attribute float aEmi;

    uniform mat4 uMVP;
    uniform mat4 uModel;
    uniform vec3 uCamPos;

    varying vec3 vCol;
    varying vec3 vNorm;
    varying vec3 vWorldPos;
    varying vec3 vViewDir;
    varying float vEmi;
    varying float vDist;

    void main() {
      vec4 wp = uModel * vec4(aPos, 1.0);
      vWorldPos = wp.xyz;
      vNorm = normalize((uModel * vec4(aNorm, 0.0)).xyz);
      vec3 toCam = uCamPos - wp.xyz;
      vDist = length(toCam);
      vViewDir = toCam / max(0.001, vDist);
      vCol = aCol;
      vEmi = aEmi;
      gl_Position = uMVP * vec4(aPos, 1.0);
    }
  `;

  // Note on aEmi encoding:
  //   0.0 .. 1.0 : standard emissive / bloom intensity (0 = lit matte/glossy, 1 = full HDR neon bloom)
  //  -1.0        : architectural skyscraper facade -> procedural crisp lit window grid!
  const SCENE_FS = `
    precision mediump float;
    varying vec3 vCol;
    varying vec3 vNorm;
    varying vec3 vWorldPos;
    varying vec3 vViewDir;
    varying float vEmi;
    varying float vDist;

    uniform vec3 uLightDir;
    uniform vec3 uFogColor;
    uniform float uFogStart;
    uniform float uFogEnd;
    uniform vec3 uTint;
    uniform float uAlpha;
    uniform float uEmiBoost;
    uniform vec3 uWinA;
    uniform vec3 uWinB;
    uniform vec3 uWinC;

    float hash21(vec2 p) {
      p = fract(p * vec2(127.1, 311.7));
      p += dot(p, p + 34.5);
      return fract(p.x * p.y);
    }

    void main() {
      vec3 n = normalize(vNorm);
      vec3 v = normalize(vViewDir);
      vec3 baseCol = vCol;
      float emi = clamp(vEmi, 0.0, 1.0);
      float bloomMask = 0.0;

      if (vEmi < -0.5) {
        // Architectural skyscraper facade with delicate, realistic lit window grid
        float ndl = max(dot(n, uLightDir), 0.0);
        baseCol = vCol * (0.48 + 0.42 * ndl + 0.16 * max(n.y, 0.0));
        if (abs(n.y) < 0.35) {
          float horiz = abs(n.x) > abs(n.z) ? vWorldPos.z : vWorldPos.x;
          vec2 grid = vec2(horiz * 0.54, vWorldPos.y * 0.44);
          vec2 cell = floor(grid);
          vec2 uv = fract(grid);
          // Crisp small architectural windows with clean mullions
          float pane = step(0.24, uv.x) * step(uv.x, 0.76) * step(0.30, uv.y) * step(uv.y, 0.72);
          float h = hash21(cell + floor(vWorldPos.xz * 0.025));
          float litChance = step(0.71, h);
          float floorBand = step(0.91, hash21(vec2(cell.y, floor(vWorldPos.x * 0.04))));
          float isLit = pane * max(litChance, floorBand * 0.75);
          if (isLit > 0.1) {
            vec3 wCol = h > 0.90 ? uWinB : (h > 0.79 ? uWinA : uWinC);
            baseCol = mix(baseCol, wCol * 0.95, isLit);
            bloomMask = isLit * 0.42;
          }
        }
      } else {
        float ndl = max(dot(n, uLightDir), 0.0);
        float backL = max(dot(n, normalize(vec3(-uLightDir.x, 0.4, -uLightDir.z))), 0.0);
        vec3 halfV = normalize(uLightDir + v);
        float spec = pow(max(dot(n, halfV), 0.0), 28.0) * (1.0 - emi) * 0.26;
        float rim = pow(1.0 - abs(dot(n, v)), 3.0) * (1.0 - emi) * 0.22;
        float hemi = 0.36 + 0.28 * max(n.y, 0.0) + 0.52 * ndl + 0.18 * backL;
        vec3 lit = vCol * hemi + vec3(0.45, 0.62, 0.95) * (spec + rim);
        vec3 glow = vCol * (1.12 + uEmiBoost);
        baseCol = mix(lit, glow, emi) * uTint;
        bloomMask = smoothstep(0.45, 0.95, emi) * (0.85 + uEmiBoost * 0.4);
      }

      // Smooth exponential-feeling atmospheric horizon fog
      float fogLin = clamp((vDist - uFogStart) / max(1.0, uFogEnd - uFogStart), 0.0, 1.0);
      float fogT = fogLin * fogLin * (3.0 - 2.0 * fogLin);
      float emiFog = fogT * (1.0 - bloomMask * 0.32);
      vec3 finalCol = mix(baseCol, uFogColor, emiFog);
      float finalBloom = bloomMask * (1.0 - fogT * 0.65);

      // For translucent additive passes, uAlpha controls blend opacity;
      // For opaque passes (uAlpha >= 0.99), alpha encodes the bloom emission mask!
      float outAlpha = uAlpha < 0.99 ? uAlpha : clamp(finalBloom, 0.0, 1.0);
      gl_FragColor = vec4(finalCol, outAlpha);
    }
  `;

  // Soft Radial Underglow Decal Shader (for ship road underglow pools!)
  const GLOW_VS = `
    attribute vec3 aPos;
    attribute vec2 aUv;
    uniform mat4 uMVP;
    varying vec2 vUv;
    void main() {
      vUv = aUv;
      gl_Position = uMVP * vec4(aPos, 1.0);
    }
  `;

  const GLOW_FS = `
    precision mediump float;
    varying vec2 vUv;
    uniform vec3 uColor;
    uniform float uIntensity;
    void main() {
      float d = length(vUv * 2.0 - 1.0);
      float falloff = pow(clamp(1.0 - d, 0.0, 1.0), 2.1);
      float core = exp(-d * d * 5.0) * 0.65;
      float a = clamp((falloff * 0.65 + core) * uIntensity, 0.0, 1.0);
      gl_FragColor = vec4(uColor * a, a);
    }
  `;

  // Post-processing Bright Extract (reads RGB * BloomMask from Alpha!)
  const EXTRACT_FS = `
    precision mediump float;
    varying vec2 vUv;
    uniform sampler2D uScene;
    void main() {
      vec4 s = texture2D(uScene, vUv);
      vec3 bright = s.rgb * s.a * 1.45;
      gl_FragColor = vec4(bright, 1.0);
    }
  `;

  // 9-tap Separable Gaussian Blur
  const BLUR_FS = `
    precision mediump float;
    varying vec2 vUv;
    uniform sampler2D uTex;
    uniform vec2 uDir;
    void main() {
      vec3 sum = texture2D(uTex, vUv).rgb * 0.227027;
      sum += texture2D(uTex, vUv + uDir * 1.384615).rgb * 0.316216;
      sum += texture2D(uTex, vUv - uDir * 1.384615).rgb * 0.316216;
      sum += texture2D(uTex, vUv + uDir * 3.230769).rgb * 0.070270;
      sum += texture2D(uTex, vUv - uDir * 3.230769).rgb * 0.070270;
      gl_FragColor = vec4(sum, 1.0);
    }
  `;

  // Final Composite: Scene + Dual-Scale Gaussian Neon Bloom + Filmic Highlight Roll-Off + Subtle Vignette
  const COMPOSITE_FS = `
    precision mediump float;
    varying vec2 vUv;
    uniform sampler2D uScene;
    uniform sampler2D uBloomTight;
    uniform sampler2D uBloomWide;
    uniform float uBloomStrength;
    uniform float uBoost;

    void main() {
      vec4 base = texture2D(uScene, vUv);
      vec3 bTight = texture2D(uBloomTight, vUv).rgb;
      vec3 bWide = texture2D(uBloomWide, vUv).rgb;

      // Combine razor-sharp scene with lush two-tier neon bloom halo
      vec3 col = base.rgb + (bTight * 0.72 + bWide * 0.92) * uBloomStrength;

      // Subtle hot-core luminance lift on intensely blooming neon
      float lum = max(col.r, max(col.g, col.b));
      if (lum > 1.05) {
        col = mix(col, vec3(1.0), clamp((lum - 1.05) * 0.32, 0.0, 0.45));
      }

      // Soft ACES-inspired filmic tone curve (preserves crisp blacks and luminous neon!)
      col = (col * (2.51 * col + 0.03)) / (col * (2.43 * col + 0.59) + 0.14);

      // Subtle cinematic edge vignette + boost speed aura
      vec2 dc = vUv - 0.5;
      float vig = 1.0 - dot(dc, dc) * (0.48 + uBoost * 0.22);
      col *= clamp(vig, 0.55, 1.0);

      gl_FragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
  `;

  // =========================================================================
  // Geometry Builder Helpers
  // =========================================================================
  class GeoBuilder {
    constructor() {
      this.pos = [];
      this.nrm = [];
      this.col = [];
      this.emi = [];
    }
    tri(a, b, c, color, emissive = 0.0, forcedNormal = null) {
      let n = forcedNormal;
      if (!n) {
        const ab = Vec3.sub(b, a);
        const ac = Vec3.sub(c, a);
        n = Vec3.normalize(Vec3.cross(ab, ac));
      }
      for (const p of [a, b, c]) {
        this.pos.push(p.x, p.y, p.z);
        this.nrm.push(n.x, n.y, n.z);
        this.col.push(color[0], color[1], color[2]);
        this.emi.push(emissive);
      }
    }
    quad(a, b, c, d, color, emissive = 0.0, forcedNormal = null) {
      this.tri(a, b, c, color, emissive, forcedNormal);
      this.tri(a, c, d, color, emissive, forcedNormal);
    }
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
      this.quad(v[3], v[2], v[6], v[7], color, emissive);
      this.quad(v[0], v[4], v[5], v[1], color, emissive);
      this.quad(v[4], v[7], v[6], v[5], color, emissive);
      this.quad(v[1], v[2], v[3], v[0], color, emissive);
      this.quad(v[1], v[5], v[6], v[2], color, emissive);
      this.quad(v[0], v[3], v[7], v[4], color, emissive);
    }
    // Architectural tower block: roof is dark, vertical walls tagged with aEmi = -1.0 for procedural lit windows!
    towerBox(cx, yBot, yTop, cz, hx, hz, wallColor, roofTrimColor) {
      const v = [
        { x: cx - hx, y: yBot, z: cz - hz },
        { x: cx + hx, y: yBot, z: cz - hz },
        { x: cx + hx, y: yTop, z: cz - hz },
        { x: cx - hx, y: yTop, z: cz - hz },
        { x: cx - hx, y: yBot, z: cz + hz },
        { x: cx + hx, y: yBot, z: cz + hz },
        { x: cx + hx, y: yTop, z: cz + hz },
        { x: cx - hx, y: yTop, z: cz + hz },
      ];
      // Roof
      this.quad(v[3], v[2], v[6], v[7], wallColor, 0.0);
      // 4 vertical facades with procedural lit windows (-1.0 tag!)
      this.quad(v[4], v[7], v[6], v[5], wallColor, -1.0);
      this.quad(v[1], v[2], v[3], v[0], wallColor, -1.0);
      this.quad(v[1], v[5], v[6], v[2], wallColor, -1.0);
      this.quad(v[0], v[3], v[7], v[4], wallColor, -1.0);

      // Subtle razor-thin neon roof perimeter trim (keeps roof slab dark & architectural!)
      if (roofTrimColor) {
        const t = 0.35;
        const rimY = yTop + t * 0.5;
        this.box(cx, rimY, cz - hz, hx + t, t * 0.5, t * 0.5, roofTrimColor, 0.9);
        this.box(cx, rimY, cz + hz, hx + t, t * 0.5, t * 0.5, roofTrimColor, 0.9);
        this.box(cx - hx, rimY, cz, t * 0.5, t * 0.5, hz + t, roofTrimColor, 0.9);
        this.box(cx + hx, rimY, cz, t * 0.5, t * 0.5, hz + t, roofTrimColor, 0.9);
      }
    }
    toData() {
      return {
        positions: new Float32Array(this.pos),
        normals: new Float32Array(this.nrm),
        colors: new Float32Array(this.col),
        emissive: new Float32Array(this.emi),
        vertexCount: this.pos.length / 3,
      };
    }
  }

  // Sleek tight thruster plume (short rectangular tapered plasma jet — NOT giant cartoon cones!)
  function buildThrusterJetData(w, h, len, color) {
    const g = new GeoBuilder();
    const f0 = { x: -w, y: -h, z: 0 };
    const f1 = { x: w, y: -h, z: 0 };
    const f2 = { x: w, y: h, z: 0 };
    const f3 = { x: -w, y: h, z: 0 };
    const tip = { x: 0, y: 0, z: -len };
    g.tri(f0, f1, tip, color, 1.0);
    g.tri(f1, f2, tip, color, 1.0);
    g.tri(f2, f3, tip, color, 1.0);
    g.tri(f3, f0, tip, color, 1.0);
    return g.toData();
  }

  function buildOctahedronData(rx, ry, rz, color, emissive = 1.0) {
    const g = new GeoBuilder();
    const top = { x: 0, y: ry, z: 0 };
    const bot = { x: 0, y: -ry, z: 0 };
    const ring = [
      { x: rx, y: 0, z: 0 },
      { x: 0, y: 0, z: rz },
      { x: -rx, y: 0, z: 0 },
      { x: 0, y: 0, z: -rz },
    ];
    for (let i = 0; i < 4; i++) {
      const a = ring[i];
      const b = ring[(i + 1) % 4];
      g.tri(top, a, b, color, emissive);
      g.tri(bot, b, a, color, emissive);
    }
    return g.toData();
  }

  function buildShieldData(rx, ry, rz) {
    const g = new GeoBuilder();
    const rings = 7;
    const segs = 14;
    const c = [0.22, 1.0, 0.62];
    const pt = (lat, lon) => ({
      x: Math.cos(lat) * Math.cos(lon) * rx,
      y: Math.sin(lat) * ry,
      z: Math.cos(lat) * Math.sin(lon) * rz,
    });
    for (let i = 0; i < rings; i++) {
      const la0 = -Math.PI * 0.5 + (i / rings) * Math.PI;
      const la1 = -Math.PI * 0.5 + ((i + 1) / rings) * Math.PI;
      for (let j = 0; j < segs; j++) {
        const lo0 = (j / segs) * Math.PI * 2;
        const lo1 = ((j + 1) / segs) * Math.PI * 2;
        g.quad(pt(la0, lo0), pt(la0, lo1), pt(la1, lo1), pt(la1, lo0), c, 1.0);
      }
    }
    return g.toData();
  }

  function buildDiscData(radius, color, emissive = 0.6) {
    const g = new GeoBuilder();
    const segs = 12;
    const center = { x: 0, y: 0, z: 0 };
    for (let i = 0; i < segs; i++) {
      const a0 = (i / segs) * Math.PI * 2;
      const a1 = ((i + 1) / segs) * Math.PI * 2;
      g.tri(
        center,
        { x: Math.cos(a0) * radius, y: 0, z: Math.sin(a0) * radius },
        { x: Math.cos(a1) * radius, y: 0, z: Math.sin(a1) * radius },
        color,
        emissive,
        { x: 0, y: 1, z: 0 }
      );
    }
    return g.toData();
  }

  // =========================================================================
  // WebGL 3D Renderer with Two-Tier Gaussian Bloom Post-Processing
  // =========================================================================
  class Renderer3D {
    constructor(canvas) {
      this.canvas = canvas;
      this.gl = null;
      this.ready = false;

      // Shader programs
      this.skyProg = null;
      this.sceneProg = null;
      this.glowProg = null;
      this.extractProg = null;
      this.blurProg = null;
      this.compositeProg = null;

      // Post-process FBO targets
      this.fsQuadBuf = null;
      this.glowQuadBuf = null;
      this.sceneFbo = null;
      this.bloomA = null;
      this.bloomB = null;
      this.bloomWideA = null;
      this.bloomWideB = null;
      this.fboW = 0;
      this.fboH = 0;

      // Track & scenery GPU buffers
      this.trackGpu = null;
      this.sceneryGpu = null;
      this.mistGpu = null;
      this.skyBeamsGpu = null;
      this.airTraffic = [];
      this.currentTrackKey = null;

      this.shipGpuCache = new Map();
      this.propGpu = {};
      this.dynBuf = null;

      // Spline-anchored damped camera state (zero longitudinal lag at 750+ km/h)
      this.camPos = Vec3.create(0, 8, -14);
      this.camLook = Vec3.create(0, 3, 20);
      this.camUp = Vec3.create(0, 1, 0);
      this.camFov = VisualConstants.CAMERA_BASE_FOV;
      this.camLatSmooth = 0;
      this.camHeightSmooth = 0;
      this.camDistSmooth = VisualConstants.CAMERA_BASE_DIST;
      this.camInit = false;
      this.cameraMode = CameraViewMode.Chase;
      this.shakeTime = 0;
      this.shakeMag = 0;

      this.initGL();
    }

    initGL() {
      const opts = { antialias: false, alpha: false, depth: true, powerPreference: 'high-performance' };
      const gl = this.canvas.getContext('webgl', opts) || this.canvas.getContext('experimental-webgl', opts);
      if (!gl) return;
      this.gl = gl;

      this.skyProg = this._createProgram(FULLSCREEN_VS, SKY_FS);
      this.sceneProg = this._createProgram(SCENE_VS, SCENE_FS);
      this.glowProg = this._createProgram(GLOW_VS, GLOW_FS);
      this.extractProg = this._createProgram(FULLSCREEN_VS, EXTRACT_FS);
      this.blurProg = this._createProgram(FULLSCREEN_VS, BLUR_FS);
      this.compositeProg = this._createProgram(FULLSCREEN_VS, COMPOSITE_FS);
      if (!this.skyProg || !this.sceneProg || !this.compositeProg) return;

      // Fullscreen quad
      this.fsQuadBuf = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, this.fsQuadBuf);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);

      // Unit XZ plane quad for soft ship road underglow pools (pos3 + uv2 interleaved)
      this.glowQuadBuf = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, this.glowQuadBuf);
      gl.bufferData(
        gl.ARRAY_BUFFER,
        new Float32Array([
          -1, 0, -1, 0, 0,
           1, 0, -1, 1, 0,
           1, 0,  1, 1, 1,
          -1, 0, -1, 0, 0,
           1, 0,  1, 1, 1,
          -1, 0,  1, 0, 1,
        ]),
        gl.STATIC_DRAW
      );

      this.dynBuf = {
        pos: gl.createBuffer(),
        nrm: gl.createBuffer(),
        col: gl.createBuffer(),
        emi: gl.createBuffer(),
      };

      // Shared 3D props
      this.propGpu.jet = this._uploadMesh(buildThrusterJetData(0.24, 0.16, 1.35, [1.0, 0.72, 0.25]));
      this.propGpu.jetCore = this._uploadMesh(buildThrusterJetData(0.14, 0.09, 0.90, [0.95, 0.99, 1.0]));
      this.propGpu.coin = this._uploadMesh(buildOctahedronData(0.85, 1.25, 0.40, [1.0, 0.86, 0.22], 1.0));
      this.propGpu.missile = this._uploadMesh(buildOctahedronData(0.38, 0.38, 2.0, [1.0, 0.26, 0.22], 1.0));
      this.propGpu.bolt = this._uploadMesh(buildOctahedronData(0.20, 0.20, 3.0, [0.30, 0.96, 1.0], 1.0));
      this.propGpu.mine = this._uploadMesh(buildOctahedronData(1.10, 1.00, 1.10, [1.0, 0.56, 0.12], 1.0));
      this.propGpu.oil = this._uploadMesh(buildDiscData(2.4, [0.46, 0.12, 0.70], 0.8));
      this.propGpu.shield = this._uploadMesh(buildShieldData(2.6, 1.5, 4.0));
      this.propGpu.trafficCar = this._uploadMesh(buildOctahedronData(1.6, 0.75, 4.2, [1.0, 0.92, 0.75], 1.0));
      this.propGpu.pedestal = this._uploadMesh(this._buildGaragePedestal());

      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.enable(gl.CULL_FACE);
      gl.cullFace(gl.BACK);

      this.ready = true;
    }

    _compile(type, src) {
      const gl = this.gl;
      const sh = gl.createShader(type);
      gl.shaderSource(sh, src);
      gl.compileShader(sh);
      if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
        console.error('Shader error:', gl.getShaderInfoLog(sh));
        gl.deleteShader(sh);
        return null;
      }
      return sh;
    }

    _createProgram(vsSrc, fsSrc) {
      const gl = this.gl;
      const vs = this._compile(gl.VERTEX_SHADER, vsSrc);
      const fs = this._compile(gl.FRAGMENT_SHADER, fsSrc);
      if (!vs || !fs) return null;
      const p = gl.createProgram();
      gl.attachShader(p, vs);
      gl.attachShader(p, fs);
      gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS)) {
        console.error('Program link error:', gl.getProgramInfoLog(p));
        return null;
      }
      return p;
    }

    _createFbo(w, h, withDepth = false) {
      const gl = this.gl;
      const tex = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

      const fbo = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);

      let depth = null;
      if (withDepth) {
        depth = gl.createRenderbuffer();
        gl.bindRenderbuffer(gl.RENDERBUFFER, depth);
        gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT16, w, h);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, depth);
      }

      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      return { fbo, tex, depth, w, h };
    }

    _deleteFbo(target) {
      if (!target || !this.gl) return;
      this.gl.deleteTexture(target.tex);
      this.gl.deleteFramebuffer(target.fbo);
      if (target.depth) this.gl.deleteRenderbuffer(target.depth);
    }

    _ensureFbos(w, h) {
      if (this.fboW === w && this.fboH === h && this.sceneFbo) return;
      this._deleteFbo(this.sceneFbo);
      this._deleteFbo(this.bloomA);
      this._deleteFbo(this.bloomB);
      this._deleteFbo(this.bloomWideA);
      this._deleteFbo(this.bloomWideB);

      const bw = Math.max(64, Math.floor(w / 3));
      const bh = Math.max(64, Math.floor(h / 3));
      const ww = Math.max(48, Math.floor(w / 7));
      const wh = Math.max(48, Math.floor(h / 7));

      this.sceneFbo = this._createFbo(w, h, true);
      this.bloomA = this._createFbo(bw, bh, false);
      this.bloomB = this._createFbo(bw, bh, false);
      this.bloomWideA = this._createFbo(ww, wh, false);
      this.bloomWideB = this._createFbo(ww, wh, false);
      this.fboW = w;
      this.fboH = h;
    }

    _uploadMesh(data) {
      const gl = this.gl;
      const mk = (arr) => {
        const b = gl.createBuffer();
        gl.bindBuffer(gl.ARRAY_BUFFER, b);
        gl.bufferData(gl.ARRAY_BUFFER, arr, gl.STATIC_DRAW);
        return b;
      };
      return {
        pos: mk(data.positions),
        nrm: mk(data.normals),
        col: mk(data.colors),
        emi: mk(data.emissive),
        count: data.vertexCount,
      };
    }

    _deleteMesh(gpu) {
      if (!gpu || !this.gl) return;
      this.gl.deleteBuffer(gpu.pos);
      this.gl.deleteBuffer(gpu.nrm);
      this.gl.deleteBuffer(gpu.col);
      this.gl.deleteBuffer(gpu.emi);
    }

    _buildGaragePedestal() {
      const g = new GeoBuilder();
      const segs = 32;
      const rOuter = 6.2;
      const rInner = 5.75;
      const cDeck = [0.018, 0.020, 0.036];
      const cRing = [0.14, 0.96, 1.00];
      const cRib = [0.24, 0.14, 0.44];
      for (let i = 0; i < segs; i++) {
        const a0 = (i / segs) * Math.PI * 2;
        const a1 = ((i + 1) / segs) * Math.PI * 2;
        const c0 = Math.cos(a0), s0 = Math.sin(a0);
        const c1 = Math.cos(a1), s1 = Math.sin(a1);
        g.tri(
          { x: 0, y: 0, z: 0 },
          { x: c1 * rInner, y: 0, z: s1 * rInner },
          { x: c0 * rInner, y: 0, z: s0 * rInner },
          i % 4 === 0 ? cRib : cDeck,
          0.0
        );
        // Razor-thin glowing outer neon ring
        g.quad(
          { x: c0 * rInner, y: 0.03, z: s0 * rInner },
          { x: c1 * rInner, y: 0.03, z: s1 * rInner },
          { x: c1 * rOuter, y: 0.03, z: s1 * rOuter },
          { x: c0 * rOuter, y: 0.03, z: s0 * rOuter },
          cRing,
          1.0
        );
        g.quad(
          { x: c0 * rOuter, y: 0.03, z: s0 * rOuter },
          { x: c1 * rOuter, y: 0.03, z: s1 * rOuter },
          { x: c1 * (rOuter + 0.45), y: -0.9, z: s1 * (rOuter + 0.45) },
          { x: c0 * (rOuter + 0.45), y: -0.9, z: s0 * (rOuter + 0.45) },
          [0.02, 0.025, 0.05],
          0.0
        );
      }
      return g.toData();
    }

    getShipGpu(spec, livery) {
      const key = `${spec.variant}_${livery.id}`;
      if (!this.shipGpuCache.has(key)) {
        const data = buildShipMesh(spec.variant, livery, VisualConstants.VECTOR_SCALE);
        this.shipGpuCache.set(key, this._uploadMesh(data));
      }
      return this.shipGpuCache.get(key);
    }

    resize() {
      if (!this.canvas || !this.gl) return;
      const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
      const w = Math.max(320, Math.floor(this.canvas.clientWidth * dpr));
      const h = Math.max(240, Math.floor(this.canvas.clientHeight * dpr));
      if (this.canvas.width !== w || this.canvas.height !== h) {
        this.canvas.width = w;
        this.canvas.height = h;
      }
      this._ensureFbos(this.canvas.width, this.canvas.height);
    }

    triggerShake(mag = 0.65, duration = 0.25) {
      this.shakeMag = Math.max(this.shakeMag, mag);
      this.shakeTime = Math.max(this.shakeTime, duration);
    }

    resetCamera(ship) {
      this.camInit = false;
      this.camLatSmooth = ship ? ship.lateral : 0;
      this.camHeightSmooth = ship ? ship.height : 0;
      this.camDistSmooth = VisualConstants.CAMERA_BASE_DIST;
      if (ship) {
        this.camPos = Vec3.addScaled(Vec3.addScaled(ship.worldPos, ship.worldForward, -9.5), ship.worldUp, 3.0);
        this.camLook = Vec3.addScaled(ship.worldPos, ship.worldForward, 14);
        this.camUp = Vec3.clone(ship.worldUp);
      }
    }

    // =========================================================================
    // Build Authentic Nitelore Track Ribbon + Thin White Gates + Architectural Scenery
    // =========================================================================
    loadTrack(track) {
      if (!this.ready) return;
      const key = `${track.def.id}_${track.mirrored ? 'M' : 'N'}`;
      if (this.currentTrackKey === key && this.trackGpu) return;

      this._deleteMesh(this.trackGpu);
      this._deleteMesh(this.sceneryGpu);
      this._deleteMesh(this.mistGpu);
      this._deleteMesh(this.skyBeamsGpu);

      this.trackGpu = this._uploadMesh(this._buildTrackMesh(track));
      const sc = this._buildSceneryMeshes(track);
      this.sceneryGpu = this._uploadMesh(sc.solid);
      this.mistGpu = this._uploadMesh(sc.mist);
      this.skyBeamsGpu = this._uploadMesh(sc.beams);
      this.airTraffic = sc.airTraffic;
      this.currentTrackKey = key;
    }

    _buildTrackMesh(track) {
      const g = new GeoBuilder();
      const sp = track.spline;
      const frames = sp.frames;
      const n = frames.length;
      const hw = track.halfWidth;
      const theme = track.theme;
      const CurlSurface = NL.CurlSurface;

      const wallH = 0.88;
      const capH = 0.16;
      const wallThick = 0.32;
      const deckThick = 1.60;
      const wallDark = [0.028, 0.032, 0.062];
      const darkUnder = [0.016, 0.018, 0.036];
      const whiteGlow = [0.98, 0.99, 1.0];
      const jumpRimCol = [1.0, 0.35, 0.12]; // Exact IosBaselineVisuals.JumpRim!

      // Unified surface point resolver matching flat, ramped (JumpGap), and curled (Half-Pipe/Tube) deck!
      const surfPt = (f, lat, lift, curl, rLift) => {
        if (curl > 0.002) {
          return CurlSurface.surfaceFrame(f, lat, curl, hw, lift + rLift);
        }
        return {
          position: {
            x: f.position.x + f.right.x * lat + f.up.x * (lift + rLift),
            y: f.position.y + f.right.y * lat + f.up.y * (lift + rLift),
            z: f.position.z + f.right.z * lat + f.up.z * (lift + rLift),
          },
          up: f.up,
          right: f.right,
          forward: f.forward,
        };
      };

      const pt = (f, lat, h, rLift = 0) => ({
        x: f.position.x + f.right.x * lat + f.up.x * (h + rLift),
        y: f.position.y + f.right.y * lat + f.up.y * (h + rLift),
        z: f.position.z + f.right.z * lat + f.up.z * (h + rLift),
      });

      // 1. Road Surface Ribbon (Flat + Integrated JumpGap Ramps + Open Gap Voids + Curved CurlSurface Half-Pipes!)
      for (let i = 0; i < n; i++) {
        const f0 = frames[i];
        const f1 = frames[(i + 1) % n];
        const s0 = f0.s;
        const s1 = f1.s;
        const sMid = sp.wrapS(s0 + sp.spacing * 0.5);

        // Real open JumpGap void: skip emitting deck & rails across open chasm!
        if (track.containsGap && track.containsGap(sMid)) continue;

        const rLift0 = track.maxRampLift ? track.maxRampLift(s0 + 0.01) : 0;
        const rLift1 = track.maxRampLift ? track.maxRampLift(s1 - 0.01) : 0;
        const curl0 = track.curlAt ? track.curlAt(s0) : 0;
        const curl1 = track.curlAt ? track.curlAt(s1) : 0;
        const isCurled = curl0 > 0.002 || curl1 > 0.002;

        if (isCurled) {
          // Exact NeonValeTrackMeshBuilder.AddCurlSegment: 16-strip silky-smooth curved concave half-pipe / cyber-tube!
          const slices = 16;
          for (let k = 0; k < slices; k++) {
            const u0 = -hw + (k / slices) * (hw * 2);
            const u1 = -hw + ((k + 1) / slices) * (hw * 2);
            const a0 = surfPt(f0, u0, 0, curl0, rLift0);
            const b0 = surfPt(f0, u1, 0, curl0, rLift0);
            const b1 = surfPt(f1, u1, 0, curl1, rLift1);
            const a1 = surfPt(f1, u0, 0, curl1, rLift1);
            g.quad(a0.position, b0.position, b1.position, a1.position, theme.deck, 0.0, a0.up);

            // Curved underside dark shell
            const ua0 = surfPt(f0, u0, -0.75, curl0, rLift0);
            const ub0 = surfPt(f0, u1, -0.75, curl0, rLift0);
            const ub1 = surfPt(f1, u1, -0.75, curl1, rLift1);
            const ua1 = surfPt(f1, u0, -0.75, curl1, rLift1);
            g.quad(ub0.position, ua0.position, ua1.position, ub1.position, darkUnder, 0.0);

            // Curved transverse cross-ribs every 2nd segment!
            if (i % 2 === 0) {
              const fRib = sp.frameAt(s0 + 1.1);
              const cRib = track.curlAt(s0 + 1.1);
              const ra0 = surfPt(f0, u0, 0.03, curl0, rLift0);
              const rb0 = surfPt(f0, u1, 0.03, curl0, rLift0);
              const rb1 = surfPt(fRib, u1, 0.03, cRib, rLift0);
              const ra1 = surfPt(fRib, u0, 0.03, cRib, rLift0);
              g.quad(ra0.position, rb0.position, rb1.position, ra1.position, theme.seam, 0.24, ra0.up);
            }
          }

          // Glowing neon curled lip rails along left & right edges (u = ±hw)
          const addCurlRail = (sideU, col) => {
            const innerU = sideU > 0 ? sideU - 0.55 : sideU + 0.55;
            const pA0 = surfPt(f0, Math.min(sideU, innerU), 0.05, curl0, rLift0);
            const pB0 = surfPt(f0, Math.max(sideU, innerU), 0.05, curl0, rLift0);
            const pB1 = surfPt(f1, Math.max(sideU, innerU), 0.05, curl1, rLift1);
            const pA1 = surfPt(f1, Math.min(sideU, innerU), 0.05, curl1, rLift1);
            g.quad(pA0.position, pB0.position, pB1.position, pA1.position, col, 1.0, pA0.up);
          };
          addCurlRail(-hw, theme.railLeft);
          addCurlRail(hw, theme.railRight);

          // Center glowing white dash along bottom of curl trough
          if (i % 3 === 0) {
            const fDash = sp.frameAt(s0 + 3.2);
            const cDash = track.curlAt(s0 + 3.2);
            const d0 = surfPt(f0, -0.30, 0.05, curl0, rLift0);
            const d1 = surfPt(f0, 0.30, 0.05, curl0, rLift0);
            const d2 = surfPt(fDash, 0.30, 0.05, cDash, rLift0);
            const d3 = surfPt(fDash, -0.30, 0.05, cDash, rLift0);
            g.quad(d0.position, d1.position, d2.position, d3.position, whiteGlow, 1.0, d0.up);
          }
          continue;
        }

        // Standard Flat / Integrated JumpGap-Ramped Track Segment
        const l0 = pt(f0, -hw, 0, rLift0);
        const r0 = pt(f0, hw, 0, rLift0);
        const r1 = pt(f1, hw, 0, rLift1);
        const l1 = pt(f1, -hw, 0, rLift1);
        g.quad(l0, r0, r1, l1, theme.deck, 0.0, f0.up);

        // Iconic Nitelore Transverse Cross-Ribs every 2nd segment (~8m pitch, 1.15m wide crisp bar)
        if (i % 2 === 0) {
          const fRib = sp.frameAt(s0 + 1.15);
          const rLiftRib = track.maxRampLift ? track.maxRampLift(s0 + 1.15) : 0;
          g.quad(
            pt(f0, -hw + 0.35, 0.025, rLift0),
            pt(f0, hw - 0.35, 0.025, rLift0),
            pt(fRib, hw - 0.35, 0.025, rLiftRib),
            pt(fRib, -hw + 0.35, 0.025, rLiftRib),
            theme.seam,
            0.22,
            f0.up
          );
        }

        // Crisp glowing pure-white rectangular center lane dashes
        if (i % 3 === 0) {
          const fDash = sp.frameAt(s0 + 3.2);
          const rLiftD = track.maxRampLift ? track.maxRampLift(s0 + 3.2) : 0;
          g.quad(
            pt(f0, -0.30, 0.045, rLift0),
            pt(f0, 0.30, 0.045, rLift0),
            pt(fDash, 0.30, 0.045, rLiftD),
            pt(fDash, -0.30, 0.045, rLiftD),
            whiteGlow,
            1.0,
            f0.up
          );
        }

        // Start/Finish glowing checkered line at s=0
        if (i < 2) {
          const cols = 12;
          for (let c = 0; c < cols; c++) {
            const x0 = -hw + (c / cols) * hw * 2;
            const x1 = -hw + ((c + 1) / cols) * hw * 2;
            const isW = (c + i) % 2 === 0;
            g.quad(
              pt(f0, x0, 0.055),
              pt(f0, x1, 0.055),
              pt(f1, x1, 0.055),
              pt(f1, x0, 0.055),
              isW ? whiteGlow : [0.02, 0.02, 0.04],
              isW ? 1.0 : 0.0,
              f0.up
            );
          }
        }

        // Thin luminous inner road-edge gutter trim lines
        g.quad(pt(f0, -hw + 0.05, 0.04, rLift0), pt(f0, -hw + 0.40, 0.04, rLift0), pt(f1, -hw + 0.40, 0.04, rLift1), pt(f1, -hw + 0.05, 0.04, rLift1), theme.railLeft, 1.0, f0.up);
        g.quad(pt(f0, hw - 0.40, 0.04, rLift0), pt(f0, hw - 0.05, 0.04, rLift0), pt(f1, hw - 0.05, 0.04, rLift1), pt(f1, hw - 0.40, 0.04, rLift1), theme.railRight, 1.0, f0.up);

        // Under-deck beveled hull skirt
        const ul0 = pt(f0, -hw * 0.74, -deckThick, rLift0);
        const ur0 = pt(f0, hw * 0.74, -deckThick, rLift0);
        const ur1 = pt(f1, hw * 0.74, -deckThick, rLift1);
        const ul1 = pt(f1, -hw * 0.74, -deckThick, rLift1);
        g.quad(r0, ur0, ur1, r1, wallDark, 0.0);
        g.quad(l1, ul1, ul0, l0, wallDark, 0.0);
        g.quad(ur0, ul0, ul1, ur1, darkUnder, 0.0);

        // Sleek Dual-Tier Side Guardrails (low dark barrier + razor-bright thin neon top tube!)
        const lWall0 = pt(f0, -hw, wallH, rLift0);
        const lWall1 = pt(f1, -hw, wallH, rLift1);
        const lCapIn0 = pt(f0, -hw, wallH + capH, rLift0);
        const lCapIn1 = pt(f1, -hw, wallH + capH, rLift1);
        const lCapOut0 = pt(f0, -hw - wallThick, wallH + capH, rLift0);
        const lCapOut1 = pt(f1, -hw - wallThick, wallH + capH, rLift1);
        const lOutBot0 = pt(f0, -hw - wallThick, -0.35, rLift0);
        const lOutBot1 = pt(f1, -hw - wallThick, -0.35, rLift1);
        g.quad(l0, l1, lWall1, lWall0, wallDark, 0.0);
        g.quad(lWall0, lWall1, lCapIn1, lCapIn0, theme.railLeft, 1.0);
        g.quad(lCapOut0, lCapIn0, lCapIn1, lCapOut1, theme.railLeft, 1.0);
        g.quad(lOutBot0, lCapOut0, lCapOut1, lOutBot1, darkUnder, 0.0);

        const rWall0 = pt(f0, hw, wallH, rLift0);
        const rWall1 = pt(f1, hw, wallH, rLift1);
        const rCapIn0 = pt(f0, hw, wallH + capH, rLift0);
        const rCapIn1 = pt(f1, hw, wallH + capH, rLift1);
        const rCapOut0 = pt(f0, hw + wallThick, wallH + capH, rLift0);
        const rCapOut1 = pt(f1, hw + wallThick, wallH + capH, rLift1);
        const rOutBot0 = pt(f0, hw + wallThick, -0.35, rLift0);
        const rOutBot1 = pt(f1, hw + wallThick, -0.35, rLift1);
        g.quad(r1, r0, rWall0, rWall1, wallDark, 0.0);
        g.quad(rWall1, rWall0, rCapIn0, rCapIn1, theme.railRight, 1.0);
        g.quad(rCapIn0, rCapOut0, rCapOut1, rCapIn1, theme.railRight, 1.0);
        g.quad(rCapOut0, rOutBot0, rOutBot1, rCapOut1, darkUnder, 0.0);

        // Slender vertical neon marker sticks along rails
        if (i % 16 === 8) {
          const fPost = sp.frameAt(s0 + 0.18);
          const addStick = (lat, col) => {
            const pA = pt(f0, lat, wallH + capH, rLift0);
            const pB = pt(fPost, lat, wallH + capH, rLift0);
            const pC = pt(fPost, lat, wallH + capH + 1.5, rLift0);
            const pD = pt(f0, lat, wallH + capH + 1.5, rLift0);
            g.quad(pA, pB, pC, pD, col, 1.0);
            g.quad(pB, pA, pD, pC, col, 1.0);
          };
          addStick(-hw - 0.14, theme.railLeft);
          addStick(hw + 0.14, theme.railRight);
        }

        // Exact NeonValeTrackMeshBuilder.AddGates: Razor-thin pure-white glowing portal frames
        // Skip gates on curled tubes or jump gap ramps!
        if ((i === 0 || i % 56 === 0) && rLift0 < 0.05) {
          const isStart = i === 0;
          const archH = isStart ? 7.2 : 6.2;
          const postW = isStart ? 0.42 : 0.28;
          const beamH = isStart ? 0.54 : 0.38;
          const fBack = sp.frameAt(s0 + (isStart ? 0.45 : 0.32));

          const addThinBar = (latA, latB, hBot, hTop, col = whiteGlow) => {
            const a0 = pt(f0, latA, hBot),  b0 = pt(f0, latB, hBot);
            const c0 = pt(f0, latB, hTop),  d0 = pt(f0, latA, hTop);
            const a1 = pt(fBack, latA, hBot), b1 = pt(fBack, latB, hBot);
            const c1 = pt(fBack, latB, hTop), d1 = pt(fBack, latA, hTop);
            g.quad(a0, b0, c0, d0, col, 1.0);
            g.quad(b0, a0, d0, c0, col, 1.0);
            g.quad(a1, d1, c1, b1, col, 1.0);
            g.quad(b1, c1, d1, a1, col, 1.0);
            g.quad(a0, a1, d1, d0, col, 1.0);
            g.quad(a1, a0, d0, d1, col, 1.0);
            g.quad(b0, c0, c1, b1, col, 1.0);
            g.quad(b1, c1, c0, b0, col, 1.0);
            g.quad(a0, b0, b1, a1, col, 1.0);
            g.quad(d0, d1, c1, c0, col, 1.0);
          };

          addThinBar(-hw - 0.25, -hw - 0.25 - postW, 0.0, archH);
          addThinBar(hw + 0.25, hw + 0.25 + postW, 0.0, archH);
          addThinBar(-hw - 0.25 - postW, hw + 0.25 + postW, archH, archH + beamH);
        }
      }

      // 2. Exact NeonValeTrackMeshBuilder.AddJumpGeometry (Glowing JumpRim Takeoff & Landing Edges + Gap Beacons!)
      for (const jp of track.jumps) {
        const fTake = sp.frameAt(jp.s);
        const fTakeBack = sp.frameAt(jp.s - 2.2);
        const fLand = sp.frameAt(jp.s + jp.length);
        const fLandFwd = sp.frameAt(jp.s + jp.length + 2.2);
        const lh = jp.rampHeight;
        const lhBack = track.maxRampLift(jp.s - 2.2);

        // Glowing orange-red JumpRim lip across the full takeoff crest + outward-facing armored bulkhead
        g.quad(pt(fTakeBack, -hw, 0.08, lhBack), pt(fTakeBack, hw, 0.08, lhBack), pt(fTake, hw, 0.08, lh), pt(fTake, -hw, 0.08, lh), jumpRimCol, 1.0, fTake.up);
        g.quad(pt(fTake, hw, -deckThick, lh), pt(fTake, -hw, -deckThick, lh), pt(fTake, -hw, 0.08, lh), pt(fTake, hw, 0.08, lh), wallDark, 0.0);
        // Glowing orange-red vertical lip trim facing chasm
        g.quad(pt(fTake, hw, -0.35, lh), pt(fTake, -hw, -0.35, lh), pt(fTake, -hw, 0.08, lh), pt(fTake, hw, 0.08, lh), jumpRimCol, 1.0);

        // Glowing cyan landing threshold rim + front-facing armored bulkhead facing the flying ship!
        g.quad(pt(fLand, -hw, 0.08), pt(fLand, hw, 0.08), pt(fLandFwd, hw, 0.08), pt(fLandFwd, -hw, 0.08), theme.railLeft, 1.0, fLand.up);
        g.quad(pt(fLand, -hw, -deckThick), pt(fLand, hw, -deckThick), pt(fLand, hw, 0.08), pt(fLand, -hw, 0.08), wallDark, 0.0);
        g.quad(pt(fLand, -hw, -0.45), pt(fLand, hw, -0.45), pt(fLand, hw, 0.08), pt(fLand, -hw, 0.08), theme.railLeft, 1.0);

        // Twin glowing side guide beacons flanking the open jump gap (both sides upward-wound + facing-player vertical face!)
        for (let b = 1; b <= 3; b++) {
          const frac = b / 4;
          const fb = sp.frameAt(jp.s + jp.length * frac);
          const fbf = sp.frameAt(jp.s + jp.length * frac + 2.8);
          const arcH = lh * (1 - frac) + Math.sin(frac * Math.PI) * 1.8;
          for (const side of [-1, 1]) {
            const col = side < 0 ? theme.railLeft : theme.railRight;
            const latL = side < 0 ? -(hw + 1.05) : (hw + 0.45);
            const latR = side < 0 ? -(hw + 0.45) : (hw + 1.05);
            // Top glowing bar (upward normal on BOTH left and right sides)
            g.quad(pt(fb, latL, arcH + 0.25), pt(fb, latR, arcH + 0.25), pt(fbf, latR, arcH + 0.25), pt(fbf, latL, arcH + 0.25), col, 1.0, fb.up);
            // Front vertical marker face facing approaching player (-forward)
            g.quad(pt(fb, latL, arcH - 0.35), pt(fb, latR, arcH - 0.35), pt(fb, latR, arcH + 0.25), pt(fb, latL, arcH + 0.25), col, 1.0);
          }
        }
      }

      // Helper for surface-conforming deck patches (respects CurlSurface AND JumpGap ramps!)
      const addSurfacePatch = (sStart, sLen, lat, halfW, color, emissive = 1.0, elev = 0.07, steps = 4) => {
        for (let k = 0; k < steps; k++) {
          const sa = sp.wrapS(sStart + (k / steps) * sLen);
          const sb = sp.wrapS(sStart + ((k + 1) / steps) * sLen);
          const fa0 = track.surfaceFrameAt(sa, lat - halfW, elev);
          const fa1 = track.surfaceFrameAt(sa, lat + halfW, elev);
          const fb1 = track.surfaceFrameAt(sb, lat + halfW, elev);
          const fb0 = track.surfaceFrameAt(sb, lat - halfW, elev);
          g.quad(fa0.position, fa1.position, fb1.position, fb0.position, color, emissive, fa0.up);
        }
      };

      // 3. Exact NeonValeTrackMeshBuilder.AddBoostPads (halfWidth=2.4m, length=6.4m, lift=0.08m, 3 crisp amber chevrons)
      for (const pad of track.boostPads) {
        const s0 = pad.s - pad.length * 0.5;
        addSurfacePatch(s0, pad.length, pad.lateral, pad.halfWidth, [0.14, 0.045, 0.015], 0.18, 0.055, 2);
        for (let c = 0; c < 2; c++) {
          const cs = s0 + 0.5 + c * 2.7;
          const w = pad.halfWidth * 0.82;
          const col = c === 1 ? [1.0, 0.78, 0.22] : [1.0, 0.45, 0.10];
          const pBL = track.surfaceFrameAt(cs, pad.lateral - w, 0.085);
          const pBR = track.surfaceFrameAt(cs, pad.lateral + w, 0.085);
          const pML = track.surfaceFrameAt(cs + 1.1, pad.lateral - w, 0.085);
          const pMR = track.surfaceFrameAt(cs + 1.1, pad.lateral + w, 0.085);
          const pMC = track.surfaceFrameAt(cs + 1.2, pad.lateral, 0.085);
          const pTip = track.surfaceFrameAt(cs + 2.4, pad.lateral, 0.085);
          g.quad(pBL.position, pMC.position, pTip.position, pML.position, col, 1.0, pMC.up);
          g.quad(pMC.position, pBR.position, pMR.position, pTip.position, col, 1.0, pMC.up);
        }
      }

      // 4. Exact NeonValeTrackMeshBuilder.AddEnergyStrips (halfWidth=2.2m, lift=0.06m, glowing emerald repair dashes)
      for (const st of track.energyStrips) {
        const steps = Math.max(8, Math.round(st.length / 8));
        addSurfacePatch(st.sStart, st.length, st.lateral, st.halfWidth, [0.03, 0.22, 0.12], 0.28, 0.055, steps);
        for (let k = 0; k < steps; k += 2) {
          addSurfacePatch(st.sStart + (k / steps) * st.length, (st.length / steps) * 0.58, st.lateral, st.halfWidth * 0.68, [0.25, 1.0, 0.50], 0.92, 0.075, 1);
        }
      }

      // 5. Exact NeonValeTrackMeshBuilder.AddItemPads (compact crisp sky-blue holographic diamond ±2.6m, lift=0.08m — matches poster_atlas!)
      for (const ip of track.itemPads) {
        const halfL = ip.length * 0.5;
        const halfW = ip.halfWidth * 0.86;
        const pB = track.surfaceFrameAt(ip.s - halfL, ip.lateral, 0.085);
        const pF = track.surfaceFrameAt(ip.s + halfL, ip.lateral, 0.085);
        const pL = track.surfaceFrameAt(ip.s, ip.lateral - halfW, 0.085);
        const pR = track.surfaceFrameAt(ip.s, ip.lateral + halfW, 0.085);
        g.quad(pB.position, pR.position, pF.position, pL.position, [0.32, 0.58, 1.0], 0.85, pL.up);

        const pBi = track.surfaceFrameAt(ip.s - halfL * 0.48, ip.lateral, 0.11);
        const pFi = track.surfaceFrameAt(ip.s + halfL * 0.48, ip.lateral, 0.11);
        const pLi = track.surfaceFrameAt(ip.s, ip.lateral - halfW * 0.48, 0.11);
        const pRi = track.surfaceFrameAt(ip.s, ip.lateral + halfW * 0.48, 0.11);
        g.quad(pBi.position, pRi.position, pFi.position, pLi.position, [0.58, 0.88, 1.0], 0.95, pLi.up);
      }

      return g.toData();
    }

    // =========================================================================
    // Rich Procedural Nitelore Scenery (Zero Track Clipping Guaranteed!)
    // =========================================================================
    _buildSceneryMeshes(track) {
      const solid = new GeoBuilder();
      const mist = new GeoBuilder();
      const beams = new GeoBuilder();
      const airTraffic = [];

      const sp = track.spline;
      const frames = sp.frames;
      const theme = track.theme;

      let minX = Infinity, maxX = -Infinity, minY = Infinity, minZ = Infinity, maxZ = -Infinity;
      for (const f of frames) {
        if (f.position.x < minX) minX = f.position.x;
        if (f.position.x > maxX) maxX = f.position.x;
        if (f.position.y < minY) minY = f.position.y;
        if (f.position.z < minZ) minZ = f.position.z;
        if (f.position.z > maxZ) maxZ = f.position.z;
      }
      const floorY = minY - 40.0;
      const cx = (minX + maxX) * 0.5;
      const cz = (minZ + maxZ) * 0.5;
      const reach = Math.max(maxX - minX, maxZ - minZ) * 0.55;
      const span = reach + 620;

      // 1. Deep Atmospheric Valley Floor + Subtle Horizon Grid
      const floorCol = [theme.sky[0] * 0.7 + 0.01, theme.sky[1] * 0.7 + 0.01, theme.sky[2] * 0.7 + 0.025];
      solid.quad(
        { x: cx - span, y: floorY, z: cz - span },
        { x: cx - span, y: floorY, z: cz + span },
        { x: cx + span, y: floorY, z: cz + span },
        { x: cx + span, y: floorY, z: cz - span },
        floorCol,
        0.0,
        { x: 0, y: 1, z: 0 }
      );

      const gridStep = 80.0;
      const lineW = 0.40;
      const gCount = Math.min(24, Math.floor((span * 2) / gridStep));
      const gHalf = (gCount * gridStep) * 0.5;
      for (let i = -Math.floor(gCount / 2); i <= Math.floor(gCount / 2); i++) {
        const off = i * gridStep;
        solid.quad(
          { x: cx - gHalf, y: floorY + 0.2, z: cz + off - lineW },
          { x: cx - gHalf, y: floorY + 0.2, z: cz + off + lineW },
          { x: cx + gHalf, y: floorY + 0.2, z: cz + off + lineW },
          { x: cx + gHalf, y: floorY + 0.2, z: cz + off - lineW },
          theme.grid,
          0.32,
          { x: 0, y: 1, z: 0 }
        );
        solid.quad(
          { x: cx + off - lineW, y: floorY + 0.2, z: cz - gHalf },
          { x: cx + off - lineW, y: floorY + 0.2, z: cz + gHalf },
          { x: cx + off + lineW, y: floorY + 0.2, z: cz + gHalf },
          { x: cx + off + lineW, y: floorY + 0.2, z: cz - gHalf },
          theme.grid,
          0.32,
          { x: 0, y: 1, z: 0 }
        );
      }

      let hash = 13371337;
      for (let i = 0; i < track.def.id.length; i++) hash = Math.imul(hash ^ track.def.id.charCodeAt(i), 2654435761);
      const rand = GameMath.mulberry32(hash);

      // Strict own-radius clearance check against ALL spline points -> ZERO mountain/tower track clipping!
      const clearOfTrack = (x, z, ownRadius) => {
        const minClear = track.halfWidth + ownRadius + 24.0;
        const minClearSq = minClear * minClear;
        for (let j = 0; j < frames.length; j += 3) {
          const p = frames[j].position;
          const dx = p.x - x;
          const dz = p.z - z;
          if (dx * dx + dz * dz < minClearSq) return false;
        }
        return true;
      };

      const style = theme.style;
      const towerStep = Math.max(7, Math.floor(frames.length / 72));
      for (let i = 0; i < frames.length; i += towerStep) {
        const f = frames[i];
        let rx = f.right.x;
        let rz = f.right.z;
        const rLen = Math.hypot(rx, rz);
        if (rLen < 0.2) continue;
        rx /= rLen;
        rz /= rLen;

        for (const side of [-1, 1]) {
          if (style === 'city') {
            const w1 = 9 + rand() * 14;
            const d1 = 9 + rand() * 14;
            const ownRad = Math.hypot(w1, d1);
            const dist = track.halfWidth + ownRad + 34 + rand() * 145;
            const bx = f.position.x + rx * side * dist;
            const bz = f.position.z + rz * side * dist;
            if (!clearOfTrack(bx, bz, ownRad)) continue;

            const h1 = 55 + rand() * 135;
            const trimPick = rand() > 0.5 ? theme.winA : theme.winB;
            solid.towerBox(bx, floorY, floorY + h1, bz, w1, d1, theme.towerDark, trimPick);

            if (rand() > 0.35) {
              const h2 = h1 + 25 + rand() * 55;
              solid.towerBox(bx, floorY + h1, floorY + h2, bz, w1 * 0.65, d1 * 0.65, theme.towerDark, rand() > 0.5 ? theme.winC : trimPick);
              if (rand() > 0.5) {
                solid.box(bx, floorY + h2 + 14, bz, 0.5, 14, 0.5, [0.10, 0.12, 0.20], 0.0);
                solid.box(bx, floorY + h2 + 29, bz, 1.0, 1.0, 1.0, rand() > 0.4 ? [1.0, 0.24, 0.24] : theme.winA, 1.0);
              }
            }
          } else if (style === 'atlas') {
            const rBase = 28 + rand() * 44;
            const dist = track.halfWidth + rBase + 32 + rand() * 130;
            const bx = f.position.x + rx * side * dist;
            const bz = f.position.z + rz * side * dist;
            if (!clearOfTrack(bx, bz, rBase)) continue;

            const peakH = 50 + rand() * 88;
            const peak = { x: bx, y: floorY + peakH, z: bz };
            const sides = 6;
            const mCol = [theme.mountain[0] * (0.85 + rand() * 0.3), theme.mountain[1] * (0.85 + rand() * 0.3), theme.mountain[2] * (0.85 + rand() * 0.3)];
            for (let s = 0; s < sides; s++) {
              const a0 = (s / sides) * Math.PI * 2;
              const a1 = ((s + 1) / sides) * Math.PI * 2;
              solid.tri(
                { x: bx + Math.cos(a0) * rBase, y: floorY, z: bz + Math.sin(a0) * rBase },
                { x: bx + Math.cos(a1) * rBase, y: floorY, z: bz + Math.sin(a1) * rBase },
                peak,
                mCol,
                0.0
              );
            }
            if (rand() > 0.72) {
              solid.towerBox(bx, floorY + peakH * 0.4, floorY + peakH + 32, bz, 9, 9, theme.towerDark, theme.winB);
            }
          } else {
            const rBase = 18 + rand() * 30;
            const dist = track.halfWidth + rBase + 32 + rand() * 135;
            const bx = f.position.x + rx * side * dist;
            const bz = f.position.z + rz * side * dist;
            if (!clearOfTrack(bx, bz, rBase)) continue;

            const peakH = 55 + rand() * 105;
            const leanX = (rand() - 0.5) * 12;
            const leanZ = (rand() - 0.5) * 12;
            const peak = { x: bx + leanX, y: floorY + peakH, z: bz + leanZ };
            const sides = 5;
            const col = [theme.mountain[0] * (0.8 + rand() * 0.4), theme.mountain[1] * (0.8 + rand() * 0.4), theme.mountain[2] * (0.8 + rand() * 0.4)];
            for (let s = 0; s < sides; s++) {
              const a0 = (s / sides) * Math.PI * 2;
              const a1 = ((s + 1) / sides) * Math.PI * 2;
              solid.tri(
                { x: bx + Math.cos(a0) * rBase, y: floorY, z: bz + Math.sin(a0) * rBase },
                { x: bx + Math.cos(a1) * rBase, y: floorY, z: bz + Math.sin(a1) * rBase },
                peak,
                col,
                0.0
              );
            }
            solid.box(peak.x, peak.y + 1.0, peak.z, 1.0, 1.6, 1.0, theme.winA, 0.90);
          }
        }
      }

      // 3. Layered Soft Low-Poly Twilight Mountain Ring Around Distant Horizon
      const mLayers = [
        { rad: reach + 360, count: 34, baseH: 95, varH: 95, col: theme.mountain },
        { rad: reach + 540, count: 40, baseH: 155, varH: 130, col: [theme.mountain[0] * 0.85, theme.mountain[1] * 0.85, theme.mountain[2] * 1.1] },
      ];
      for (const layer of mLayers) {
        for (let i = 0; i < layer.count; i++) {
          const a0 = (i / layer.count) * Math.PI * 2;
          const a1 = ((i + 1) / layer.count) * Math.PI * 2;
          const am = (a0 + a1) * 0.5;
          const mh = layer.baseH + rand() * layer.varH;
          const p0 = { x: cx + Math.cos(a0) * layer.rad, y: floorY, z: cz + Math.sin(a0) * layer.rad };
          const p1 = { x: cx + Math.cos(a1) * layer.rad, y: floorY, z: cz + Math.sin(a1) * layer.rad };
          const pm = { x: cx + Math.cos(am) * (layer.rad - 45), y: floorY + mh, z: cz + Math.sin(am) * (layer.rad - 45) };
          solid.tri(p0, pm, p1, layer.col, 0.0);
        }
      }

      // 4. Translucent Volumetric Valley Cloud / Mist Layers
      const mistHeights = [floorY + 14, floorY + 25];
      for (let m = 0; m < mistHeights.length; m++) {
        const my = mistHeights[m];
        const mSpan = span * (0.95 - m * 0.15);
        mist.quad(
          { x: cx - mSpan, y: my, z: cz - mSpan },
          { x: cx - mSpan, y: my, z: cz + mSpan },
          { x: cx + mSpan, y: my, z: cz + mSpan },
          { x: cx + mSpan, y: my, z: cz - mSpan },
          theme.mist,
          0.35,
          { x: 0, y: 1, z: 0 }
        );
      }

      // 5. Tall Translucent Vertical Neon Sky Beacon Shafts
      const beamCount = style === 'city' ? 6 : 3;
      for (let b = 0; b < beamCount; b++) {
        const ang = (b / beamCount) * Math.PI * 2 + rand() * 0.4;
        const dist = reach * 0.65 + 95 + rand() * 160;
        const bx = cx + Math.cos(ang) * dist;
        const bz = cz + Math.sin(ang) * dist;
        if (!clearOfTrack(bx, bz, 35)) continue;
        const col = b % 2 === 0 ? theme.winA : theme.winB;
        const bw = 2.2;
        const bh = 420;
        beams.quad(
          { x: bx - bw, y: floorY, z: bz },
          { x: bx + bw, y: floorY, z: bz },
          { x: bx + bw * 0.4, y: floorY + bh, z: bz },
          { x: bx - bw * 0.4, y: floorY + bh, z: bz },
          col,
          1.0
        );
        beams.quad(
          { x: bx, y: floorY, z: bz - bw },
          { x: bx, y: floorY, z: bz + bw },
          { x: bx, y: floorY + bh, z: bz + bw * 0.4 },
          { x: bx, y: floorY + bh, z: bz - bw * 0.4 },
          col,
          1.0
        );
      }

      // 6. Elevated Flying Neon Sky-Traffic Lanes (CityAirLane)
      const trafficCount = style === 'city' ? 22 : 10;
      for (let i = 0; i < trafficCount; i++) {
        const ang = rand() * Math.PI * 2;
        const rad = reach * (0.45 + rand() * 0.75);
        airTraffic.push({
          cx,
          cz,
          rad,
          angle: ang,
          angSpeed: (rand() > 0.5 ? 1 : -1) * (0.045 + rand() * 0.05),
          y: minY + 46 + rand() * 75,
          color: i % 3 === 0 ? theme.winA : i % 3 === 1 ? theme.winB : theme.winC,
        });
      }

      return { solid: solid.toData(), mist: mist.toData(), beams: beams.toData(), airTraffic };
    }

    // =========================================================================
    // Low-Level WebGL Pass & Draw Helpers
    // =========================================================================
    _drawSky(theme, camFwd, time) {
      const gl = this.gl;
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.disable(gl.BLEND);
      gl.useProgram(this.skyProg);

      const yaw = Math.atan2(camFwd.x, camFwd.z) / (Math.PI * 2);
      const pitch = GameMath.clamp(camFwd.y, -0.7, 0.7);
      const u = (n) => gl.getUniformLocation(this.skyProg, n);
      gl.uniform3fv(u('uSkyTop'), theme.sky);
      gl.uniform3fv(u('uHorizon'), theme.horizon);
      gl.uniform3fv(u('uMist'), theme.mist);
      gl.uniform1f(u('uYaw'), yaw);
      gl.uniform1f(u('uPitch'), pitch);
      gl.uniform1f(u('uTime'), time);

      const loc = gl.getAttribLocation(this.skyProg, 'aPos');
      gl.bindBuffer(gl.ARRAY_BUFFER, this.fsQuadBuf);
      gl.enableVertexAttribArray(loc);
      gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
      gl.disableVertexAttribArray(loc);

      gl.depthMask(true);
      gl.enable(gl.DEPTH_TEST);
    }

    _beginScenePass(vp, theme, camPos) {
      const gl = this.gl;
      gl.useProgram(this.sceneProg);
      const p = this.sceneProg;
      this._u = {
        mvp: gl.getUniformLocation(p, 'uMVP'),
        model: gl.getUniformLocation(p, 'uModel'),
        camPos: gl.getUniformLocation(p, 'uCamPos'),
        lightDir: gl.getUniformLocation(p, 'uLightDir'),
        fogCol: gl.getUniformLocation(p, 'uFogColor'),
        fogStart: gl.getUniformLocation(p, 'uFogStart'),
        fogEnd: gl.getUniformLocation(p, 'uFogEnd'),
        tint: gl.getUniformLocation(p, 'uTint'),
        alpha: gl.getUniformLocation(p, 'uAlpha'),
        emiBoost: gl.getUniformLocation(p, 'uEmiBoost'),
        winA: gl.getUniformLocation(p, 'uWinA'),
        winB: gl.getUniformLocation(p, 'uWinB'),
        winC: gl.getUniformLocation(p, 'uWinC'),
        aPos: gl.getAttribLocation(p, 'aPos'),
        aNorm: gl.getAttribLocation(p, 'aNorm'),
        aCol: gl.getAttribLocation(p, 'aCol'),
        aEmi: gl.getAttribLocation(p, 'aEmi'),
      };
      this._vp = vp;
      gl.uniform3f(this._u.camPos, camPos.x, camPos.y, camPos.z);
      gl.uniform3f(this._u.lightDir, 0.35, 0.85, 0.38);
      gl.uniform3fv(this._u.fogCol, theme.fog);
      gl.uniform1f(this._u.fogStart, VisualConstants.FOG_START);
      gl.uniform1f(this._u.fogEnd, VisualConstants.FOG_END_BASE);
      gl.uniform3fv(this._u.winA, theme.winA);
      gl.uniform3fv(this._u.winB, theme.winB);
      gl.uniform3fv(this._u.winC, theme.winC);
      gl.uniform3f(this._u.tint, 1, 1, 1);
      gl.uniform1f(this._u.alpha, 1.0);
      gl.uniform1f(this._u.emiBoost, 0.0);
    }

    _drawMesh(gpu, modelMat, tint = null, alpha = 1.0, emiBoost = 0.0) {
      if (!gpu || gpu.count === 0) return;
      const gl = this.gl;
      const u = this._u;
      const mvp = modelMat ? Mat4.multiply(this._vp, modelMat) : this._vp;
      gl.uniformMatrix4fv(u.mvp, false, mvp);
      gl.uniformMatrix4fv(u.model, false, modelMat || Mat4.identity());
      if (tint) gl.uniform3fv(u.tint, tint);
      else gl.uniform3f(u.tint, 1, 1, 1);
      gl.uniform1f(u.alpha, alpha);
      gl.uniform1f(u.emiBoost, emiBoost);

      gl.bindBuffer(gl.ARRAY_BUFFER, gpu.pos);
      gl.enableVertexAttribArray(u.aPos);
      gl.vertexAttribPointer(u.aPos, 3, gl.FLOAT, false, 0, 0);

      gl.bindBuffer(gl.ARRAY_BUFFER, gpu.nrm);
      gl.enableVertexAttribArray(u.aNorm);
      gl.vertexAttribPointer(u.aNorm, 3, gl.FLOAT, false, 0, 0);

      gl.bindBuffer(gl.ARRAY_BUFFER, gpu.col);
      gl.enableVertexAttribArray(u.aCol);
      gl.vertexAttribPointer(u.aCol, 3, gl.FLOAT, false, 0, 0);

      gl.bindBuffer(gl.ARRAY_BUFFER, gpu.emi);
      gl.enableVertexAttribArray(u.aEmi);
      gl.vertexAttribPointer(u.aEmi, 1, gl.FLOAT, false, 0, 0);

      gl.drawArrays(gl.TRIANGLES, 0, gpu.count);
    }

    // Draw soft radial neon underglow decal hugging the road surface directly under a ship!
    _drawUnderglow(vp, right, up, forward, pos, rx, rz, color, intensity) {
      const gl = this.gl;
      gl.useProgram(this.glowProg);
      gl.enable(gl.BLEND);
      gl.blendFuncSeparate(gl.ONE, gl.ONE, gl.ONE, gl.ONE);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);

      const model = Mat4.basis(Vec3.scale(right, -rx), up, Vec3.scale(forward, rz), pos, 1.0);
      const mvp = Mat4.multiply(vp, model);
      gl.uniformMatrix4fv(gl.getUniformLocation(this.glowProg, 'uMVP'), false, mvp);
      gl.uniform3fv(gl.getUniformLocation(this.glowProg, 'uColor'), color);
      gl.uniform1f(gl.getUniformLocation(this.glowProg, 'uIntensity'), intensity);

      const aPos = gl.getAttribLocation(this.glowProg, 'aPos');
      const aUv = gl.getAttribLocation(this.glowProg, 'aUv');
      gl.bindBuffer(gl.ARRAY_BUFFER, this.glowQuadBuf);
      gl.enableVertexAttribArray(aPos);
      gl.vertexAttribPointer(aPos, 3, gl.FLOAT, false, 20, 0);
      gl.enableVertexAttribArray(aUv);
      gl.vertexAttribPointer(aUv, 2, gl.FLOAT, false, 20, 12);

      gl.drawArrays(gl.TRIANGLES, 0, 6);

      gl.disableVertexAttribArray(aPos);
      gl.disableVertexAttribArray(aUv);
      gl.enable(gl.CULL_FACE);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
    }

    _drawDynamic(data, alpha = 0.72, additive = true) {
      if (!data || data.vertexCount === 0) return;
      const gl = this.gl;
      const u = this._u;
      gl.enable(gl.BLEND);
      if (additive) gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE, gl.ONE, gl.ONE);
      else gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, gl.ONE);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);

      gl.uniformMatrix4fv(u.mvp, false, this._vp);
      gl.uniformMatrix4fv(u.model, false, Mat4.identity());
      gl.uniform3f(u.tint, 1, 1, 1);
      gl.uniform1f(u.alpha, alpha);
      gl.uniform1f(u.emiBoost, 0.30);

      const bind = (buf, arr, loc, sz) => {
        gl.bindBuffer(gl.ARRAY_BUFFER, buf);
        gl.bufferData(gl.ARRAY_BUFFER, arr, gl.STREAM_DRAW);
        gl.enableVertexAttribArray(loc);
        gl.vertexAttribPointer(loc, sz, gl.FLOAT, false, 0, 0);
      };
      bind(this.dynBuf.pos, data.positions, u.aPos, 3);
      bind(this.dynBuf.nrm, data.normals, u.aNorm, 3);
      bind(this.dynBuf.col, data.colors, u.aCol, 3);
      bind(this.dynBuf.emi, data.emissive, u.aEmi, 1);

      gl.drawArrays(gl.TRIANGLES, 0, data.vertexCount);

      gl.enable(gl.CULL_FACE);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
    }

    // =========================================================================
    // Multi-Pass Two-Tier Gaussian HDR Bloom Post-Processing Pipeline!
    // =========================================================================
    _runBloomPostProcess(boostIntensity = 0.0, bloomStrength = 1.15) {
      const gl = this.gl;
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.disable(gl.BLEND);
      gl.disable(gl.CULL_FACE);

      const drawFs = (prog) => {
        const loc = gl.getAttribLocation(prog, 'aPos');
        gl.bindBuffer(gl.ARRAY_BUFFER, this.fsQuadBuf);
        gl.enableVertexAttribArray(loc);
        gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        gl.disableVertexAttribArray(loc);
      };

      const blurPass = (src, dst, dx, dy) => {
        gl.bindFramebuffer(gl.FRAMEBUFFER, dst.fbo);
        gl.viewport(0, 0, dst.w, dst.h);
        gl.useProgram(this.blurProg);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, src.tex);
        gl.uniform1i(gl.getUniformLocation(this.blurProg, 'uTex'), 0);
        gl.uniform2f(gl.getUniformLocation(this.blurProg, 'uDir'), dx / dst.w, dy / dst.h);
        drawFs(this.blurProg);
      };

      // 1. Extract bright bloom mask into tight bloom buffer (W/3 x H/3)
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.bloomA.fbo);
      gl.viewport(0, 0, this.bloomA.w, this.bloomA.h);
      gl.useProgram(this.extractProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.sceneFbo.tex);
      gl.uniform1i(gl.getUniformLocation(this.extractProg, 'uScene'), 0);
      drawFs(this.extractProg);

      // 2. Tight crisp neon halo blur (H + V)
      blurPass(this.bloomA, this.bloomB, 1.35, 0.0);
      blurPass(this.bloomB, this.bloomA, 0.0, 1.35);

      // 3. Downsample & Wide atmospheric neon aura blur (W/7 x H/7, 2 iterations!)
      blurPass(this.bloomA, this.bloomWideA, 1.5, 0.0);
      blurPass(this.bloomWideA, this.bloomWideB, 0.0, 1.5);
      blurPass(this.bloomWideB, this.bloomWideA, 2.2, 0.0);
      blurPass(this.bloomWideA, this.bloomWideB, 0.0, 2.2);

      // 4. Final Filmic Composite onto Screen Backbuffer
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, this.canvas.width, this.canvas.height);
      gl.useProgram(this.compositeProg);

      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.sceneFbo.tex);
      gl.uniform1i(gl.getUniformLocation(this.compositeProg, 'uScene'), 0);

      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, this.bloomA.tex);
      gl.uniform1i(gl.getUniformLocation(this.compositeProg, 'uBloomTight'), 1);

      gl.activeTexture(gl.TEXTURE2);
      gl.bindTexture(gl.TEXTURE_2D, this.bloomWideB.tex);
      gl.uniform1i(gl.getUniformLocation(this.compositeProg, 'uBloomWide'), 2);

      gl.uniform1f(gl.getUniformLocation(this.compositeProg, 'uBloomStrength'), bloomStrength);
      gl.uniform1f(gl.getUniformLocation(this.compositeProg, 'uBoost'), boostIntensity);
      drawFs(this.compositeProg);

      gl.enable(gl.CULL_FACE);
      gl.depthMask(true);
      gl.enable(gl.DEPTH_TEST);
    }

    // =========================================================================
    // Camera Update (Exact IosBaselineVisuals Chase / Tight / Cockpit / Attract)
    // =========================================================================
    updateRaceCamera(focusShip, track, dt, isAttract, time) {
      if (!focusShip) return;
      const f = track.spline.frameAt(focusShip.s);
      const speedNorm = GameMath.clamp(focusShip.speed / Math.max(10, focusShip.cruiseSpeed), 0, 1.45);
      const boostNorm = focusShip.boostIntensity || 0;

      if (!this.camInit) {
        this.camLatSmooth = focusShip.lateral;
        this.camHeightSmooth = focusShip.height;
        this.camDistSmooth = VisualConstants.CAMERA_BASE_DIST;
        this.camUp = Vec3.clone(f.up);
        this.camFov = VisualConstants.CAMERA_BASE_FOV;
        this.camInit = true;
      }

      if (isAttract) {
        const orbitAng = time * 0.28;
        const dist = 13.5 + Math.sin(time * 0.55) * 2.2;
        const sideOff = Math.sin(orbitAng) * 6.5;
        const upOff = 4.2 + Math.cos(time * 0.45) * 0.9;
        this.camHeightSmooth = GameMath.lerp(this.camHeightSmooth, focusShip.height * 0.65, GameMath.damp(7.0, dt));
        const camS = focusShip.s - dist;
        const fBack = track.spline.frameAt(camS);
        this.camPos = track.spline.roadPosition(camS, focusShip.lateral * 0.5 + sideOff, VisualConstants.HOVER_HEIGHT + this.camHeightSmooth + upOff);
        this.camLook = Vec3.addScaled(focusShip.worldPos, f.forward, 14.0);
        this.camUp = Vec3.normalize(Vec3.lerp(this.camUp, fBack.up, GameMath.damp(5.0, dt)));
        this.camFov = GameMath.lerp(this.camFov, 64.0 + speedNorm * 14.0, GameMath.damp(6.0, dt));
        return;
      }

      if (this.cameraMode === CameraViewMode.Cockpit) {
        this.camPos = Vec3.addScaled(Vec3.addScaled(focusShip.worldPos, focusShip.worldForward, 1.1), focusShip.worldUp, 1.3);
        this.camLook = Vec3.addScaled(focusShip.worldPos, f.forward, 42.0);
        this.camUp = Vec3.normalize(Vec3.lerp(this.camUp, f.up, GameMath.damp(12.0, dt)));
        this.camFov = GameMath.lerp(this.camFov, VisualConstants.CAMERA_BASE_FOV + 6.0 + speedNorm * 26.0 + boostNorm * 6.0, GameMath.damp(7.0, dt));
        return;
      }

      const tight = this.cameraMode === CameraViewMode.Tight;
      const targetDist = (tight ? 7.2 : VisualConstants.CAMERA_BASE_DIST + 0.8) + speedNorm * VisualConstants.CAMERA_SPEED_DIST + boostNorm * 1.5;
      const camH = tight ? 2.45 : VisualConstants.CAMERA_HEIGHT + 0.65;
      const lookAhead = tight ? 20.0 : VisualConstants.CAMERA_LOOK_AHEAD + 6.0;

      this.camDistSmooth = GameMath.lerp(this.camDistSmooth, targetDist, GameMath.damp(7.0, dt));
      this.camLatSmooth = GameMath.lerp(this.camLatSmooth, focusShip.lateral - focusShip.steerSmoothed * 0.55, GameMath.damp(9.0, dt));
      this.camHeightSmooth = GameMath.lerp(this.camHeightSmooth, focusShip.height * 0.72, GameMath.damp(8.0, dt));
      const camLatClamped = GameMath.clamp(this.camLatSmooth, -(track.halfWidth - 1.2), track.halfWidth - 1.2);
      const camS = focusShip.s - this.camDistSmooth;
      const lookS = focusShip.s + lookAhead;
      const curlFocus = track.curlAt ? track.curlAt(focusShip.s) : 0;

      if (curlFocus > 0.002 && track.surfaceFrameAt) {
        const sfCam = track.surfaceFrameAt(camS, camLatClamped * 0.65, VisualConstants.HOVER_HEIGHT + camH);
        const sfLook = track.surfaceFrameAt(lookS, focusShip.lateral * 0.45, VisualConstants.HOVER_HEIGHT + VisualConstants.CAMERA_LOOK_HEIGHT);
        const sfFocus = track.surfaceFrameAt(focusShip.s, focusShip.lateral * 0.5, 0);
        this.camUp = Vec3.normalize(Vec3.lerp(this.camUp, sfFocus.up, GameMath.damp(VisualConstants.CAMERA_DAMP_RATE, dt)));
        this.camPos = sfCam.position;
        this.camLook = sfLook.position;
      } else {
        const fCam = track.spline.frameAt(camS);
        const camDeckLift = track.maxRampLift ? track.maxRampLift(camS) : 0;
        this.camUp = Vec3.normalize(Vec3.lerp(this.camUp, f.up, GameMath.damp(VisualConstants.CAMERA_DAMP_RATE, dt)));
        this.camPos = {
          x: fCam.position.x + fCam.right.x * camLatClamped + fCam.up.x * (VisualConstants.HOVER_HEIGHT + Math.max(camDeckLift, this.camHeightSmooth) + camH),
          y: fCam.position.y + fCam.right.y * camLatClamped + fCam.up.y * (VisualConstants.HOVER_HEIGHT + Math.max(camDeckLift, this.camHeightSmooth) + camH),
          z: fCam.position.z + fCam.right.z * camLatClamped + fCam.up.z * (VisualConstants.HOVER_HEIGHT + Math.max(camDeckLift, this.camHeightSmooth) + camH),
        };

        const fLook = track.spline.frameAt(lookS);
        const lookDeckLift = track.maxRampLift ? track.maxRampLift(lookS) : 0;
        this.camLook = {
          x: fLook.position.x + fLook.right.x * (focusShip.lateral * 0.65) + fLook.up.x * (VisualConstants.HOVER_HEIGHT + Math.max(lookDeckLift, focusShip.height * 0.5) + VisualConstants.CAMERA_LOOK_HEIGHT),
          y: fLook.position.y + fLook.right.y * (focusShip.lateral * 0.65) + fLook.up.y * (VisualConstants.HOVER_HEIGHT + Math.max(lookDeckLift, focusShip.height * 0.5) + VisualConstants.CAMERA_LOOK_HEIGHT),
          z: fLook.position.z + fLook.right.z * (focusShip.lateral * 0.65) + fLook.up.z * (VisualConstants.HOVER_HEIGHT + Math.max(lookDeckLift, focusShip.height * 0.5) + VisualConstants.CAMERA_LOOK_HEIGHT),
        };
      }

      const targetFov =
        VisualConstants.CAMERA_BASE_FOV +
        speedNorm * VisualConstants.CAMERA_SPEED_FOV +
        boostNorm * VisualConstants.CAMERA_FLARE_FOV +
        (focusShip.airborne ? VisualConstants.CAMERA_AIRBORNE_FOV : 0);
      this.camFov = GameMath.lerp(this.camFov, targetFov, GameMath.damp(7.0, dt));

      if (this.shakeTime > 0) {
        this.shakeTime = Math.max(0, this.shakeTime - dt);
        const m = this.shakeMag * (this.shakeTime / 0.25);
        this.camPos = {
          x: this.camPos.x + (Math.random() - 0.5) * m,
          y: this.camPos.y + (Math.random() - 0.5) * m,
          z: this.camPos.z + (Math.random() - 0.5) * m,
        };
      }
    }

    // =========================================================================
    // Main Frame Render (Scene FBO -> Two-Tier Gaussian Bloom -> Composite)
    // =========================================================================
    renderRace(track, ships, combat, focusShip, ghostPos, time, dt, isAttract = false) {
      if (!this.ready) return;
      this.resize();
      this.loadTrack(track);
      this.updateRaceCamera(focusShip, track, dt, isAttract, time);

      const gl = this.gl;
      const aspect = this.canvas.width / Math.max(1, this.canvas.height);
      const proj = Mat4.perspective(this.camFov, aspect, VisualConstants.CAMERA_NEAR, VisualConstants.CAMERA_FAR);
      const view = Mat4.lookAt(this.camPos, this.camLook, this.camUp);
      const vp = Mat4.multiply(proj, view);
      const camFwd = Vec3.normalize(Vec3.sub(this.camLook, this.camPos));

      // Bind full-resolution Scene FBO (RGB = color, Alpha = HDR Bloom Mask!)
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.sceneFbo.fbo);
      gl.viewport(0, 0, this.sceneFbo.w, this.sceneFbo.h);
      gl.clearColor(track.theme.sky[0], track.theme.sky[1], track.theme.sky[2], 0.0);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

      // 1. Velvety Twilight Sky & Pinpoint Starfield
      this._drawSky(track.theme, camFwd, time);

      // 2. Solid Static Scenery (Window-Grid Towers + Mountain Rings) & Glossy Ribbed Track
      this._beginScenePass(vp, track.theme, this.camPos);
      this._drawMesh(this.sceneryGpu, null);
      this._drawMesh(this.trackGpu, null);

      // 3. Animated Distant Flying Sky-Traffic (CityAirLane)
      for (let i = 0; i < this.airTraffic.length; i++) {
        const car = this.airTraffic[i];
        const a = car.angle + time * car.angSpeed;
        const pos = { x: car.cx + Math.cos(a) * car.rad, y: car.y, z: car.cz + Math.sin(a) * car.rad };
        const dir = car.angSpeed > 0 ? 1 : -1;
        const fwd = { x: -Math.sin(a) * dir, y: 0, z: Math.cos(a) * dir };
        const right = { x: Math.cos(a) * dir, y: 0, z: Math.sin(a) * dir };
        const model = Mat4.basis(Vec3.scale(right, -1), { x: 0, y: 1, z: 0 }, fwd, pos, 1.0);
        this._drawMesh(this.propGpu.trafficCar, model, car.color, 1.0, 0.35);
      }

      // 4. Collectible Golden Synth Credits
      for (let i = 0; i < track.coins.length; i++) {
        const c = track.coins[i];
        if (c.collected) continue;
        const pos = track.spline.roadPosition(c.s, c.lateral, 1.7 + Math.sin(time * 4.0 + i) * 0.28);
        if (Vec3.dist(pos, this.camPos) > 480) continue;
        const ang = time * 3.2 + i * 0.7;
        const model = Mat4.basis({ x: -Math.cos(ang), y: 0, z: -Math.sin(ang) }, { x: 0, y: 1, z: 0 }, { x: -Math.sin(ang), y: 0, z: Math.cos(ang) }, pos, 1.0);
        this._drawMesh(this.propGpu.coin, model, null, 1.0, 0.2);
      }

      // 5. Combat Hazards & Projectiles
      for (const oil of combat.oils) {
        const f = track.spline.frameAt(oil.s);
        this._drawMesh(this.propGpu.oil, Mat4.basis(Vec3.scale(f.right, -1), f.up, f.forward, oil.worldPos, 1.0));
      }
      for (const mine of combat.mines) {
        const pulse = 1.0 + Math.sin(time * 12.0 + mine.id) * 0.14;
        this._drawMesh(this.propGpu.mine, Mat4.basis({ x: 1, y: 0, z: 0 }, { x: 0, y: 1, z: 0 }, { x: 0, y: 0, z: 1 }, mine.worldPos, pulse), null, 1.0, 0.4);
      }
      for (const m of combat.missiles) {
        const f = track.spline.frameAt(m.s);
        this._drawMesh(this.propGpu.missile, Mat4.basis(Vec3.scale(f.right, -1), f.up, f.forward, m.worldPos, 1.0), null, 1.0, 0.6);
      }
      for (const b of combat.bolts) {
        const f = track.spline.frameAt(b.s);
        this._drawMesh(this.propGpu.bolt, Mat4.basis(Vec3.scale(f.right, -1), f.up, f.forward, b.worldPos, 1.0), null, 1.0, 0.7);
      }

      // 6. All Stealth-Neon Hovercraft Ships + Tight Glowing Thruster Jets (NO giant orange cones!)
      for (const ship of ships) {
        if (ship.wreckTimer > 0 || ship.eliminated) continue;
        if (!isAttract && ship === focusShip && this.cameraMode === CameraViewMode.Cockpit) continue;

        const gpu = this.getShipGpu(ship.spec, ship.livery);
        const negRight = Vec3.scale(ship.worldRight, -1);
        const model = Mat4.basis(negRight, ship.worldUp, ship.worldForward, ship.worldPos, 1.0);
        const tint = ship.hitFlashTimer > 0 ? [1.8, 0.4, 0.4] : null;
        this._drawMesh(gpu, model, tint, 1.0, 0.15 + ship.boostIntensity * 0.35);

        // Sleek, tight twin plasma thruster jets scaling cleanly with throttle & boost
        const speedNorm = GameMath.clamp(ship.speed / Math.max(10, ship.cruiseSpeed), 0.15, 1.5);
        const jetLen = 0.45 + speedNorm * 0.40 + ship.boostIntensity * 1.15 + Math.sin(time * 52.0 + ship.hoverPhase) * 0.08;
        const exX = ship.spec.variant === 'Fortress' ? 0.90 : ship.spec.variant === 'Needle' ? 0.38 : 0.52;
        const tailBase = Vec3.addScaled(ship.worldPos, ship.worldForward, -2.18);
        for (const sx of [-1, 1]) {
          const fp = Vec3.addScaled(tailBase, ship.worldRight, sx * exX);
          const fModel = Mat4.basis(
            Vec3.scale(negRight, 0.85 + ship.boostIntensity * 0.25),
            Vec3.scale(ship.worldUp, 0.85 + ship.boostIntensity * 0.25),
            Vec3.scale(ship.worldForward, jetLen),
            fp,
            1.0
          );
          this._drawMesh(this.propGpu.jet, fModel, ship.livery.exhaust, 1.0, 0.6);
          this._drawMesh(this.propGpu.jetCore, fModel, null, 1.0, 0.85);
        }
      }

      // 7. Signature Nitelore Soft Neon Underglow Pools on the Jet-Black Road Beneath Every Ship!
      //    Maps onto CurlSurface half-pipes & JumpGap ramps, and skips when flying over open JumpGap void!
      for (const ship of ships) {
        if (ship.wreckTimer > 0 || ship.eliminated) continue;
        if (!isAttract && ship === focusShip && this.cameraMode === CameraViewMode.Cockpit) continue;
        if (track.containsGap && track.containsGap(ship.s)) continue;
        const sf = track.surfaceFrameAt ? track.surfaceFrameAt(ship.s, ship.lateral, 0.09) : { ...track.spline.frameAt(ship.s), position: track.spline.roadPosition(ship.s, ship.lateral, 0.09) };
        const heightFade = Math.max(0.15, 1.0 - ship.height * 0.12);
        const glowCol = ship.boostIntensity > 0.4 ? ship.livery.exhaust : ship.livery.trim;
        this._drawUnderglow(vp, sf.right, sf.up, sf.forward, sf.position, 4.2, 5.4, glowCol, 0.68 * heightFade);
      }

      // 8. Translucent Atmosphere Passes (Animated FinishScanBar, Valley Mist, Vertical Sky Beams, Trails, Shields, Sparks)
      this._beginScenePass(vp, track.theme, this.camPos);

      // Animated NeonValeTrackMeshData.FinishScanBar sweeping smoothly up/down inside Start/Finish gate!
      const fStart = track.spline.frameAt(0);
      if (Vec3.dist(fStart.position, this.camPos) < 420) {
        const hw = track.halfWidth;
        const gatePt = (lat, h) => ({
          x: fStart.position.x + fStart.right.x * lat + fStart.up.x * h,
          y: fStart.position.y + fStart.right.y * lat + fStart.up.y * h,
          z: fStart.position.z + fStart.right.z * lat + fStart.up.z * h,
        });
        // Subtle holographic finish gate veil
        const veil = new GeoBuilder();
        veil.quad(gatePt(-hw, 0.2), gatePt(hw, 0.2), gatePt(hw, 7.1), gatePt(-hw, 7.1), [0.22, 0.78, 1.0], 0.45);
        this._drawDynamic(veil.toData(), 0.14, true);

        // Sweeping glowing cyan-white laser FinishScanBar
        const scanH = 0.7 + (0.5 + 0.5 * Math.sin(time * 2.6)) * 6.0;
        const sb = new GeoBuilder();
        sb.quad(gatePt(-hw, scanH), gatePt(hw, scanH), gatePt(hw, scanH + 0.28), gatePt(-hw, scanH + 0.28), [0.65, 0.98, 1.0], 1.0);
        this._drawDynamic(sb.toData(), 0.92, true);
      }

      // Soft valley cloud mist blanket
      gl.enable(gl.BLEND);
      gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, gl.ONE);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);
      this._drawMesh(this.mistGpu, null, null, 0.26, 0.0);

      // Vertical neon sky searchlight shafts (additive + subtle bloom!)
      gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE, gl.ONE, gl.ONE);
      this._drawMesh(this.skyBeamsGpu, null, null, 0.20, 0.35);
      gl.enable(gl.CULL_FACE);
      gl.depthMask(true);
      gl.disable(gl.BLEND);

      // Ultra-delicate neon wingtip ribbons
      this._renderWingtipTrails(ships);

      // Time Attack Ghost Ship Hologram
      if (ghostPos && focusShip) {
        gl.enable(gl.BLEND);
        gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE, gl.ONE, gl.ONE);
        gl.depthMask(false);
        const f = track.spline.frameAt(ghostPos.s);
        const p = track.spline.roadPosition(ghostPos.s, ghostPos.lateral, VisualConstants.HOVER_HEIGHT + 0.1);
        const gpu = this.getShipGpu(focusShip.spec, focusShip.livery);
        this._drawMesh(gpu, Mat4.basis(Vec3.scale(f.right, -1), f.up, f.forward, p, 1.0), [0.35, 0.95, 1.0], 0.36, 0.8);
        gl.depthMask(true);
        gl.disable(gl.BLEND);
      }

      // Active Emerald Energy Shield Domes
      gl.enable(gl.BLEND);
      gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE, gl.ONE, gl.ONE);
      gl.depthMask(false);
      for (const ship of ships) {
        if (ship.shieldTimer <= 0 || ship.wreckTimer > 0) continue;
        if (!isAttract && ship === focusShip && this.cameraMode === CameraViewMode.Cockpit) continue;
        const pulse = 1.0 + Math.sin(time * 10.0) * 0.04;
        const model = Mat4.basis(Vec3.scale(ship.worldRight, -1), ship.worldUp, ship.worldForward, ship.worldPos, pulse);
        this._drawMesh(this.propGpu.shield, model, null, 0.22, 0.75);
      }
      gl.depthMask(true);
      gl.disable(gl.BLEND);

      // Glowing 3D Particle Sparks
      this._renderParticles(combat.particles.particles, this.camPos);

      // 9. Multi-Pass Two-Tier Gaussian HDR Bloom -> Final Screen Output!
      const boostLevel = focusShip ? focusShip.boostIntensity || 0 : 0;
      this._runBloomPostProcess(boostLevel, 1.18);
    }

    _renderWingtipTrails(ships) {
      const g = new GeoBuilder();
      for (const ship of ships) {
        if (ship.wreckTimer > 0 || ship.eliminated || ship.trailPoints.length < 2) continue;
        const pts = ship.trailPoints;
        const col = ship.boostIntensity > 0.35 ? ship.livery.exhaust : ship.livery.trim;
        const halfW = 0.045 + ship.boostIntensity * 0.055;

        for (let i = 0; i < pts.length - 1; i++) {
          const a = pts[i];
          const b = pts[i + 1];
          const fade = Math.pow((i + 1) / pts.length, 2.0);
          const c = [col[0] * fade, col[1] * fade, col[2] * fade];
          for (const side of ['left', 'right']) {
            const p0 = a[side];
            const p1 = b[side];
            const up = { x: 0, y: halfW * fade, z: 0 };
            g.quad(Vec3.sub(p0, up), Vec3.add(p0, up), Vec3.add(p1, up), Vec3.sub(p1, up), c, 1.0, { x: 0, y: 1, z: 0 });
          }
        }
      }
      if (g.pos.length > 0) this._drawDynamic(g.toData(), 0.48, true);
    }

    _renderParticles(particles, camPos) {
      if (!particles || particles.length === 0) return;
      const g = new GeoBuilder();
      for (let i = 0; i < particles.length; i++) {
        const p = particles[i];
        const frac = GameMath.clamp(p.life / Math.max(0.05, p.maxLife), 0, 1);
        const s = p.size * 0.36 * frac;
        const toCam = Vec3.normalize(Vec3.sub(camPos, p.pos));
        let right = Vec3.cross({ x: 0, y: 1, z: 0 }, toCam);
        if (Vec3.lenSq(right) < 1e-4) right = { x: 1, y: 0, z: 0 };
        right = Vec3.scale(Vec3.normalize(right), s);
        const up = Vec3.scale(Vec3.normalize(Vec3.cross(toCam, right)), s);
        const c = [p.color[0] * frac, p.color[1] * frac, p.color[2] * frac];
        g.quad(Vec3.sub(p.pos, right), Vec3.add(p.pos, up), Vec3.add(p.pos, right), Vec3.sub(p.pos, up), c, 1.0, toCam);
      }
      this._drawDynamic(g.toData(), 0.85, true);
    }

    // =========================================================================
    // Garage 3D Turntable Showcase Render (With Full Gaussian Bloom + Pedestal Underglow!)
    // =========================================================================
    renderGarage(spec, livery, theme, time) {
      if (!this.ready) return;
      this.resize();
      const gl = this.gl;
      const aspect = this.canvas.width / Math.max(1, this.canvas.height);

      const orbit = 0.65 + time * 0.38;
      const camPos = { x: Math.sin(orbit) * 8.2, y: 3.2 + Math.sin(time * 0.7) * 0.22, z: Math.cos(orbit) * 8.2 };
      const target = { x: 0, y: 1.05, z: 0 };
      const proj = Mat4.perspective(44, aspect, 0.3, 400);
      const view = Mat4.lookAt(camPos, target, { x: 0, y: 1, z: 0 });
      const vp = Mat4.multiply(proj, view);
      const camFwd = Vec3.normalize(Vec3.sub(target, camPos));

      gl.bindFramebuffer(gl.FRAMEBUFFER, this.sceneFbo.fbo);
      gl.viewport(0, 0, this.sceneFbo.w, this.sceneFbo.h);
      gl.clearColor(theme.sky[0], theme.sky[1], theme.sky[2], 0.0);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

      this._drawSky(theme, camFwd, time);

      this._beginScenePass(vp, theme, camPos);
      gl.uniform3f(this._u.lightDir, Math.sin(orbit + 0.55) * 0.65, 0.82, Math.cos(orbit + 0.55) * 0.65);

      // Glowing obsidian turntable pedestal
      this._drawMesh(this.propGpu.pedestal, Mat4.identity());

      // Hovering stealth-neon ship
      const hoverY = 1.42 + Math.sin(time * 3.0) * 0.12;
      const shipGpu = this.getShipGpu(spec, livery);
      this._drawMesh(shipGpu, Mat4.basis({ x: 1, y: 0, z: 0 }, { x: 0, y: 1, z: 0 }, { x: 0, y: 0, z: 1 }, { x: 0, y: hoverY, z: 0 }, 1.08), null, 1.0, 0.22);

      // Tight idle thruster shimmer
      const exX = spec.variant === 'Fortress' ? 0.96 : spec.variant === 'Needle' ? 0.42 : 0.56;
      const jetLen = 0.55 + Math.sin(time * 24) * 0.06;
      for (const sx of [-1, 1]) {
        const fModel = Mat4.basis(
          { x: 0.88, y: 0, z: 0 },
          { x: 0, y: 0.88, z: 0 },
          { x: 0, y: 0, z: jetLen },
          { x: sx * exX, y: hoverY, z: -2.35 },
          1.0
        );
        this._drawMesh(this.propGpu.jet, fModel, livery.exhaust, 1.0, 0.65);
        this._drawMesh(this.propGpu.jetCore, fModel, null, 1.0, 0.85);
      }

      // Soft subtle neon underglow pool on the obsidian turntable beneath the ship
      this._drawUnderglow(vp, { x: 1, y: 0, z: 0 }, { x: 0, y: 1, z: 0 }, { x: 0, y: 0, z: 1 }, { x: 0, y: 0.06, z: 0 }, 3.8, 4.6, livery.trim, 0.42);

      // Full Gaussian HDR Bloom composite!
      this._runBloomPostProcess(0.0, 1.05);
    }
  }

  NL.Renderer3D = Renderer3D;
})(typeof window !== 'undefined' ? window : globalThis);
