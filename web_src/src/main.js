import * as THREE from 'three';
import { EffectComposer } from 'three/examples/jsm/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/examples/jsm/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/examples/jsm/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/examples/jsm/postprocessing/OutputPass.js';
import { PROFILES, makeSky, makeShip } from './objects.js';
import { lights, time } from './materials.js';
import { SolarSystem } from './solar.js';
import { Sandbox } from './sandbox.js';
import { CameraRig } from './controls.js';
import { TOURS } from './tours.js';
import { setAudio, touchAudio } from './audio.js';
import { daysSinceJ2000 } from './physics.js';

const send = (msg) => {
  const s = JSON.stringify(msg);
  if (window.Bridge?.postMessage) window.Bridge.postMessage(s); else console.log('[bridge]', s);
};
const fail = (e) => send({ type: 'error', message: (e && e.stack ? `${e.name}: ${e.message}\n${e.stack}` : String(e)).slice(0, 1500) });
window.onerror = (m, src, line, col, err) => fail(err || `${m} @${line}`);
window.addEventListener('unhandledrejection', (e) => fail(e.reason));

const LEVELS = ['low', 'medium', 'high', 'ultra'];
// Highest profile this device has run without losing its GPU context (set when a context is lost).
const capKey = 'orbital.gpuCap';
const store = { get: (k) => { try { return localStorage.getItem(k); } catch { return null; } }, set: (k, v) => { try { localStorage.setItem(k, v); } catch { /* storage unavailable */ } } };
function pickProfile(level) {
  let pick = level;
  if (!PROFILES[pick]) {
    const cores = navigator.hardwareConcurrency || 4;
    const big = Math.min(screen.width, screen.height) >= 700;
    pick = cores >= 6 || big ? 'high' : 'medium';
  }
  const cap = LEVELS.indexOf(store.get(capKey));
  return cap >= 0 && LEVELS.indexOf(pick) > cap ? LEVELS[cap] : pick;
}

let state = null;

