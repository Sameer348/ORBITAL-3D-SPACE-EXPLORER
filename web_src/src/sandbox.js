import * as THREE from 'three';
import { step, collide, energy } from './physics.js';
import { bakeSurface } from './bake.js';
import { makeBody, makeSun, makeBlackHole, makeTrail, pushTrail, disposeBody, syncBodyShadows } from './objects.js';
import { glowMaterial, lights, MAX_LIGHTS } from './materials.js';

const SOFT2 = 0.01;
const STAR_COLOR = (t) => (t < 4000 ? [1.0, 0.6, 0.35] : t < 6500 ? [1.0, 0.9, 0.75] : [0.7, 0.82, 1.0]);

// Live N-body sandbox: owns the simulation state and one visual per body.
export class Sandbox {
  constructor(renderer, q, scene, send) {
    this.renderer = renderer; this.q = q; this.send = send;
    this.group = new THREE.Group();
    scene.add(this.group);
    this.bodies = []; this.vis = new Map(); this.surfaceCache = new Map();
    this.paused = false; this.timeScale = 4; this.trails = true; this.simTime = 0;
    this.collisions = 0; this.e0 = 0;
    this.flashes = [];
    this.preview = new THREE.Line(new THREE.BufferGeometry(), new THREE.LineDashedMaterial({ color: 0x9fe6ff, dashSize: 0.8, gapSize: 0.6, transparent: true, opacity: 0.85 }));
    this.arrow = new THREE.Line(new THREE.BufferGeometry(), new THREE.LineBasicMaterial({ color: 0xffd27a }));
    this.preview.frustumCulled = this.arrow.frustumCulled = false;
    this.preview.visible = this.arrow.visible = false;
    this.group.add(this.preview, this.arrow);
    this.launch = { kind: 'planet', mass: 1 };
    this.statsT = 0;
  }

  load(list) {
    for (const v of this.vis.values()) this.disposeVisual(v);
    this.vis.clear();
    this.bodies = list.map((b) => ({ ...b, y: b.y || 0, vy: b.vy || 0 }));
    for (const b of this.bodies) this.vis.set(b.id, this.makeVisual(b));
    // Keep baked surfaces that are still in use so live edits don't re-bake every body.
    const used = new Set([...this.vis.values()].map((v) => v.key));
    for (const [k, s] of this.surfaceCache) if (!used.has(k)) { s.targets.forEach((t) => t.dispose()); this.surfaceCache.delete(k); }
    this.simTime = 0; this.collisions = 0;
    this.e0 = energy(this.bodies, SOFT2);
  }

  makeVisual(b) {
    const group = new THREE.Group();
    let v;
    if (b.kind === 'star') {
      const s = makeSun(this.q, b.r, STAR_COLOR(b.temp || 5800));
      group.add(s.group);
      v = { group, sun: s, light: STAR_COLOR(b.temp || 5800) };
    } else if (b.kind === 'blackhole') {
      const h = makeBlackHole(b.r);
      group.add(h.group);
      v = { group, hole: h };
    } else {
      const look = b.vis || { style: 'rocky', seed: 1 };
      // Tiny bodies share one baked surface; bigger ones get their own look.
      const used = b.r < 0.45 ? { style: 'rocky', seed: 3, c1: [0.4, 0.37, 0.34], c2: [0.6, 0.56, 0.5] } : look;
      const key = b.r < 0.45 ? 'debris' : JSON.stringify(look);
      const q = { ...this.q, tex: Math.max(256, this.q.tex / 2) };
      let surf = this.surfaceCache.get(key);
      if (!surf) { surf = bakeSurface(this.renderer, used, b.r < 0.45 ? 256 : q.tex, q.oct); this.surfaceCache.set(key, surf); }
      const body = makeBody(this.renderer, q, used, 1, surf);
      body.root.scale.setScalar(b.r);
      body.tilt.rotation.z = (look.tilt || 0) * Math.PI / 180;
      group.add(body.root);
      v = { group, body, key, spinRate: b.spin ?? 0.4 };
    }
    v.trail = makeTrail(this.q.trail, b.kind === 'star' ? 0xffc46b : b.vis?.trail || 0x7fd8ff);
    this.group.add(group, v.trail.line);
    return v;
  }

