// 100% Procedural WebAudio EngineVoice synthesizer, Synthwave MusicConductor, and SFX suite
// Matches Nitelore.Audio (zero AudioClip assets in APK — 100% real-time DSP)
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const { GameMath } = NL;

  class NiteloreAudio {
    constructor() {
      this.ctx = null;
      this.masterGain = null;
      this.musicGain = null;
      this.sfxGain = null;
      this.noiseBuffer = null;

      this.unlocked = false;
      this.musicEnabled = true;
      this.sfxEnabled = true;
      this.musicVolume = 0.34;
      this.sfxVolume = 0.55;

      // Engine voice nodes
      this.engineNodes = null;
      this.engineRunning = false;

      // Synthwave sequencer state (128 BPM)
      this.bpm = 128;
      this.stepIndex = 0;
      this.nextNoteTime = 0;
      this.seqTimer = null;
      this.musicIntensity = 0.35; // 0.35 = menu ambient, 1.0 = full race intensity
      this.trackSeed = 0;
    }

    init() {
      if (this.ctx) {
        if (this.ctx.state === 'suspended') this.ctx.resume().catch(() => {});
        return;
      }
      const AudioCtx = global.AudioContext || global.webkitAudioContext;
      if (!AudioCtx) return;

      try {
        this.ctx = new AudioCtx();
        this.masterGain = this.ctx.createGain();
        this.masterGain.gain.value = 0.9;
        this.masterGain.connect(this.ctx.destination);

        this.musicGain = this.ctx.createGain();
        this.musicGain.gain.value = this.musicEnabled ? this.musicVolume : 0;
        this.musicGain.connect(this.masterGain);

        this.sfxGain = this.ctx.createGain();
        this.sfxGain.gain.value = this.sfxEnabled ? this.sfxVolume : 0;
        this.sfxGain.connect(this.masterGain);

        // Create reusable 2-second white noise buffer
        const len = this.ctx.sampleRate * 2;
        this.noiseBuffer = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
        const data = this.noiseBuffer.getChannelData(0);
        for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;

        this.unlocked = true;
        this._initEngineNodes();
        this._startMusicSequencer();
      } catch (_) {
        this.ctx = null;
      }
    }

    setMusicEnabled(enabled) {
      this.musicEnabled = Boolean(enabled);
      if (this.musicGain && this.ctx) {
        this.musicGain.gain.setTargetAtTime(this.musicEnabled ? this.musicVolume : 0, this.ctx.currentTime, 0.08);
      }
    }

    setSfxEnabled(enabled) {
      this.sfxEnabled = Boolean(enabled);
      if (this.sfxGain && this.ctx) {
        this.sfxGain.gain.setTargetAtTime(this.sfxEnabled ? this.sfxVolume : 0, this.ctx.currentTime, 0.05);
      }
    }

    setMusicIntensity(intensity, seed = 0) {
      this.musicIntensity = GameMath.clamp(intensity, 0.15, 1.0);
      this.trackSeed = seed;
    }

    // =========================================================================
    // Exact Per-Ship EngineVoice Synthesizer (baseHz, spanHz, boostHz, clusterRatio, auxRatio)
    // =========================================================================
    _initEngineNodes() {
      if (!this.ctx || this.engineNodes) return;
      const ctx = this.ctx;

      const oscMain = ctx.createOscillator();
      oscMain.type = 'sawtooth';
      const oscCluster = ctx.createOscillator();
      oscCluster.type = 'sawtooth';
      const oscAux = ctx.createOscillator();
      oscAux.type = 'triangle';

      const mainGain = ctx.createGain();
      mainGain.gain.value = 0.24;
      const clusterGain = ctx.createGain();
      clusterGain.gain.value = 0.18;
      const auxGain = ctx.createGain();
      auxGain.gain.value = 0.22;

      const filter = ctx.createBiquadFilter();
      filter.type = 'lowpass';
      filter.frequency.value = 420;
      filter.Q.value = 3.2;

      // Jet air rush noise
      const windSrc = ctx.createBufferSource();
      windSrc.buffer = this.noiseBuffer;
      windSrc.loop = true;
      const windFilter = ctx.createBiquadFilter();
      windFilter.type = 'bandpass';
      windFilter.frequency.value = 800;
      windFilter.Q.value = 1.1;
      const windGain = ctx.createGain();
      windGain.gain.value = 0.0;

      const outGain = ctx.createGain();
      outGain.gain.value = 0.0;

      oscMain.connect(mainGain).connect(filter);
      oscCluster.connect(clusterGain).connect(filter);
      oscAux.connect(auxGain).connect(filter);
      filter.connect(outGain);
      windSrc.connect(windFilter).connect(windGain).connect(outGain);
      outGain.connect(this.sfxGain);

      oscMain.start();
      oscCluster.start();
      oscAux.start();
      windSrc.start();

      this.engineNodes = { oscMain, oscCluster, oscAux, filter, windFilter, windGain, outGain };
    }

    updateEngine(ship, active) {
      if (!this.ctx || !this.engineNodes) return;
      const t = this.ctx.currentTime;
      const n = this.engineNodes;

      if (!active || !ship || ship.wreckTimer > 0) {
        n.outGain.gain.setTargetAtTime(0.0, t, 0.08);
        return;
      }

      const v = ship.spec.voice;
      const speedNorm = GameMath.clamp(ship.speed / Math.max(10, ship.cruiseSpeed), 0, 1.65);
      const boostNorm = ship.boostIntensity || 0;

      // Exact EngineVoice formula: baseHz + spanHz * speedNorm + boostHz * boostNorm
      const freq = Math.max(35, v.baseHz + v.spanHz * speedNorm * 0.72 + v.boostHz * boostNorm);
      n.oscMain.frequency.setTargetAtTime(freq, t, 0.04);
      n.oscCluster.frequency.setTargetAtTime(freq * v.clusterRatio, t, 0.04);
      n.oscAux.frequency.setTargetAtTime(freq * v.auxRatio, t, 0.04);

      const cutoff = 280 + speedNorm * 1150 + boostNorm * 1400 + (ship.airborne ? 400 : 0);
      n.filter.frequency.setTargetAtTime(cutoff, t, 0.05);

      n.windFilter.frequency.setTargetAtTime(550 + speedNorm * 1600 + boostNorm * 900, t, 0.06);
      n.windGain.gain.setTargetAtTime(0.03 + speedNorm * 0.14 + boostNorm * 0.16, t, 0.06);

      const vol = 0.14 + speedNorm * 0.13 + boostNorm * 0.09;
      n.outGain.gain.setTargetAtTime(vol, t, 0.06);
    }

    // =========================================================================
    // Synthwave MusicConductor (128 BPM Outrun Bass + Drums + Arp + Pads)
    // =========================================================================
    _startMusicSequencer() {
      if (this.seqTimer) return;
      this.nextNoteTime = this.ctx.currentTime + 0.1;
      const stepSec = 60 / this.bpm / 4; // 16th note

      // Classic D-minor synthwave bass progression (64 sixteenth-notes = 4 bars)
      const roots = [38, 38, 41, 41, 34, 34, 36, 36]; // D2, F2, Bb1, C2
      const arpScale = [0, 7, 12, 15, 19, 15, 12, 7];

      const midiToHz = (m) => 440 * Math.pow(2, (m - 69) / 12);

      const scheduleStep = (step, time) => {
        if (!this.musicEnabled || this.ctx.state !== 'running') return;
        const bar = Math.floor(step / 16) % 4;
        const sub = step % 16;
        const root = roots[bar * 2 + (sub >= 8 ? 1 : 0)] + (this.trackSeed % 3) * 2;
        const intensity = this.musicIntensity;

        // 1. Driving 16th-note sawtooth outrun bass
        const bassNote = sub % 4 === 2 ? root + 12 : root;
        this._synthBass(midiToHz(bassNote), time, stepSec * 0.85, 0.24 * (0.55 + intensity * 0.45), 320 + intensity * 920);

        // 2. Punchy 4-on-the-floor synth kick
        if (sub % 4 === 0 && intensity > 0.25) {
          this._synthKick(time, 0.42 * intensity);
        }

        // 3. Gated synthwave snare on beats 2 & 4
        if ((sub === 4 || sub === 12) && intensity > 0.45) {
          this._synthSnare(time, 0.24 * intensity);
        }

        // 4. Crisp off-beat hi-hats
        if (sub % 2 === 1 && intensity > 0.50) {
          this._synthHat(time, sub % 4 === 3 ? 0.11 * intensity : 0.06 * intensity);
        }

        // 5. Shimmering synthwave 16th arpeggio
        const arpOffset = arpScale[(step + this.trackSeed) % arpScale.length];
        if (intensity > 0.30 && (sub % 2 === 0 || intensity > 0.65)) {
          this._synthArp(midiToHz(root + 24 + arpOffset), time, stepSec * 0.72, 0.085 * (0.4 + intensity * 0.6));
        }

        // 6. Warm retro poly-pad on bar downbeat
        if (sub === 0) {
          const chord = [root + 12, root + 15, root + 19];
          for (const note of chord) {
            this._synthPad(midiToHz(note), time, stepSec * 15.5, 0.038);
          }
        }
      };

      this.seqTimer = setInterval(() => {
        if (!this.ctx || this.ctx.state !== 'running') return;
        const lookAhead = 0.14;
        while (this.nextNoteTime < this.ctx.currentTime + lookAhead) {
          scheduleStep(this.stepIndex, this.nextNoteTime);
          this.nextNoteTime += stepSec;
          this.stepIndex = (this.stepIndex + 1) % 64;
        }
      }, 45);
    }

    _synthBass(freq, time, dur, amp, cutoff) {
      const ctx = this.ctx;
      const osc = ctx.createOscillator();
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(freq, time);
      const flt = ctx.createBiquadFilter();
      flt.type = 'lowpass';
      flt.frequency.setValueAtTime(cutoff * 1.4, time);
      flt.frequency.exponentialRampToValueAtTime(Math.max(120, cutoff * 0.45), time + dur);
      const g = ctx.createGain();
      g.gain.setValueAtTime(0.001, time);
      g.gain.linearRampToValueAtTime(amp, time + 0.008);
      g.gain.exponentialRampToValueAtTime(0.001, time + dur);
      osc.connect(flt).connect(g).connect(this.musicGain);
      osc.start(time);
      osc.stop(time + dur + 0.01);
    }

    _synthArp(freq, time, dur, amp) {
      const ctx = this.ctx;
      const osc = ctx.createOscillator();
      osc.type = 'square';
      osc.frequency.setValueAtTime(freq, time);
      const flt = ctx.createBiquadFilter();
      flt.type = 'lowpass';
      flt.frequency.setValueAtTime(2200, time);
      const g = ctx.createGain();
      g.gain.setValueAtTime(0.001, time);
      g.gain.linearRampToValueAtTime(amp, time + 0.006);
      g.gain.exponentialRampToValueAtTime(0.001, time + dur);
      osc.connect(flt).connect(g).connect(this.musicGain);
      osc.start(time);
      osc.stop(time + dur + 0.01);
    }

    _synthPad(freq, time, dur, amp) {
      const ctx = this.ctx;
      const osc = ctx.createOscillator();
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(freq, time);
      const flt = ctx.createBiquadFilter();
      flt.type = 'lowpass';
      flt.frequency.setValueAtTime(750, time);
      const g = ctx.createGain();
      g.gain.setValueAtTime(0.001, time);
      g.gain.linearRampToValueAtTime(amp, time + 0.18);
      g.gain.setValueAtTime(amp * 0.85, time + dur - 0.25);
      g.gain.exponentialRampToValueAtTime(0.001, time + dur);
      osc.connect(flt).connect(g).connect(this.musicGain);
      osc.start(time);
      osc.stop(time + dur + 0.02);
    }

    _synthKick(time, amp) {
      const ctx = this.ctx;
      const osc = ctx.createOscillator();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(145, time);
      osc.frequency.exponentialRampToValueAtTime(38, time + 0.11);
      const g = ctx.createGain();
      g.gain.setValueAtTime(amp, time);
      g.gain.exponentialRampToValueAtTime(0.001, time + 0.18);
      osc.connect(g).connect(this.musicGain);
      osc.start(time);
      osc.stop(time + 0.2);
    }

    _synthSnare(time, amp) {
      const ctx = this.ctx;
      const src = ctx.createBufferSource();
      src.buffer = this.noiseBuffer;
      const flt = ctx.createBiquadFilter();
      flt.type = 'highpass';
      flt.frequency.setValueAtTime(1100, time);
      const g = ctx.createGain();
      g.gain.setValueAtTime(amp, time);
      g.gain.exponentialRampToValueAtTime(0.001, time + 0.15);
      src.connect(flt).connect(g).connect(this.musicGain);
      src.start(time);
      src.stop(time + 0.16);
    }

    _synthHat(time, amp) {
      const ctx = this.ctx;
      const src = ctx.createBufferSource();
      src.buffer = this.noiseBuffer;
      const flt = ctx.createBiquadFilter();
      flt.type = 'highpass';
      flt.frequency.setValueAtTime(6500, time);
      const g = ctx.createGain();
      g.gain.setValueAtTime(amp, time);
      g.gain.exponentialRampToValueAtTime(0.001, time + 0.045);
      src.connect(flt).connect(g).connect(this.musicGain);
      src.start(time);
      src.stop(time + 0.05);
    }

    // =========================================================================
    // Procedural Race SFX Suite
    // =========================================================================
    _tone(freqStart, freqEnd, dur, type = 'sawtooth', amp = 0.22, delay = 0) {
      if (!this.ctx || !this.sfxEnabled) return;
      const t = this.ctx.currentTime + delay;
      const osc = this.ctx.createOscillator();
      osc.type = type;
      osc.frequency.setValueAtTime(freqStart, t);
      if (freqEnd !== freqStart) osc.frequency.exponentialRampToValueAtTime(Math.max(20, freqEnd), t + dur);
      const g = this.ctx.createGain();
      g.gain.setValueAtTime(0.001, t);
      g.gain.linearRampToValueAtTime(amp, t + 0.01);
      g.gain.exponentialRampToValueAtTime(0.001, t + dur);
      osc.connect(g).connect(this.sfxGain);
      osc.start(t);
      osc.stop(t + dur + 0.02);
    }

    _noise(dur, freq, type = 'bandpass', amp = 0.25) {
      if (!this.ctx || !this.sfxEnabled || !this.noiseBuffer) return;
      const t = this.ctx.currentTime;
      const src = this.ctx.createBufferSource();
      src.buffer = this.noiseBuffer;
      const flt = this.ctx.createBiquadFilter();
      flt.type = type;
      flt.frequency.setValueAtTime(freq, t);
      const g = this.ctx.createGain();
      g.gain.setValueAtTime(amp, t);
      g.gain.exponentialRampToValueAtTime(0.001, t + dur);
      src.connect(flt).connect(g).connect(this.sfxGain);
      src.start(t);
      src.stop(t + dur + 0.02);
    }

    playUiClick() {
      this._tone(680, 960, 0.055, 'triangle', 0.14);
    }
    playCountdown(isGo) {
      if (isGo) {
        this._tone(880, 880, 0.36, 'sawtooth', 0.24);
        this._tone(1320, 1320, 0.36, 'triangle', 0.18);
      } else {
        this._tone(440, 440, 0.16, 'triangle', 0.22);
      }
    }
    playBoost() {
      this._tone(160, 620, 0.34, 'sawtooth', 0.24);
      this._noise(0.32, 950, 'bandpass', 0.28);
    }
    playBoostPad() {
      this._tone(420, 1240, 0.20, 'triangle', 0.24);
      this._tone(630, 1680, 0.18, 'sine', 0.14, 0.03);
    }
    playJump() {
      this._tone(240, 740, 0.24, 'sine', 0.18);
    }
    playLand() {
      this._tone(120, 45, 0.14, 'sine', 0.24);
    }
    playWallHit() {
      this._noise(0.14, 2400, 'bandpass', 0.24);
      this._tone(180, 75, 0.11, 'sawtooth', 0.18);
    }
    playItemPickup() {
      this._tone(523, 523, 0.08, 'triangle', 0.18, 0.00);
      this._tone(659, 659, 0.08, 'triangle', 0.18, 0.06);
      this._tone(1046, 1046, 0.15, 'triangle', 0.20, 0.12);
    }
    playMissile() {
      this._tone(780, 220, 0.32, 'sawtooth', 0.24);
      this._noise(0.28, 1200, 'highpass', 0.22);
    }
    playPulseShot() {
      this._tone(1480, 460, 0.075, 'square', 0.12);
    }
    playShield() {
      this._tone(330, 990, 0.28, 'sine', 0.20);
      this._tone(495, 1485, 0.28, 'triangle', 0.14, 0.05);
    }
    playDropHazard() {
      this._tone(280, 110, 0.14, 'square', 0.18);
    }
    playExplosion() {
      this._tone(150, 32, 0.42, 'sawtooth', 0.30);
      this._noise(0.45, 520, 'lowpass', 0.36);
    }
    playCoin() {
      this._tone(988, 1318, 0.11, 'sine', 0.16);
    }
    playLap(isFinal) {
      const notes = isFinal ? [587, 740, 880, 1175] : [523, 659, 784];
      notes.forEach((f, idx) => this._tone(f, f, 0.16, 'triangle', 0.20, idx * 0.07));
    }
    playFinish() {
      [523, 659, 784, 1046, 1318].forEach((f, idx) => this._tone(f, f, 0.28, 'sawtooth', 0.18, idx * 0.08));
    }
  }

  NL.NiteloreAudio = NiteloreAudio;
})(typeof window !== 'undefined' ? window : globalThis);