function boot({ bodies, quality = 'auto', settings = {} }) {
  if (state) return;
  const level = pickProfile(quality);
  const q = { ...PROFILES[level], name: level };
  const dpr = Math.min(devicePixelRatio || 1, q.pr);
  const renderer = new THREE.WebGLRenderer({ antialias: !q.bloom && q.msaa > 0, logarithmicDepthBuffer: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(dpr);
  renderer.setSize(innerWidth, innerHeight);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;
  document.body.prepend(renderer.domElement);
  // The GPU dropped us (out of memory or watchdog): remember a lower ceiling and restart once at it.
  renderer.domElement.addEventListener('webglcontextlost', (e) => {
    e.preventDefault();
    const lower = LEVELS[Math.max(0, LEVELS.indexOf(level) - 1)];
    send({ type: 'contextLost', quality: level, retry: lower !== level });
    if (lower !== level) { store.set(capKey, lower); location.reload(); }
  });

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(50, innerWidth / innerHeight, 0.01, 20000);
  let composer = null, bloom = null;
  if (q.bloom) {
    const rt = new THREE.WebGLRenderTarget(1, 1, { type: THREE.HalfFloatType, samples: q.msaa });
    composer = new EffectComposer(renderer, rt);
    composer.addPass(new RenderPass(scene, camera));
    bloom = new UnrealBloomPass(new THREE.Vector2(innerWidth * q.bloom, innerHeight * q.bloom), 0.85, 0.55, 0.82);
    composer.addPass(bloom);
    composer.addPass(new OutputPass());
    composer.setPixelRatio(dpr);
    composer.setSize(innerWidth, innerHeight);
  }

  const sky = makeSky(renderer, q);
  sky.stars.material.uniforms.uPR.value = dpr;
  scene.add(sky.group);
  const solar = new SolarSystem(renderer, q, bodies);
  scene.add(solar.group);
  const sandbox = new Sandbox(renderer, q, scene, send);
  sandbox.group.visible = false;
  const ship = makeShip();
  ship.visible = false;
  scene.add(ship);
  const shipLight = new THREE.DirectionalLight(0xffffff, 0.45);
  scene.add(shipLight);
  for (const o of [solar.comet?.tail, solar.galaxy.children[0]]) if (o) o.material.uniforms.uPR.value = dpr;

  const labels = document.getElementById('labels');
  const labelEls = new Map();
  for (const [id, e] of solar.bodies) {
    if (e.noPick && id !== 'belt') continue;
    const el = document.createElement('div');
    el.className = 'label' + (e.spec.type === 'moon' ? ' moon' : '');
    el.textContent = e.spec.name;
    labels.appendChild(el);
    labelEls.set(id, el);
  }

  const st = window.__orbital = state = {
    renderer, scene, camera, composer, bloom, sky, solar, sandbox, ship, q, level, dpr,
    mode: 'solar', days: daysSinceJ2000(Date.now()), speed: 1, paused: false,
    labels: settings.labels ?? true, selected: null, focused: null, tour: null, sleeping: false,
    autoQuality: quality === 'auto', fpsFrames: 0, fpsTime: 0, dateT: 0, frames: 0,
  };
  solar.setOrbitsVisible(settings.orbits ?? true);
  if (settings.audio) setAudio(true);

  const project = (v) => {
    const p = v.clone().project(camera);
    return { x: (p.x + 1) / 2 * innerWidth, y: (1 - p.y) / 2 * innerHeight, behind: p.z > 1 };
  };
  const pick = (x, y) => {
    let best = null, bestD = Infinity;
    const list = st.mode === 'solar' ? solar.pickables() : sandbox.bodies.map((b) => ({ id: b.id, pos: new THREE.Vector3(b.x, b.y, b.z), radius: b.r }));
    for (const it of list) {
      const s = project(it.pos);
      if (s.behind) continue;
      // A moon drawn on top of its planet (seen from afar) must not steal the planet's tap.
      if (it.parentPos) { const ps = project(it.parentPos); if (Math.hypot(ps.x - s.x, ps.y - s.y) < 36) continue; }
      const pxR = it.radius / (camera.position.distanceTo(it.pos) * Math.tan(camera.fov * Math.PI / 360)) * innerHeight / 2;
      const d = Math.hypot(s.x - x, s.y - y);
      if (d < Math.max(28, pxR * 1.2) && d - pxR < bestD) { best = it.id; bestD = d - pxR; }
    }
    return best;
  };

  st.rig = new CameraRig(camera, renderer.domElement, {
    interact: () => { touchAudio(); if (st.rig.autoRotate && !st.tour) st.rig.autoRotate = 0; },
    tap: (x, y) => { const id = pick(x, y); st.selected = id; send({ type: 'selected', id, mode: st.mode }); },
    doubleTap: (x, y) => { const id = pick(x, y); if (id) { focus(id); send({ type: 'focused', id, mode: st.mode }); } },
    arrived: () => { if (st.tour) st.tour.holding = true; },
    toolDown: (x, y) => sandbox.toolDown(camera, x, y),
    toolMove: (x, y) => sandbox.toolMove(camera, x, y),
    toolUp: () => sandbox.toolUp(),
  });

  function focus(id, { close = false, orbit = false, dist, theta, phi, duration } = {}) {
    if (st.mode === 'sandbox') {
      const b = sandbox.bodies.find((o) => o.id === id);
      if (!b) return;
      const ref = b;
      st.rig.flyTo(() => new THREE.Vector3(ref.x, ref.y, ref.z), dist ?? Math.max(b.r * 8, 4), { duration: duration ?? 1.4 });
      st.focused = id;
      return;
    }
    const e = solar.bodies.get(id);
    if (!e) return;
    st.focused = id;
    st.rig.minDist = Math.max(0.05, e.radius * 1.15);
    // Portrait screens are narrow: back off so the whole world fits across.
    st.rig.flyTo(e.world, dist ?? e.focusDist * (close ? 0.6 : 1) * Math.max(1, 0.8 / camera.aspect), { theta, phi, duration: duration ?? 2.2 });
    st.rig.autoRotate = orbit ? 0.12 : 0;
  }

  function setMode(mode) {
    st.mode = mode;
    solar.group.visible = mode === 'solar';
    sandbox.group.visible = mode === 'sandbox';
    labels.style.display = mode === 'solar' && st.labels ? '' : 'none';
    st.rig.tool = 'camera';
    st.rig.minDist = 0.2;
    if (mode === 'solar') { lights.n.value = 1; lights.pos.value[0].set(0, 0, 0); lights.col.value[0].setRGB(1, 0.97, 0.92); }
  }

  function view(preset) {
    st.tour = null; ship.visible = false;
    st.rig.minDist = 0.2;
    if (preset === 'home') {
      st.rig.flyTo(() => new THREE.Vector3(0, 0, 0), 150, { theta: 0.9, phi: 1.2, duration: 2.5, follow: false });
      st.rig.autoRotate = 0.035;
    } else {
      st.rig.flyTo(() => new THREE.Vector3(0, 0, 0), 330, { theta: 0.6, phi: 0.95, duration: 2.2, follow: false });
      st.rig.autoRotate = 0;
    }
    st.focused = null;
  }

  function startTour(id, withShip) {
    const steps = TOURS[id];
    if (!steps) return;
    setMode('solar');
    st.tour = { id, steps, i: -1, holding: false, hold: 0, paused: false, ship: !!withShip };
    ship.visible = !!withShip;
    nextStep();
  }
  function nextStep() {
    const t = st.tour;
    t.i++;
    if (t.i >= t.steps.length) { st.tour = null; ship.visible = false; st.rig.autoRotate = 0.03; send({ type: 'tourEnd' }); return; }
    const s = t.steps[t.i];
    if (s.date) st.days = daysSinceJ2000(s.date);
    const e = solar.bodies.get(s.id);
    t.holding = false; t.hold = 0;
    st.rig.minDist = 0.05;
    st.rig.flyTo(e.world, s.dist ?? e.focusDist * (s.d ?? 1), { theta: s.th ?? st.rig.theta + 0.7, phi: s.ph, duration: s.fly ?? 3, interruptible: false });
    st.rig.autoRotate = 0.08;
    st.focused = s.id;
    send({ type: 'tourStep', index: t.i, count: t.steps.length, title: s.title, text: s.text, id: s.id });
  }

  window.Orbital.handle = (c) => {
    switch (c.type) {
      case 'mode': setMode(c.mode); st.shiftY = 0; applyShift(); break;
      case 'view': setMode('solar'); view(c.preset); break;
      case 'focus': if (c.mode && c.mode !== st.mode) setMode(c.mode); st.tour = null; ship.visible = false; focus(c.id, c); break;
      case 'select': st.selected = c.id; break;
      case 'reset':
        st.tour = null; ship.visible = false; st.focused = null;
        if (st.mode === 'sandbox') st.rig.flyTo(() => sandbox.centerOfMass(), sandbox.extent() * 2.6 * Math.max(1, 0.8 / camera.aspect), { phi: 0.75, follow: false });
        else st.rig.reset(260);
        st.rig.autoRotate = 0;
        break;
      case 'free': st.rig.target.copy(st.rig.currentTarget()); st.rig.offset.set(0, 0, 0); st.rig.follow = null; st.focused = null; break;
      case 'orbitView': st.rig.autoRotate = c.on ? 0.12 : 0; break;
      case 'time':
        if (c.speed !== undefined) st.speed = c.speed;
        if (c.paused !== undefined) st.paused = c.paused;
        if (c.date !== undefined) st.days = daysSinceJ2000(c.date);
        break;
      case 'settings':
        if (c.labels !== undefined) { st.labels = c.labels; labels.style.display = st.mode === 'solar' && st.labels ? '' : 'none'; }
        if (c.orbits !== undefined) solar.setOrbitsVisible(c.orbits);
        if (c.audio !== undefined) setAudio(c.audio);
        break;
      case 'sandbox': {
        setMode('sandbox');
        if (!c.keepCamera) { st.shiftY = Math.min(0.4, Math.max(0, +c.shiftY || 0)); applyShift(); }
        sandbox.load(c.bodies || []);
        sandbox.timeScale = c.timeScale ?? sandbox.timeScale;
        sandbox.paused = false;
        if (!c.keepCamera) {
          const ext = sandbox.extent();
          st.rig.flyTo(() => new THREE.Vector3(), Math.max(30, ext * 2.4) * Math.max(1, 0.8 / camera.aspect), { theta: 0.5, phi: c.phi ?? 0.85, duration: 1.6, follow: false });
        }
        st.rig.autoRotate = c.orbit ? 0.05 : 0;
        break;
      }
      case 'sandboxCtl':
        if (c.paused !== undefined) sandbox.paused = c.paused;
        if (c.timeScale !== undefined) sandbox.timeScale = c.timeScale;
        if (c.trails !== undefined) sandbox.setTrails(c.trails);
        if (c.clearTrails) sandbox.clearTrails();
        if (c.tool) st.rig.tool = c.tool;
        if (c.launchKind) sandbox.launch.kind = c.launchKind;
        if (c.launchMass) sandbox.launch.mass = c.launchMass;
        break;
      case 'tour': startTour(c.id, c.ship); break;
      case 'tourCtl':
        if (!st.tour) break;
        if (c.action === 'pause') st.tour.paused = true;
        if (c.action === 'resume') st.tour.paused = false;
        if (c.action === 'next') nextStep();
        if (c.action === 'ship') { st.tour.ship = !st.tour.ship; ship.visible = st.tour.ship; }
        if (c.action === 'stop') { st.tour = null; ship.visible = false; st.rig.autoRotate = 0; }
        break;
      case 'sleep': st.sleeping = !!c.value; if (!st.sleeping) { last = performance.now(); requestAnimationFrame(loop); } break;
    }
  };

  // Shifts the rendered scene up by a fraction of the screen, for screens whose bottom half is a panel.
  const applyShift = () => {
    if (st.shiftY) camera.setViewOffset(innerWidth, innerHeight, 0, innerHeight * st.shiftY, innerWidth, innerHeight);
    else camera.clearViewOffset();
  };
  addEventListener('resize', () => {
    camera.aspect = innerWidth / innerHeight; applyShift(); camera.updateProjectionMatrix();
    renderer.setSize(innerWidth, innerHeight);
    composer?.setSize(innerWidth, innerHeight);
  });

  const shipFwd = new THREE.Vector3(), prevCam = new THREE.Vector3();
  let last = performance.now();
  let loopErrors = 0;
  function loop(now) {
    if (st.sleeping) return;
    requestAnimationFrame(loop);
    try { frame(now); } catch (e) { if (loopErrors++ < 3) fail(e); }
  }
  function frame(now) {
    const dt = Math.min(0.1, (now - last) / 1000);
    last = now;
    time.value += dt;
    if (st.mode === 'solar') {
      if (!st.paused) st.days += dt * st.speed;
      solar.update(dt, st.days, st.paused ? 0 : st.speed);
    } else sandbox.update(dt);

    const t = st.tour;
    if (t && t.holding && !t.paused) { t.hold += dt; if (t.hold >= t.steps[t.i].hold) nextStep(); }
    prevCam.copy(camera.position);
    st.rig.update(dt);
    sky.group.position.copy(camera.position);
    if (ship.visible) {
      shipFwd.set(0, 0, -1).applyQuaternion(camera.quaternion);
      const k = st.rig.dist;
      ship.scale.setScalar(k * 0.06);
      ship.position.copy(camera.position).addScaledVector(shipFwd, k * 0.42).addScaledVector(new THREE.Vector3(0, 1, 0).applyQuaternion(camera.quaternion), -k * 0.09);
      ship.quaternion.copy(camera.quaternion);
      ship.rotateZ(Math.sin(time.value * 0.7) * 0.12);
      ship.userData.flame.material.uniforms.uK.value = 1.2 + Math.sin(time.value * 30) * 0.3;
      shipLight.position.set(0, 0, 0); shipLight.target = ship;
    }

    if (st.mode === 'solar' && st.labels) {
      for (const [id, el] of labelEls) {
        const e = solar.bodies.get(id);
        const w = e.world();
        const camD = camera.position.distanceTo(w);
        let show = camD < 2600;
        if (e.parent) show = camera.position.distanceTo(e.parent.world()) < e.parent.radius * 40;
        if (id === 'belt') show = camD < 140;
        const s = project(w);
        if (!show || s.behind || camD < e.radius * (id === st.focused ? 9 : 2.2)) { el.style.opacity = 0; continue; }
        el.style.opacity = id === st.selected || id === st.focused ? 1 : 0.72;
        el.classList.toggle('sel', id === st.selected);
        el.style.transform = `translate(${s.x.toFixed(1)}px, ${(s.y + 10).toFixed(1)}px) translateX(-50%)`;
      }
    }

    if (composer) composer.render(); else renderer.render(scene, camera);

    st.fpsFrames++; st.fpsTime += dt; st.dateT += dt;
    if (st.fpsTime >= 1) {
      const fps = st.fpsFrames / st.fpsTime;
      send({ type: 'fps', value: Math.round(fps), quality: st.level });
      // Adaptive resolution: trade pixels for frame rate in Auto mode.
      if (st.autoQuality) {
        const cur = renderer.getPixelRatio();
        const next = fps < 45 ? Math.max(1, cur - 0.25) : fps > 57 ? Math.min(st.dpr, cur + 0.25) : cur;
        if (next !== cur) { renderer.setPixelRatio(next); composer?.setPixelRatio(next); composer?.setSize(innerWidth, innerHeight); }
      }
      st.fpsFrames = 0; st.fpsTime = 0;
    }
    if (st.mode === 'solar' && st.dateT > 0.25) {
      st.dateT = 0;
      send({ type: 'date', ms: Math.round(st.days * 86400000 + Date.UTC(2000, 0, 1, 12)) });
    }
  }

  setMode('solar');
  st.rig.dist = 700; st.rig.phi = 0.9;
  view('home');
  requestAnimationFrame(loop);
  send({ type: 'ready', quality: level, maxTexture: renderer.capabilities.maxTextureSize });
}

const queue = [];
window.Orbital = {
  cmd(c) {
    if (typeof c === 'string') c = JSON.parse(c);
    if (c.type === 'init') {
      try { boot(c); } catch (e) {
        fail(e);
        // No WebGL context (GPU busy or out of memory): retry a few times, one quality level lower each time.
        let tries = 0;
        try { tries = +sessionStorage.getItem('orbital.retries') || 0; sessionStorage.setItem('orbital.retries', tries + 1); } catch { tries = 9; }
        if (tries < 3) {
          const cur = pickProfile(c.quality);
          store.set(capKey, LEVELS[Math.max(0, LEVELS.indexOf(cur) - 1)]);
          setTimeout(() => location.reload(), 1500);
        }
        return;
      }
      try { sessionStorage.removeItem('orbital.retries'); } catch { /* storage unavailable */ }
      queue.splice(0).forEach((x) => { try { window.Orbital.handle(x); } catch (e) { fail(e); } });
      return;
    }
    if (!state) { queue.push(c); return; }
    try { window.Orbital.handle(c); } catch (e) { fail(e); }
  },
  handle() {},
};
send({ type: 'loaded' });

// Standalone browser preview (no Flutter host): load data over HTTP.
if (!window.Bridge && location.protocol.startsWith('http')) {
  fetch('../data/bodies.json').then((r) => r.json()).then((d) => window.Orbital.cmd({ type: 'init', bodies: d.bodies, quality: new URLSearchParams(location.search).get('q') || 'auto' }));
}