  disposeVisual(v) {
    this.group.remove(v.group, v.trail.line);
    v.trail.line.geometry.dispose(); v.trail.line.material.dispose();
    if (v.body) disposeBody(v.body);
  }

  setTrails(on) { this.trails = on; for (const v of this.vis.values()) { v.trail.line.visible = on; if (!on) v.trail.n = 0; } }
  clearTrails() { for (const v of this.vis.values()) { v.trail.n = 0; v.trail.line.geometry.setDrawRange(0, 0); } }

  update(dt) {
    if (!this.paused) {
      const simDt = Math.min(dt, 0.05) * this.timeScale;
      let steps = Math.ceil(simDt / 0.004);
      steps = Math.min(steps, Math.max(4, Math.floor(160000 / Math.max(1, this.bodies.length ** 2))));
      const h = simDt / steps;
      for (let i = 0; i < steps; i++) {
        step(this.bodies, h, SOFT2);
        const ev = collide(this.bodies);
        for (const e of ev) this.onCollision(e);
      }
      this.simTime += simDt;
    }
    // Lights: brightest stars illuminate everything (up to MAX_LIGHTS).
    const stars = this.bodies.filter((b) => b.kind === 'star').sort((a, b) => b.m - a.m).slice(0, MAX_LIGHTS);
    lights.n.value = Math.max(1, stars.length);
    if (!stars.length) { lights.pos.value[0].set(400, 300, 200); lights.col.value[0].setRGB(0.9, 0.9, 1); }
    stars.forEach((s, i) => { lights.pos.value[i].set(s.x, s.y, s.z); lights.col.value[i].setRGB(...this.vis.get(s.id).light); });

    for (const b of this.bodies) {
      const v = this.vis.get(b.id);
      v.group.position.set(b.x, b.y, b.z);
      if (v.body) {
        v.body.root.scale.setScalar(b.r);
        v.body.spin.rotation.y += dt * v.spinRate;
        syncBodyShadows(v.body);
      }
      if (v.sun) { v.sun.mesh.scale.setScalar(b.r); v.sun.corona.scale.setScalar(b.r * 7); v.sun.halo.scale.setScalar(b.r * 14); }
      if (this.trails && !this.paused) pushTrail(v.trail, b.x, b.y, b.z);
    }
    for (const f of this.flashes) { f.t += dt; f.mesh.material.uniforms.uK.value = Math.max(0, 2.5 * (1 - f.t / 1.2)); f.mesh.scale.setScalar(f.size * (1 + f.t * 3)); }
    this.flashes = this.flashes.filter((f) => {
      if (f.t < 1.2) return true;
      this.group.remove(f.mesh); f.mesh.material.dispose(); return false;
    });
    this.statsT += dt;
    if (this.statsT > 0.5) {
      this.statsT = 0;
      const e = energy(this.bodies, SOFT2);
      this.send({ type: 'sandboxStats', bodies: this.bodies.length, collisions: this.collisions, time: this.simTime, energyDrift: this.e0 ? Math.abs((e - this.e0) / this.e0) : 0 });
    }
  }

