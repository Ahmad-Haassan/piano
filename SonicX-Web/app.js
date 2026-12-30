(() => {
  // Exact frequency table & note names matching SonicX.asm (Octaves 3, 4, 5)
  const FREQ_TABLE = {
    3: [131, 139, 147, 156, 165, 175, 185, 196, 208, 220, 233, 247, 262],
    4: [262, 277, 294, 311, 330, 349, 370, 392, 415, 440, 466, 494, 523],
    5: [523, 554, 587, 622, 659, 698, 740, 784, 831, 880, 932, 988, 1047],
  };

  const NOTE_NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B', 'C'];
  const KEY_MAP = {
    a: 0, w: 1, s: 2, e: 3, d: 4, f: 5, t: 6, g: 7, y: 8, h: 9, u: 10, j: 11, k: 12,
  };

  const MODE_LABELS = {
    grand: 'Grand Acoustic',
    rhodes: 'Electric Rhodes',
    pcspeaker: '8086 PC Speaker',
    felt: 'Warm Felt',
  };

  // Exact preset arrays from SonicX.asm
  const PRESETS = {
    1: {
      notes: [0,0,7,7,9,9,7,5,5,4,4,2,2,0, 7,7,5,5,4,4,2, 7,7,5,5,4,4,2, 0,0,7,7,9,9,7,5,5,4,4,2,2,0],
      durs:  [250,250,250,250,250,250,500, 250,250,250,250,250,250,500, 250,250,250,250,250,250,500, 250,250,250,250,250,250,500, 250,250,250,250,250,250,500, 250,250,250,250,250,250,500],
    },
    2: {
      notes: [4,4,4,4,4,4,4,7,0,2,4, 5,5,5,5,5,4,4,4,4,2,2,4,2,7],
      durs:  [220,220,440, 220,220,440, 220,220,300,150,500, 220,220,220,220, 220,220,220,220, 220,220,220,220, 440,500],
    },
    3: {
      notes: [4,4,5,7,7,5,4,2,0,0,2,4,4,2,2, 4,4,5,7,7,5,4,2,0,0,2,4,2,0,0],
      durs:  [250,250,250,250, 250,250,250,250, 250,250,250,250, 350,150,500, 250,250,250,250, 250,250,250,250, 250,250,250,250, 350,150,500],
    },
  };

  const MAX_NOTES = 64;

  const state = {
    mode: 'grand',
    octave: 4,
    dur: 200,
    soundOn: true,
    recActive: false,
    recorded: [],
    compMode: false,
    composed: [],
    playing: false,
    playAbort: false,
    metActive: false,
    bpm: 120,
    metTimer: null,
  };

  let audioCtx = null;
  function getAudioCtx() {
    if (!audioCtx) {
      audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    }
    if (audioCtx.state === 'suspended') {
      audioCtx.resume();
    }
    return audioCtx;
  }

  // Synthesize a note according to active Piano Mode
  function playTone(freq, durationMs) {
    if (!state.soundOn) return;
    const ctx = getAudioCtx();
    const now = ctx.currentTime;
    const durSec = durationMs / 1000;

    const master = ctx.createGain();
    master.connect(ctx.destination);

    if (state.mode === 'pcspeaker') {
      // Authentic 8086 PIT Channel 2 Mode 3 square wave
      const osc = ctx.createOscillator();
      osc.type = 'square';
      osc.frequency.setValueAtTime(freq, now);
      master.gain.setValueAtTime(0.001, now);
      master.gain.linearRampToValueAtTime(0.11, now + 0.006);
      master.gain.setValueAtTime(0.11, now + Math.max(0.01, durSec - 0.01));
      master.gain.exponentialRampToValueAtTime(0.0001, now + durSec);
      osc.connect(master);
      osc.start(now);
      osc.stop(now + durSec + 0.01);
      return;
    }

    if (state.mode === 'rhodes') {
      const osc1 = ctx.createOscillator();
      const osc2 = ctx.createOscillator();
      osc1.type = 'sine';
      osc2.type = 'triangle';
      osc1.frequency.setValueAtTime(freq, now);
      osc2.frequency.setValueAtTime(freq * 2, now);
      const g2 = ctx.createGain();
      g2.gain.setValueAtTime(0.16, now);
      g2.gain.exponentialRampToValueAtTime(0.001, now + Math.min(durSec, 0.22));
      osc1.connect(master);
      osc2.connect(g2);
      g2.connect(master);
      master.gain.setValueAtTime(0.001, now);
      master.gain.linearRampToValueAtTime(0.28, now + 0.008);
      master.gain.exponentialRampToValueAtTime(0.0008, now + durSec + 0.35);
      osc1.start(now);
      osc2.start(now);
      osc1.stop(now + durSec + 0.38);
      osc2.stop(now + durSec + 0.38);
      return;
    }

    // Grand Acoustic or Warm Felt
    const filter = ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.setValueAtTime(state.mode === 'felt' ? 950 : 2800, now);
    filter.connect(master);

    const osc1 = ctx.createOscillator();
    const osc2 = ctx.createOscillator();
    osc1.type = 'triangle';
    osc2.type = 'sawtooth';
    osc1.frequency.setValueAtTime(freq, now);
    osc2.frequency.setValueAtTime(freq * 2, now);

    const g2 = ctx.createGain();
    g2.gain.setValueAtTime(state.mode === 'felt' ? 0.05 : 0.12, now);
    osc1.connect(filter);
    osc2.connect(g2);
    g2.connect(filter);

    master.gain.setValueAtTime(0.001, now);
    master.gain.linearRampToValueAtTime(0.32, now + 0.01);
    master.gain.exponentialRampToValueAtTime(0.0008, now + durSec + (state.mode === 'felt' ? 0.25 : 0.45));

    osc1.start(now);
    osc2.start(now);
    osc1.stop(now + durSec + 0.48);
    osc2.stop(now + durSec + 0.48);
  }

  function playMetronomeClick() {
    if (!state.soundOn) return;
    const ctx = getAudioCtx();
    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = 'square';
    osc.frequency.setValueAtTime(1000, now);
    g.gain.setValueAtTime(0.12, now);
    g.gain.exponentialRampToValueAtTime(0.0001, now + 0.03);
    osc.connect(g);
    g.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + 0.035);
  }

  // DOM helpers
  const $ = (sel) => document.querySelector(sel);
  const $$ = (sel) => Array.from(document.querySelectorAll(sel));

  function updateUI() {
    $('#stat-octave').textContent = state.octave;
    $('#stat-dur').textContent = `${state.dur} ms`;
    $('#stat-bpm').textContent = `${state.bpm} BPM`;
    $('#stat-mode-label').textContent = MODE_LABELS[state.mode];

    const recBadge = $('#rec-badge');
    recBadge.textContent = `REC: ${state.recActive ? 'ON' : 'OFF'} (${state.recorded.length}/${MAX_NOTES})`;
    recBadge.classList.toggle('active-rec', state.recActive);

    const playBadge = $('#play-badge');
    playBadge.textContent = `PLAY: ${state.playing ? 'ON' : 'IDLE'}`;
    playBadge.classList.toggle('active-play', state.playing);

    const compBadge = $('#comp-badge');
    compBadge.textContent = `COMPOSER: ${state.compMode ? `ON (${state.composed.length}/${MAX_NOTES})` : 'OFF'}`;
    compBadge.classList.toggle('active-comp', state.compMode);

    $('#btn-rec').classList.toggle('is-on', state.recActive);
    $('#btn-comp').classList.toggle('is-on', state.compMode);
    $('#btn-metro').classList.toggle('is-on', state.metActive);

    const sndBtn = $('#btn-sound-toggle');
    sndBtn.textContent = `Sound: ${state.soundOn ? 'ON' : 'OFF'}`;
    sndBtn.classList.toggle('on', state.soundOn);

    renderComposerNotes();
  }

  function renderComposerNotes() {
    const list = $('#composer-notes-list');
    if (state.composed.length === 0) {
      list.innerHTML = '<span class="empty-score">No notes composed yet. Turn on Composer (C) and press piano keys.</span>';
      return;
    }
    list.innerHTML = state.composed
      .map((item, idx) => {
        const oct = item.note === 12 ? item.octave + 1 : item.octave;
        return `<span class="note-chip">${idx + 1}. ${NOTE_NAMES[item.note]}${oct} (${item.dur}ms)</span>`;
      })
      .join('');
  }

  function highlightKey(noteIdx, on) {
    const keyEl = $(`.key[data-note="${noteIdx}"]`);
    if (keyEl) keyEl.classList.toggle('active', on);
  }

  function triggerNote(noteIdx, octave = state.octave, dur = state.dur, record = true) {
    const freq = FREQ_TABLE[octave][noteIdx];
    const displayOct = noteIdx === 12 ? octave + 1 : octave;
    const divisor = Math.floor(1193180 / freq);

    $('#stat-note').textContent = `${NOTE_NAMES[noteIdx]}${displayOct}`;
    $('#stat-freq').textContent = `${freq} Hz`;
    $('#stat-pit').textContent = `${divisor} (${divisor.toString(16).toUpperCase().padStart(4, '0')}h)`;

    highlightKey(noteIdx, true);
    playTone(freq, dur);
    setTimeout(() => highlightKey(noteIdx, false), Math.min(dur, 280));

    if (record) {
      if (state.compMode && state.composed.length < MAX_NOTES) {
        state.composed.push({ note: noteIdx, octave, dur });
        updateUI();
      } else if (state.recActive) {
        if (state.recorded.length < MAX_NOTES) {
          state.recorded.push({ note: noteIdx, octave, dur });
          if (state.recorded.length >= MAX_NOTES) state.recActive = false;
          updateUI();
        }
      }
    }
  }

  const sleep = (ms) => new Promise((res) => setTimeout(res, ms));

  async function playSequence(items, gapMs = 40) {
    if (items.length === 0 || state.playing) return;
    state.playing = true;
    state.playAbort = false;
    updateUI();

    for (const item of items) {
      if (state.playAbort) break;
      triggerNote(item.note, item.octave, item.dur, false);
      await sleep(item.dur + gapMs);
    }

    state.playing = false;
    state.playAbort = false;
    $$('.preset-btn').forEach((b) => b.classList.remove('playing'));
    updateUI();
  }

  function stopAll() {
    state.recActive = false;
    state.playAbort = true;
    state.playing = false;
    if (state.metActive) toggleMetronome();
    updateUI();
  }

  function toggleMetronome() {
    state.metActive = !state.metActive;
    if (state.metTimer) {
      clearInterval(state.metTimer);
      state.metTimer = null;
    }
    if (state.metActive) {
      const intervalMs = Math.round(60000 / state.bpm);
      const tick = () => {
        const lamp = $('#met-lamp');
        lamp.classList.add('beat');
        playMetronomeClick();
        setTimeout(() => lamp.classList.remove('beat'), 90);
      };
      tick();
      state.metTimer = setInterval(tick, intervalMs);
    }
    updateUI();
  }

  function setBpm(val) {
    state.bpm = Math.max(60, Math.min(180, val));
    $('#bpm-slider').value = state.bpm;
    if (state.metActive) {
      toggleMetronome();
      toggleMetronome();
    }
    updateUI();
  }

  // Event Wiring
  $$('.mode-pill').forEach((btn) => {
    btn.addEventListener('click', () => {
      $$('.mode-pill').forEach((b) => b.classList.remove('active'));
      btn.classList.add('active');
      state.mode = btn.dataset.mode;
      updateUI();
    });
  });

  $$('.key').forEach((keyEl) => {
    keyEl.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      triggerNote(Number(keyEl.dataset.note));
    });
  });

  $('#btn-oct-down').addEventListener('click', () => {
    if (state.octave > 3) { state.octave--; updateUI(); }
  });
  $('#btn-oct-up').addEventListener('click', () => {
    if (state.octave < 5) { state.octave++; updateUI(); }
  });
  $('#btn-dur-down').addEventListener('click', () => {
    if (state.dur > 50) { state.dur -= 50; updateUI(); }
  });
  $('#btn-dur-up').addEventListener('click', () => {
    if (state.dur < 600) { state.dur += 50; updateUI(); }
  });
  $('#btn-sound-toggle').addEventListener('click', () => {
    state.soundOn = !state.soundOn;
    updateUI();
  });

  $('#btn-rec').addEventListener('click', () => {
    state.compMode = false;
    state.recorded = [];
    state.recActive = true;
    updateUI();
  });
  $('#btn-stop').addEventListener('click', stopAll);
  $('#btn-play').addEventListener('click', () => {
    if (state.compMode) playSequence(state.composed);
    else playSequence(state.recorded);
  });
  $('#btn-comp').addEventListener('click', () => {
    state.recActive = false;
    state.compMode = !state.compMode;
    updateUI();
  });
  $('#btn-metro').addEventListener('click', toggleMetronome);
  $('#btn-reset').addEventListener('click', () => {
    stopAll();
    state.octave = 4;
    state.dur = 200;
    state.soundOn = true;
    state.recorded = [];
    state.composed = [];
    state.compMode = false;
    setBpm(120);
    $('#stat-note').textContent = '--';
    $('#stat-freq').textContent = '0 Hz';
    $('#stat-pit').textContent = '----';
    updateUI();
  });

  $('#btn-comp-undo').addEventListener('click', () => {
    state.composed.pop();
    updateUI();
  });
  $('#btn-comp-clear').addEventListener('click', () => {
    state.composed = [];
    updateUI();
  });
  $('#btn-comp-play').addEventListener('click', () => playSequence(state.composed));

  $('#bpm-slider').addEventListener('input', (e) => setBpm(Number(e.target.value)));
  $('#btn-bpm-down').addEventListener('click', () => setBpm(state.bpm - 10));
  $('#btn-bpm-up').addEventListener('click', () => setBpm(state.bpm + 10));

  $$('.preset-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      const id = btn.dataset.preset;
      const p = PRESETS[id];
      if (!p) return;
      $$('.preset-btn').forEach((b) => b.classList.remove('playing'));
      btn.classList.add('playing');
      const seq = p.notes.map((n, i) => ({ note: n, octave: state.octave, dur: p.durs[i] }));
      playSequence(seq, 35);
    });
  });

  // Keyboard shortcuts matching SonicX.asm
  window.addEventListener('keydown', (e) => {
    if (e.repeat || e.target.tagName === 'INPUT') return;
    const k = e.key.toLowerCase();
    if (k in KEY_MAP) {
      triggerNote(KEY_MAP[k]);
    } else if (e.key === '+' || e.key === '=') {
      if (state.octave < 5) { state.octave++; updateUI(); }
    } else if (e.key === '-' || e.key === '_') {
      if (state.octave > 3) { state.octave--; updateUI(); }
    } else if (e.key === '[') {
      if (state.dur > 50) { state.dur -= 50; updateUI(); }
    } else if (e.key === ']') {
      if (state.dur < 600) { state.dur += 50; updateUI(); }
    } else if (k === 'm') {
      state.soundOn = !state.soundOn; updateUI();
    } else if (k === 'r') {
      $('#btn-rec').click();
    } else if (k === 'x' || e.key === 'Escape') {
      stopAll();
    } else if (k === 'p') {
      $('#btn-play').click();
    } else if (k === 'c') {
      $('#btn-comp').click();
    } else if (k === 'n') {
      toggleMetronome();
    } else if (e.key === ',') {
      setBpm(state.bpm - 10);
    } else if (e.key === '.') {
      setBpm(state.bpm + 10);
    } else if (e.key === '1' || e.key === '2' || e.key === '3') {
      $(`.preset-btn[data-preset="${e.key}"]`)?.click();
    } else if (k === 'v') {
      $('#btn-reset').click();
    } else if (e.key === 'Backspace' && state.compMode) {
      e.preventDefault();
      state.composed.pop();
      updateUI();
    } else if (k === 'z' && state.compMode) {
      state.composed = [];
      updateUI();
    } else if (e.key === 'Enter' && state.compMode) {
      playSequence(state.composed);
    }
  });

  // SonicX.asm Code Vault
  const fullAsm = window.SONICX_ASM || '; SonicX.asm source not loaded.';
  const codeEl = $('#asm-code-display');

  function extractSection(section) {
    if (section === 'all') return fullAsm;
    const markers = {
      sound: '; SOUND ENGINE (PC SPEAKER + PIT 8253/8254)',
      vga: '; GRAPHICAL PROCEDURES',
      input: '; KEYBOARD & MOUSE INPUT',
      features: '; FEATURE PROCEDURES',
    };
    const nextMarkers = {
      sound: '; KEYBOARD & MOUSE INPUT',
      vga: '; TEXT PRINTING HELPERS',
      input: '; FEATURE PROCEDURES',
      features: 'END',
    };
    const start = fullAsm.indexOf(markers[section]);
    const end = fullAsm.indexOf(nextMarkers[section]);
    if (start === -1) return fullAsm;
    return fullAsm.slice(start, end === -1 ? undefined : end).trim();
  }

  function renderAsm(section) {
    const text = extractSection(section);
    codeEl.textContent = text;
  }

  $$('.code-filter-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      $$('.code-filter-btn').forEach((b) => b.classList.remove('active'));
      btn.classList.add('active');
      renderAsm(btn.dataset.section);
    });
  });

  $('#btn-copy-asm').addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(codeEl.textContent);
      const b = $('#btn-copy-asm');
      b.textContent = 'Copied!';
      setTimeout(() => { b.textContent = 'Copy Code'; }, 1400);
    } catch {
      // Clipboard blocked in restricted contexts
    }
  });

  $('#btn-download-asm').addEventListener('click', () => {
    const blob = new Blob([fullAsm], { type: 'text/plain' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'SonicX.asm';
    a.click();
    URL.revokeObjectURL(url);
  });

  renderAsm('all');
  updateUI();
})();
