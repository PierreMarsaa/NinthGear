// Application entry point bootstrapping WebGL NiteloreGame + NiteloreUI
(function (global) {
  'use strict';

  window.addEventListener('DOMContentLoaded', () => {
    const canvas = document.getElementById('game-canvas');
    const ui = new NL.NiteloreUI();
    const game = new NL.NiteloreGame(canvas, ui);
    global.__nitelore = game; // Expose for inspection & automated tests
    ui.bind(game);
    game.start();
  });
})(typeof window !== 'undefined' ? window : globalThis);