  onCollision(e) {
    this.collisions++;
    const v = this.vis.get(e.absorbed.id);
    if (v) { this.disposeVisual(v); this.vis.delete(e.absorbed.id); }
    const flash = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glowMaterial([1.0, 0.7, 0.4], 2.5));
    flash.position.set(e.x, e.y, e.z);
    this.group.add(flash);
    this.flashes.push({ mesh: flash, t: 0, size: Math.max(2, e.absorbed.r * 8) });
    // Merges change total energy by design; re-baseline the drift meter.
    this.e0 = energy(this.bodies, SOFT2);
    if (e.absorbed.r > 0.3) this.send({ type: 'collision', a: e.survivor.name || e.survivor.id, b: e.absorbed.name || e.absorbed.id });
  }

  // Slingshot launch on the orbital plane (y = 0).
  planePoint(camera, x, y) {
    const ndc = new THREE.Vector2((x / innerWidth) * 2 - 1, -(y / innerHeight) * 2 + 1);
    const ray = new THREE.Raycaster(); ray.setFromCamera(ndc, camera);
    return ray.ray.intersectPlane(new THREE.Plane(new THREE.Vector3(0, 1, 0), 0), new THREE.Vector3());
  }
  toolDown(camera, x, y) { this.dragFrom = this.planePoint(camera, x, y); this.dragTo = this.dragFrom?.clone(); }
  toolMove(camera, x, y) {
    if (!this.dragFrom) return;
    const p = this.planePoint(camera, x, y);
    if (!p) return;
    this.dragTo = p;
    this.arrow.geometry.setFromPoints([this.dragFrom, this.dragFrom.clone().add(this.dragFrom.clone().sub(p))]);
    this.arrow.visible = true;
    this.predict();
  }
  toolUp() {
    if (!this.dragFrom) return;
    const b = this.launchBody();
    this.bodies.push(b); this.bodies._a = null;
    this.vis.set(b.id, this.makeVisual(b));
    this.e0 = energy(this.bodies, SOFT2);
    this.dragFrom = null; this.arrow.visible = this.preview.visible = false;
    this.send({ type: 'launched', kind: b.kind });
  }
  launchBody() {
    const v = this.dragFrom.clone().sub(this.dragTo).multiplyScalar(0.25);
    const k = this.launch.kind;
    const looks = ['rocky', 'mars', 'gas', 'ice', 'lava', 'earth'];
    const style = looks[Math.floor(Math.random() * looks.length)];
    const hue = new THREE.Color().setHSL(Math.random(), 0.5, 0.55);
    const base = { id: 'l' + Math.random().toString(36).slice(2, 9), x: this.dragFrom.x, y: 0, z: this.dragFrom.z, vx: v.x, vy: 0, vz: v.z };
    const m = this.launch.mass;
    if (k === 'star') return { ...base, name: 'Star', kind: 'star', m: 400 * m, r: 2.5 * Math.cbrt(m), temp: 3500 + Math.random() * 6000 };
    if (k === 'blackhole') return { ...base, name: 'Black hole', kind: 'blackhole', m: 2500 * m, r: 1.2 * Math.cbrt(m) };
    if (k === 'moon') return { ...base, name: 'Moon', kind: 'moon', m: 0.05 * m, r: 0.35 * Math.cbrt(m), vis: { style: 'rocky', seed: Math.random() * 20 } };
    return { ...base, name: 'Planet', kind: 'planet', m: m, r: 0.8 * Math.cbrt(m), vis: { style, seed: Math.random() * 20, tint: style !== 'earth', c1: [hue.r, hue.g, hue.b], c2: [hue.r * 0.8 + 0.2, hue.g * 0.8 + 0.2, hue.b * 0.8 + 0.2], c3: [hue.r * 0.6, hue.g * 0.6, hue.b * 0.6] } };
  }
  // Integrate a throwaway copy to draw where the launched body will go.
  predict() {
    const sim = this.bodies.map((b) => ({ ...b }));
    const nb = this.launchBody();
    sim.push(nb);
    const pts = [];
    for (let i = 0; i < 700; i++) {
      step(sim, 0.03, SOFT2);
      if (i % 4 === 0) pts.push(new THREE.Vector3(nb.x, nb.y, nb.z));
      if (sim.some((o) => o !== nb && Math.hypot(o.x - nb.x, o.z - nb.z) < o.r + nb.r)) break;
    }
    this.preview.geometry.setFromPoints(pts);
    this.preview.computeLineDistances();
    this.preview.visible = true;
  }

  centerOfMass() {
    let m = 0; const c = new THREE.Vector3();
    for (const b of this.bodies) { c.x += b.x * b.m; c.y += b.y * b.m; c.z += b.z * b.m; m += b.m; }
    return m ? c.divideScalar(m) : c;
  }
  heaviest() { return this.bodies.reduce((a, b) => (!a || b.m > a.m ? b : a), null); }
  extent() { return this.bodies.reduce((r, b) => Math.max(r, Math.hypot(b.x, b.z)), 20); }
}

