// Procedural ambient space drone: no audio files, starts only after a user touch.
let ctx = null, master = null, wanted = false;

function build() {
  ctx = new (window.AudioContext || window.webkitAudioContext)();
  master = ctx.createGain();
  master.gain.value = 0;
  master.connect(ctx.destination);
  for (const [f, g] of [[55, 0.05], [82.4, 0.035], [110.3, 0.02]]) {
    const o = ctx.createOscillator(), og = ctx.createGain(), lfo = ctx.createOscillator(), lg = ctx.createGain();
    o.type = 'sine'; o.frequency.value = f; og.gain.value = g;
    lfo.frequency.value = 0.05 + Math.random() * 0.08; lg.gain.value = g * 0.6;
    lfo.connect(lg).connect(og.gain);
    o.connect(og).connect(master);
    o.start(); lfo.start();
  }
  const len = ctx.sampleRate * 4, buf = ctx.createBuffer(1, len, ctx.sampleRate), d = buf.getChannelData(0);
  let last = 0;
  for (let i = 0; i < len; i++) { last = (last + 0.02 * (Math.random() * 2 - 1)) / 1.02; d[i] = last * 3; }
  const noise = ctx.createBufferSource(); noise.buffer = buf; noise.loop = true;
  const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 400;
  const ng = ctx.createGain(); ng.gain.value = 0.12;
  noise.connect(lp).connect(ng).connect(master);
  noise.start();
}

export function setAudio(on) {
  wanted = on;
  if (!ctx && !on) return;
  if (!ctx) build();
  if (on) ctx.resume();
  master.gain.setTargetAtTime(on ? 0.6 : 0, ctx.currentTime, 0.8);
}

// Browsers only allow audio after a gesture; retry on each touch until it runs.
export function touchAudio() {
  if (wanted && (!ctx || ctx.state !== 'running')) setAudio(true);
}
