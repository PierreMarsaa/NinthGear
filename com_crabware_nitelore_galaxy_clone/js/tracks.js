// Authentic lifted TrackLibrary circuits, IosZoneTheme palettes, and TrackFeatures
(function (global) {
  'use strict';

  const NL = (global.NL = global.NL || {});
  const { PathBuilder, TrackSpline, GameMath } = NL;

  // Derived from IosBaselineVisuals_cctor.asm, IosZoneTheme_cctor.asm, and real in-game APK screenshots
  const ZONE_THEMES = {
    Neon: {
      name: 'NEON VALE',
      style: 'city',
      sky: [0.015, 0.012, 0.055],
      horizon: [0.14, 0.09, 0.24],
      fog: [0.10, 0.06, 0.18],
      mist: [0.22, 0.14, 0.38],
      deck: [0.016, 0.018, 0.032],
      seam: [0.28, 0.14, 0.48],
      railLeft: [0.12, 0.96, 1.00],
      railRight: [1.00, 0.16, 0.72],
      grid: [0.22, 0.14, 0.42],
      mountain: [0.055, 0.048, 0.11],
      towerDark: [0.025, 0.028, 0.060],
      winA: [0.25, 0.92, 1.00],
      winB: [1.00, 0.42, 0.82],
      winC: [1.00, 0.86, 0.48],
      accent: '#19f2ff',
    },
    Helion: {
      name: 'SOLAR CIRCUIT',
      style: 'atlas',
      sky: [0.035, 0.032, 0.085],
      horizon: [0.24, 0.18, 0.30],
      fog: [0.18, 0.15, 0.25],
      mist: [0.42, 0.46, 0.58],
      deck: [0.016, 0.018, 0.028],
      seam: [0.18, 0.20, 0.28],
      railLeft: [0.24, 0.96, 1.00],
      railRight: [1.00, 0.68, 0.14],
      grid: [0.28, 0.24, 0.36],
      mountain: [0.08, 0.10, 0.13],
      towerDark: [0.06, 0.065, 0.095],
      winA: [0.35, 0.95, 1.00],
      winB: [1.00, 0.78, 0.34],
      winC: [0.95, 0.96, 1.00],
      accent: '#ffb833',
    },
    Ember: {
      name: 'EMBER CANYON',
      style: 'volcanic',
      sky: [0.045, 0.016, 0.038],
      horizon: [0.30, 0.11, 0.10],
      fog: [0.20, 0.075, 0.085],
      mist: [0.44, 0.18, 0.14],
      deck: [0.018, 0.015, 0.022],
      seam: [0.34, 0.14, 0.12],
      railLeft: [1.00, 0.62, 0.20],
      railRight: [1.00, 0.22, 0.16],
      grid: [0.42, 0.14, 0.12],
      mountain: [0.11, 0.048, 0.055],
      towerDark: [0.055, 0.032, 0.040],
      winA: [1.00, 0.64, 0.24],
      winB: [1.00, 0.32, 0.18],
      winC: [1.00, 0.88, 0.55],
      accent: '#ff6e30',
    },
    Glacier: {
      name: 'CRYO GLACIER',
      style: 'glacier',
      sky: [0.018, 0.035, 0.078],
      horizon: [0.13, 0.24, 0.36],
      fog: [0.09, 0.18, 0.29],
      mist: [0.36, 0.58, 0.74],
      deck: [0.016, 0.024, 0.040],
      seam: [0.14, 0.28, 0.42],
      railLeft: [0.35, 1.00, 0.94],
      railRight: [0.94, 0.98, 1.00],
      grid: [0.18, 0.42, 0.62],
      mountain: [0.07, 0.12, 0.19],
      towerDark: [0.05, 0.09, 0.16],
      winA: [0.45, 0.98, 1.00],
      winB: [0.85, 0.95, 1.00],
      winC: [0.30, 0.75, 1.00],
      accent: '#66f5ff',
    },
    Ocean: {
      name: 'NIGHT HARBOR',
      style: 'city',
      sky: [0.016, 0.018, 0.068],
      horizon: [0.12, 0.14, 0.28],
      fog: [0.09, 0.10, 0.22],
      mist: [0.28, 0.32, 0.48],
      deck: [0.014, 0.016, 0.028],
      seam: [0.34, 0.15, 0.52],
      railLeft: [1.00, 0.10, 0.12],
      railRight: [0.96, 0.98, 1.00],
      grid: [0.20, 0.26, 0.52],
      mountain: [0.05, 0.06, 0.13],
      towerDark: [0.035, 0.042, 0.088],
      winA: [1.00, 0.86, 0.52],
      winB: [0.30, 0.88, 1.00],
      winC: [1.00, 0.36, 0.76],
      accent: '#38bdf8',
    },
    Empire: {
      name: 'EMPIRE CITADEL',
      style: 'city',
      sky: [0.025, 0.020, 0.058],
      horizon: [0.22, 0.14, 0.18],
      fog: [0.15, 0.10, 0.15],
      mist: [0.38, 0.28, 0.30],
      deck: [0.018, 0.018, 0.028],
      seam: [0.28, 0.22, 0.16],
      railLeft: [1.00, 0.82, 0.30],
      railRight: [0.32, 0.96, 0.72],
      grid: [0.36, 0.26, 0.18],
      mountain: [0.08, 0.07, 0.11],
      towerDark: [0.045, 0.042, 0.072],
      winA: [1.00, 0.84, 0.42],
      winB: [0.36, 0.96, 0.72],
      winC: [1.00, 0.96, 0.85],
      accent: '#facc15',
    },
    Volcanic: {
      name: 'DOOMZONE CORE',
      style: 'volcanic',
      sky: [0.038, 0.010, 0.028],
      horizon: [0.28, 0.06, 0.10],
      fog: [0.18, 0.04, 0.08],
      mist: [0.42, 0.12, 0.16],
      deck: [0.016, 0.014, 0.022],
      seam: [0.34, 0.10, 0.16],
      railLeft: [1.00, 0.18, 0.22],
      railRight: [1.00, 0.68, 0.16],
      grid: [0.44, 0.10, 0.18],
      mountain: [0.09, 0.035, 0.05],
      towerDark: [0.045, 0.022, 0.035],
      winA: [1.00, 0.28, 0.26],
      winB: [1.00, 0.68, 0.22],
      winC: [1.00, 0.90, 0.62],
      accent: '#ff3b5c',
    },
    Storm: {
      name: 'THUNDERFRONT',
      style: 'atlas',
      sky: [0.018, 0.024, 0.068],
      horizon: [0.14, 0.19, 0.34],
      fog: [0.10, 0.14, 0.26],
      mist: [0.32, 0.40, 0.60],
      deck: [0.015, 0.018, 0.032],
      seam: [0.18, 0.22, 0.38],
      railLeft: [0.40, 0.84, 1.00],
      railRight: [0.80, 0.46, 1.00],
      grid: [0.22, 0.32, 0.56],
      mountain: [0.06, 0.08, 0.15],
      towerDark: [0.035, 0.048, 0.095],
      winA: [0.55, 0.86, 1.00],
      winB: [0.84, 0.56, 1.00],
      winC: [0.95, 0.97, 1.00],
      accent: '#818cf8',
    },
    Moon: {
      name: 'LUNA CORRUPTION',
      style: 'volcanic',
      sky: [0.012, 0.012, 0.030],
      horizon: [0.12, 0.08, 0.22],
      fog: [0.08, 0.055, 0.15],
      mist: [0.26, 0.18, 0.38],
      deck: [0.018, 0.018, 0.028],
      seam: [0.24, 0.16, 0.36],
      railLeft: [0.82, 0.36, 1.00],
      railRight: [0.20, 0.98, 0.78],
      grid: [0.28, 0.16, 0.46],
      mountain: [0.075, 0.070, 0.11],
      towerDark: [0.045, 0.042, 0.070],
      winA: [0.84, 0.46, 1.00],
      winB: [0.24, 0.98, 0.80],
      winC: [0.94, 0.94, 1.00],
      accent: '#c084fc',
    },
    Ionium: {
      name: 'IONIUM EXPANSE',
      style: 'glacier',
      sky: [0.010, 0.028, 0.055],
      horizon: [0.08, 0.24, 0.28],
      fog: [0.055, 0.16, 0.20],
      mist: [0.20, 0.46, 0.50],
      deck: [0.014, 0.022, 0.030],
      seam: [0.10, 0.30, 0.32],
      railLeft: [0.18, 1.00, 0.68],
      railRight: [0.22, 0.86, 1.00],
      grid: [0.12, 0.42, 0.40],
      mountain: [0.04, 0.10, 0.12],
      towerDark: [0.03, 0.07, 0.09],
      winA: [0.22, 1.00, 0.72],
      winB: [0.28, 0.88, 1.00],
      winC: [0.90, 1.00, 0.96],
      accent: '#2dd4bf',
    },
  };

  // All 12 circuits lifted verbatim from TrackLibrary_cctor / tracks_lifted.json!
  const TRACK_DEFS = [
    {
      id: 'neon_vale',
      name: 'NEON VALE',
      subtitle: 'CYBER METROPOLIS • VERTICAL LOOP',
      zone: 'Neon',
      difficulty: 1,
      width: 26.0,
      laps: 3,
      gold: 52.0,
      silver: 60.0,
      bronze: 71.0,
      hasLoop: true,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 150.0, 0.0],
        ['Turn', 110.0, 60.0, 14.0, 0, 0.0],
        ['Straight', 70.0, 6.0],
        ['Turn', 95.0, 75.0, -8.0, 0, 0.0],
        ['Straight', 90.0, -12.0],
        ['Turn', 90.0, -40.0, 2.0, 0, 0.0],
        ['Straight', 30.0, 0.0],
        ['Turn', 85.0, 65.0, 0.0, 0, 0.0],
        ['Straight', 140.0, 0.0],
        ['Turn', 75.0, 85.0, 0.0, 0, 0.0],
        ['Straight', 90.0, 0.0],
        ['Loop', 48.0, 40.0, 0.22],
        ['Straight', 110.0, 0.0],
        ['Turn', 95.0, 55.0, 4.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'solar_circuit',
      name: 'SOLAR CIRCUIT',
      subtitle: 'HELION RING • SUPER LOOP',
      zone: 'Helion',
      difficulty: 1,
      width: 28.0,
      laps: 3,
      gold: 91.0,
      silver: 104.0,
      bronze: 124.0,
      hasLoop: true,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 190.0, 0.0],
        ['Turn', 145.0, 70.0, 8.0, 0, 0.0],
        ['Straight', 120.0, -2.0],
        ['Turn', 125.0, -60.0, -4.0, 0, 0.0],
        ['Straight', 160.0, 0.0],
        ['Loop', 54.0, 42.0, 0.22],
        ['Straight', 150.0, 0.0],
        ['Turn', 150.0, 80.0, 10.0, 0, 0.0],
        ['Straight', 110.0, -10.0],
        ['Turn', 115.0, 60.0, 0.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'vertigo_falls',
      name: 'VERTIGO FALLS',
      subtitle: 'EMBER DROP • 44M PLUNGE',
      zone: 'Ember',
      difficulty: 2,
      width: 24.0,
      laps: 3,
      gold: 58.0,
      silver: 66.0,
      bronze: 79.0,
      hasLoop: false,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 140.0, 0.0],
        ['Turn', 100.0, 55.0, 26.0, 0, 0.0],
        ['Straight', 80.0, 18.0],
        ['Turn', 90.0, 65.0, 6.0, 0, 0.0],
        ['Straight', 200.0, -44.0],
        ['Turn', 88.0, -70.0, -6.0, 0, 0.0],
        ['Straight', 90.0, 6.0],
        ['Turn', 95.0, 75.0, 10.0, 0, 0.0],
        ['Straight', 120.0, -14.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'helix_gate',
      name: 'HELIX GATE',
      subtitle: 'CRYO CORRIDOR • 700M CORKSCREW',
      zone: 'Glacier',
      difficulty: 2,
      width: 26.0,
      laps: 3,
      gold: 75.0,
      silver: 86.0,
      bronze: 102.0,
      hasLoop: false,
      hasCorkscrew: true,
      commands: [
        ['Builder', 2.0],
        ['Straight', 160.0, 0.0],
        ['Turn', 115.0, 60.0, 10.0, 0, 0.0],
        ['Straight', 80.0, 0.0],
        ['Corkscrew', 700.0, 1.0],
        ['Turn', 120.0, 70.0, -6.0, 0, 0.0],
        ['Straight', 150.0, 0.0],
        ['Turn', 100.0, 55.0, 0.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'night_harbor',
      name: 'NIGHT HARBOR',
      subtitle: 'OCEANIC DOCKS • TECHNICAL CHICANES',
      zone: 'Ocean',
      difficulty: 3,
      width: 22.0,
      laps: 3,
      gold: 78.0,
      silver: 89.0,
      bronze: 106.0,
      hasLoop: false,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 130.0, 0.0],
        ['Turn', 85.0, 45.0, 0.0, 0, 0.0],
        ['Straight', 40.0, 0.0],
        ['Turn', 80.0, -55.0, 4.0, 0, 0.0],
        ['Straight', 60.0, 0.0],
        ['Turn', 75.0, 60.0, -4.0, 0, 0.0],
        ['Straight', 110.0, 0.0],
        ['Turn', 90.0, -50.0, 6.0, 0, 0.0],
        ['Straight', 50.0, -6.0],
        ['Turn', 80.0, 65.0, 0.0, 0, 0.0],
        ['Straight', 70.0, 0.0],
        ['Turn', 85.0, 75.0, 4.0, 0, 0.0],
        ['Straight', 60.0, -4.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'zenith_ring',
      name: 'ZENITH RING',
      subtitle: 'EMPIRE CITADEL • LOOP + CORKSCREW',
      zone: 'Empire',
      difficulty: 3,
      width: 26.0,
      laps: 3,
      gold: 107.0,
      silver: 123.0,
      bronze: 146.0,
      hasLoop: true,
      hasCorkscrew: true,
      commands: [
        ['Builder', 2.0],
        ['Straight', 200.0, 0.0],
        ['Loop', 46.0, 40.0, 0.22],
        ['Straight', 130.0, 0.0],
        ['Turn', 135.0, 75.0, 12.0, 0, 0.0],
        ['Corkscrew', 700.0, 1.0],
        ['Straight', 80.0, -10.0],
        ['Turn', 105.0, -65.0, 0.0, 0, 0.0],
        ['Straight', 150.0, 0.0],
        ['Turn', 120.0, 70.0, 0.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'doomzone4',
      name: 'DOOMZONE 4',
      subtitle: 'VOLCANIC CORE • HYPER-STRAIGHT',
      zone: 'Volcanic',
      difficulty: 3,
      width: 24.0,
      laps: 3,
      gold: 81.0,
      silver: 93.0,
      bronze: 110.0,
      hasLoop: false,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 260.0, 0.0],
        ['Turn', 120.0, 65.0, 10.0, 0, 0.0],
        ['Straight', 140.0, -6.0],
        ['Turn', 95.0, -70.0, -4.0, 0, 0.0],
        ['Straight', 420.0, 0.0],
        ['Turn', 130.0, 75.0, 12.0, 0, 0.0],
        ['Straight', 90.0, -12.0],
        ['Turn', 100.0, 60.0, 0.0, 0, 0.0],
        ['Straight', 120.0, 0.0],
        ['Turn', 110.0, 55.0, 0.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'screwline',
      name: 'SCREWLINE',
      subtitle: 'STORM FRONT • QUINTUPLE LOOP MARATHON',
      zone: 'Storm',
      difficulty: 4,
      width: 26.0,
      laps: 2,
      gold: 128.0,
      silver: 147.0,
      bronze: 174.0,
      hasLoop: true,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 200.0, 0.0],
        ['Loop', 48.0, 40.0, 0.22],
        ['Straight', 120.0, 0.0],
        ['Loop', 52.0, -42.0, 0.22],
        ['Straight', 160.0, 0.0],
        ['Loop', 64.0, 46.0, 0.22],
        ['Straight', 160.0, 0.0],
        ['Loop', 50.0, -42.0, 0.22],
        ['Straight', 120.0, 0.0],
        ['Loop', 46.0, 40.0, 0.22],
        ['Straight', 100.0, 0.0],
        ['Straight', 200.0, 24.0],
        ['Straight', 700.0, 0.0],
        ['Turn', 120.0, 180.0, 8.0, 0, 0.0],
        ['Straight', 2540.0, 0.0],
        ['Turn', 110.0, 90.0, 0.0, 0, 0.0],
        ['Straight', 60.0, 0.0],
        ['Turn', 112.0, 90.0, 0.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'caldera',
      name: 'CALDERA',
      subtitle: 'MAGMA RIDGE • ALPINE LOOP',
      zone: 'Ember',
      difficulty: 4,
      width: 26.0,
      laps: 3,
      gold: 75.0,
      silver: 86.0,
      bronze: 102.0,
      hasLoop: true,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 180.0, 0.0],
        ['Turn', 100.0, 70.0, 18.0, 0, 0.0],
        ['Straight', 110.0, 10.0],
        ['Turn', 120.0, 95.0, 4.0, 0, 0.0],
        ['Straight', 150.0, 0.0],
        ['Turn', 90.0, -60.0, -6.0, 0, 0.0],
        ['Straight', 150.0, -16.0],
        ['Turn', 110.0, 80.0, -10.0, 0, 0.0],
        ['Straight', 240.0, 0.0],
        ['Turn', 85.0, 60.0, 0.0, 0, 0.0],
        ['Straight', 80.0, 0.0],
        ['Loop', 46.0, 42.0, 0.22],
        ['Straight', 130.0, 0.0],
        ['Turn', 95.0, 75.0, 0.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'luna_corruption',
      name: 'LUNA CORRUPTION',
      subtitle: 'LUNAR CRATER • ZERO-G SWEEPERS',
      zone: 'Moon',
      difficulty: 4,
      width: 28.0,
      laps: 3,
      gold: 89.0,
      silver: 102.0,
      bronze: 121.0,
      hasLoop: true,
      hasCorkscrew: false,
      commands: [
        ['Builder', 2.0],
        ['Straight', 220.0, 0.0],
        ['Turn', 130.0, 65.0, 8.0, 0, 0.0],
        ['Straight', 160.0, 0.0],
        ['Turn', 110.0, 80.0, -4.0, 0, 0.0],
        ['Straight', 120.0, -6.0],
        ['Turn', 95.0, -70.0, 2.0, 0, 0.0],
        ['Straight', 200.0, 0.0],
        ['Turn', 120.0, 75.0, 6.0, 0, 0.0],
        ['Straight', 100.0, 0.0],
        ['Loop', 50.0, 44.0, 0.22],
        ['Straight', 140.0, 0.0],
        ['Turn', 100.0, 70.0, -6.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'riptide',
      name: 'RIPTIDE',
      subtitle: 'DEEP TRENCH • DOUBLE-DIVE LOOP',
      zone: 'Ocean',
      difficulty: 5,
      width: 26.0,
      laps: 3,
      gold: 119.0,
      silver: 136.0,
      bronze: 162.0,
      hasLoop: true,
      hasCorkscrew: false,
      commands: [
        ['Builder', 4.0],
        ['Straight', 60.0, 0.0],
        ['Straight', 35.0, -6.5],
        ['Straight', 70.0, 0.0],
        ['Straight', 35.0, 6.5],
        ['Turn', 120.0, 65.0, 6.0, 0, 0.0],
        ['Straight', 140.0, 0.0],
        ['Turn', 95.0, -75.0, -2.0, 0, 0.0],
        ['Straight', 120.0, 4.0],
        ['Turn', 110.0, 85.0, 6.0, 0, 0.0],
        ['Straight', 180.0, 0.0],
        ['Turn', 90.0, -55.0, -8.0, 0, 0.0],
        ['Straight', 100.0, 0.0],
        ['Loop', 48.0, 40.0, 0.22],
        ['Straight', 130.0, 0.0],
        ['Turn', 100.0, 70.0, 0.0, 0, 0.0],
        ['Straight', 60.0, 0.0],
        ['Straight', 95.0, -20.0],
        ['Straight', 80.0, 0.0],
        ['Straight', 95.0, 20.0],
        ['Straight', 60.0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
    {
      id: 'ionium',
      name: 'IONIUM',
      subtitle: 'PLASMA EXPANSE • HIGH-SPEED FLOW',
      zone: 'Ionium',
      difficulty: 5,
      width: 24.0,
      laps: 3,
      gold: 92.0,
      silver: 105.0,
      bronze: 125.0,
      hasLoop: false,
      hasCorkscrew: false,
      commands: [
        ['Builder', 8.0],
        ['Straight', 170.0, 0.0],
        ['Turn', 92.0, 58.0, -8.0, 0, 0.0],
        ['Straight', 180.0, 0.0],
        ['Turn', 105.0, -72.0, 4.0, 0, 0.0],
        ['Straight', 230.0, 0.0],
        ['Turn', 88.0, 78.0, 4.0, 0, 0.0],
        ['Straight', 250.0, 0.0],
        ['Turn', 96.0, 68.0, -4.0, 0, 0.0],
        ['Straight', 150.0, 0.0],
        ['Turn', 90.0, -55.0, 0.0, 0, 0.0],
        ['Straight', 120.0, 0.0],
        ['Turn', 100.0, 72.0, 0.0, 0, 0.0],
        ['Close', 0, 1.15],
      ],
    },
  ];

  const CUPS = [
    {
      id: 'ignition',
      name: 'IGNITION CUP',
      series: 'ATLAS SERIES',
      poster: 'assets/images/poster_atlas.png',
      description: 'Four foundational anti-gravity circuits spanning Neon Vale to the cryo corkscrew of Helix Gate.',
      trackIds: ['neon_vale', 'solar_circuit', 'vertigo_falls', 'helix_gate'],
      baseReward: 350,
    },
    {
      id: 'phantom',
      name: 'PHANTOM CUP',
      series: 'VELOCITY SERIES',
      poster: 'assets/images/poster_worldtour.png',
      description: 'High-intensity chicanes, loop-corkscrew combos, and Screwline’s 5-loop thunder marathon.',
      trackIds: ['night_harbor', 'zenith_ring', 'doomzone4', 'screwline'],
      baseReward: 550,
    },
    {
      id: 'galaxy',
      name: 'GALAXY CUP',
      series: 'APEX SERIES',
      poster: 'assets/images/poster_atlas.png',
      description: 'Elite deep-space circuits across Caldera, Luna Corruption, Riptide, and the Ionium Expanse.',
      trackIds: ['caldera', 'luna_corruption', 'riptide', 'ionium'],
      baseReward: 850,
    },
  ];

  // Exact NeonValeTrackMeshBuilder & TrackFeatures parameters:
  // BoostPad: halfWidth=2.4m, length=6.4m (±3.2m), lift=0.08m
  // ItemPad:  halfWidth=2.2m, length=5.2m (±2.6m), lift=0.08m
  // EnergyStrip: halfWidth=2.2m, length=88m, lift=0.06m
  // JumpGap:  rampLength=35.0m, lipSlope=0.19, open void length=42..52m
  // CurlSpan: smooth half-pipe (0.52..0.60) or near-tube (0.85..0.90) with 45m ease ramps
  const CURL_TRACK_CONFIG = {
    helix_gate:      { maxCurl: 0.58, glass: true  },
    zenith_ring:     { maxCurl: 0.88, glass: true  },
    doomzone4:       { maxCurl: 0.56, glass: false },
    luna_corruption: { maxCurl: 0.54, glass: true  },
    riptide:         { maxCurl: 0.86, glass: true  },
    ionium:          { maxCurl: 0.56, glass: true  },
  };

  function generateTrackFeatures(trackDef, spline, mirrored) {
    const len = spline.length;
    const hw = trackDef.width * 0.5;
    const mSign = mirrored ? -1 : 1;

    let hash = 2166136261;
    for (let i = 0; i < trackDef.id.length; i++) {
      hash ^= trackDef.id.charCodeAt(i);
      hash = Math.imul(hash, 16777619);
    }
    const rand = GameMath.mulberry32(hash);

    const boostPads = [];
    const energyStrips = [];
    const itemPads = [];
    const jumps = [];
    const curlSpans = [];
    const coins = [];

    const isLevelAt = (s) => {
      const f = spline.frameAt(s);
      return f.up.y > 0.90 && Math.abs(f.forward.y) < 0.14 && Math.abs(f.curvature) < 0.008;
    };

    // 1. Open Jump Gaps (JumpGap: 35m integrated quadratic deck takeoff ramp + open chasm + glowing JumpRim!)
    const jumpTarget = len > 3600 ? 2 : 1;
    let placedJumps = 0;
    for (let attempt = 0; attempt < 64 && placedJumps < jumpTarget; attempt++) {
      const rawS = GameMath.posMod((0.16 + attempt * 0.071) * len, len);
      const segIdx = Math.round(rawS / spline.spacing);
      const s = segIdx * spline.spacing;
      const gapSegs = Math.max(9, Math.round(44.0 / spline.spacing));
      const gapLen = gapSegs * spline.spacing;
      if (s < 150 || s > len - 190) continue;
      if (!isLevelAt(s - 36) || !isLevelAt(s - 10) || !isLevelAt(s + gapLen * 0.5) || !isLevelAt(s + gapLen + 24)) continue;
      if (jumps.some((j) => Math.abs(GameMath.wrappedDelta(j.s, s, len)) < 480)) continue;
      const rampLength = 35.0;
      const lipSlope = 0.11; // Exact binary ShipPhysics 62b69f0: 0.11
      const rampHeight = (lipSlope * rampLength) / 3.0; // Exact binary 0x3fa44444 = 1.2833m smooth cubic ramp!
      jumps.push({
        s,
        length: gapLen,
        rampLength,
        lipSlope,
        rampHeight,
        halfWidth: hw,
      });
      placedJumps++;
    }

    const nearGap = (s, margin = 55) =>
      jumps.some((jp) => {
        const d = GameMath.posMod(s - (jp.s - jp.rampLength - margin), len);
        return d < jp.rampLength + jp.length + margin * 2;
      });

    // 2. Half-Pipe / Cyber-Tube Curl Spans (exact CurlSurface!)
    const curlCfg = CURL_TRACK_CONFIG[trackDef.id];
    if (curlCfg) {
      const spanLen = Math.min(340, len * 0.12);
      for (let attempt = 0; attempt < 40; attempt++) {
        const sStart = GameMath.posMod((0.24 + attempt * 0.067) * len, len);
        if (sStart < 140 || sStart + spanLen > len - 140) continue;
        let ok = true;
        for (let k = 0; k <= 6; k++) {
          const st = sStart + (k / 6) * spanLen;
          const f = spline.frameAt(st);
          if (f.up.y < 0.85 || nearGap(st, 45)) { ok = false; break; }
        }
        if (ok) {
          curlSpans.push({
            sStart,
            length: spanLen,
            ramp: 48.0,
            maxCurl: curlCfg.maxCurl,
            glass: curlCfg.glass,
          });
          break;
        }
      }
    }

    // 3. Boost Pads — exact NeonValeTrackMeshBuilder.AddBoostPads (halfWidth=2.4m, length=6.4m)
    const boostCount = Math.max(7, Math.round(len / 260));
    for (let i = 0; i < boostCount; i++) {
      const s = GameMath.posMod(((i + 0.30) / boostCount) * len, len);
      if (s < 70 || s > len - 60 || nearGap(s, 36)) continue;
      const lanePick = (i % 3) - 1;
      const lat = lanePick * Math.min(hw - 4.2, hw * 0.44) * mSign;
      boostPads.push({
        s,
        lateral: lat,
        halfWidth: 2.4,
        length: 6.4,
      });
    }
    // Always place a helpful boost pad 42m right before each jump gap takeoff!
    for (const jp of jumps) {
      boostPads.push({
        s: GameMath.posMod(jp.s - jp.rampLength - 12.0, len),
        lateral: 0,
        halfWidth: 2.4,
        length: 6.4,
      });
    }

    // 4. Emerald Energy Repair Strips — exact halfWidth=2.2m, length=88m
    const stripCount = len > 4200 ? 3 : 2;
    for (let i = 0; i < stripCount; i++) {
      let sStart = GameMath.posMod(((i + 0.58) / stripCount) * len, len);
      const stripLen = 88.0;
      if (nearGap(sStart, 20) || nearGap(sStart + stripLen, 20)) {
        sStart = GameMath.posMod(sStart + 140, len);
      }
      const side = (i % 2 === 0 ? 1 : -1) * mSign;
      energyStrips.push({
        sStart,
        length: stripLen,
        lateral: side * (hw - 3.8),
        halfWidth: 2.2,
      });
    }

    // 5. Compact Sky-Blue Diamond Item Pads — exact halfWidth=2.2m, length=5.2m (±2.6m)
    const itemClusters = Math.max(4, Math.round(len / 520));
    for (let i = 0; i < itemClusters; i++) {
      const s = GameMath.posMod(((i + 0.48) / itemClusters) * len, len);
      if (s < 95 || s > len - 75 || nearGap(s, 40)) continue;
      const offset = Math.min(hw - 4.2, 4.4);
      itemPads.push({
        id: i * 2,
        s,
        lateral: -offset * mSign,
        halfWidth: 2.2,
        length: 5.2,
      });
      itemPads.push({
        id: i * 2 + 1,
        s,
        lateral: offset * mSign,
        halfWidth: 2.2,
        length: 5.2,
      });
    }

    // 6. Collectible Synth Credits (Golden Crystals)
    const coinClusters = Math.max(4, Math.round(len / 520));
    let coinId = 0;
    for (let i = 0; i < coinClusters; i++) {
      const baseS = GameMath.posMod(((i + 0.20) / coinClusters) * len, len);
      if (baseS < 80 || baseS > len - 80 || nearGap(baseS, 30)) continue;
      const lane = (rand() * 2 - 1) * (hw - 4.5) * mSign;
      for (let k = 0; k < 4; k++) {
        const cs = GameMath.posMod(baseS + k * 14.0, len);
        if (nearGap(cs, 10)) continue;
        coins.push({
          id: coinId++,
          s: cs,
          lateral: lane,
          collected: false,
        });
      }
    }

    return { boostPads, energyStrips, itemPads, jumps, curlSpans, coins };
  }

  // Cache built TrackRuntime instances for instant track switching
  const trackCache = new Map();

  function buildTrack(trackIdOrDef, mirrored = false) {
    const def =
      typeof trackIdOrDef === 'string'
        ? TRACK_DEFS.find((t) => t.id === trackIdOrDef) || TRACK_DEFS[0]
        : trackIdOrDef;

    const key = `${def.id}_${mirrored ? 'M' : 'N'}`;
    if (trackCache.has(key)) {
      const cached = trackCache.get(key);
      for (const c of cached.coins) c.collected = false;
      return cached;
    }

    const builder = PathBuilder.fromCommands(def.commands, mirrored);
    const spline = new TrackSpline(builder.points, builder.rolls, {
      samplesPerSegment: 10,
      targetSpacing: 4.0,
      bankScale: 14.0,
      maxBank: 0.44,
    });

    const features = generateTrackFeatures(def, spline, mirrored);
    const theme = ZONE_THEMES[def.zone] || ZONE_THEMES.Neon;
    const len = spline.length;
    const halfWidth = def.width * 0.5;

    // Precompute normalized 2D minimap points (X, Z) in [0..1] preserving aspect ratio
    let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
    const step = Math.max(1, Math.floor(spline.frames.length / 180));
    const rawPts = [];
    for (let i = 0; i < spline.frames.length; i += step) {
      const p = spline.frames[i].position;
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.z < minZ) minZ = p.z;
      if (p.z > maxZ) maxZ = p.z;
      rawPts.push({ x: p.x, z: p.z, s: spline.frames[i].s });
    }
    const span = Math.max(1, Math.max(maxX - minX, maxZ - minZ));
    const cx = (minX + maxX) * 0.5;
    const cz = (minZ + maxZ) * 0.5;
    const minimapPts = rawPts.map((p) => ({
      u: 0.5 + (p.x - cx) / span,
      v: 0.5 - (p.z - cz) / span,
      s: p.s,
    }));

    const runtime = {
      def,
      theme,
      mirrored,
      spline,
      halfWidth,
      length: len,
      laps: def.laps,
      ...features,
      minimapPts,
      minimapBounds: { cx, cz, span },
      projectToMinimap(worldPos) {
        return {
          u: 0.5 + (worldPos.x - cx) / span,
          v: 0.5 - (worldPos.z - cz) / span,
        };
      },
      // Exact JumpGap.Contains(s, trackLength)
      containsGap(s) {
        const ws = GameMath.posMod(s, len);
        for (let i = 0; i < features.jumps.length; i++) {
          const jp = features.jumps[i];
          const d = GameMath.posMod(ws - jp.s, len);
          if (d < jp.length) return jp;
        }
        return null;
      },
      // Exact JumpGap.RampAt(s, trackLength) -> integrated 35m smooth cubic deck ramp (crest height = 1.2833m, slope = 0.11)
      maxRampLift(s) {
        const ws = GameMath.posMod(s, len);
        let best = 0;
        for (let i = 0; i < features.jumps.length; i++) {
          const jp = features.jumps[i];
          const rampStart = GameMath.posMod(jp.s - jp.rampLength, len);
          const d = GameMath.posMod(ws - rampStart, len);
          if (d >= 0 && d <= jp.rampLength) {
            const t = d / jp.rampLength;
            const lift = jp.rampHeight * t * t * t;
            if (lift > best) best = lift;
          }
        }
        return best;
      },
      rampSlopeAt(s) {
        const ws = GameMath.posMod(s, len);
        for (let i = 0; i < features.jumps.length; i++) {
          const jp = features.jumps[i];
          const rampStart = GameMath.posMod(jp.s - jp.rampLength, len);
          const d = GameMath.posMod(ws - rampStart, len);
          if (d >= 0 && d <= jp.rampLength) {
            const t = d / jp.rampLength;
            return jp.lipSlope * t * t;
          }
        }
        return 0;
      },
      // Exact TrackFeatures.CurlAt(s, trackLength) -> [0..maxCurl] smooth half-pipe/tube factor
      curlAt(s) {
        const ws = GameMath.posMod(s, len);
        let best = 0;
        for (let i = 0; i < features.curlSpans.length; i++) {
          const cs = features.curlSpans[i];
          const d = GameMath.posMod(ws - cs.sStart, len);
          if (d < cs.length) {
            let env = 1.0;
            if (d < cs.ramp) env = GameMath.smoothstep(d / cs.ramp);
            else if (d > cs.length - cs.ramp) env = GameMath.smoothstep((cs.length - d) / cs.ramp);
            const c = cs.maxCurl * env;
            if (c > best) best = c;
          }
        }
        return best;
      },
      // Unified exact surface resolver used identically by Track Mesh, Pads, Ships, and Camera!
      surfaceFrameAt(s, lateral = 0, lift = 0) {
        const f = spline.frameAt(s);
        const curl = runtime.curlAt(s);
        const rLift = runtime.maxRampLift(s);
        if (curl > 0.002) {
          return NL.CurlSurface.surfaceFrame(f, lateral, curl, halfWidth, lift + rLift);
        }
        return {
          position: {
            x: f.position.x + f.right.x * lateral + f.up.x * (lift + rLift),
            y: f.position.y + f.right.y * lateral + f.up.y * (lift + rLift),
            z: f.position.z + f.right.z * lateral + f.up.z * (lift + rLift),
          },
          forward: f.forward,
          up: f.up,
          right: f.right,
          angle: 0,
        };
      },
    };

    trackCache.set(key, runtime);
    return runtime;
  }

  function getTrackDef(id) {
    return TRACK_DEFS.find((t) => t.id === id) || TRACK_DEFS[0];
  }

  function getCup(id) {
    return CUPS.find((c) => c.id === id) || CUPS[0];
  }

  NL.ZONE_THEMES = ZONE_THEMES;
  NL.TRACK_DEFS = TRACK_DEFS;
  NL.CUPS = CUPS;
  NL.buildTrack = buildTrack;
  NL.getTrackDef = getTrackDef;
  NL.getCup = getCup;
})(typeof window !== 'undefined' ? window : globalThis);
