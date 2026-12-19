import * as THREE from 'three';
import { orbitPosition } from './physics.js';
import { makeBody, makeSun, makeBelt, makeComet, updateComet, makeGalaxy, makeBlackHole, syncBodyShadows, visRadius, visDistance } from './objects.js';

const tmp = new THREE.Vector3();
const DEG = Math.PI / 180;

function compress([x, y, z]) {
  const r = Math.hypot(x, y, z);
  return r === 0 ? new THREE.Vector3() : new THREE.Vector3(x, y, z).multiplyScalar(visDistance(r) / r);
}

export class SolarSystem {
  constructor(renderer, q, data) {
    this.group = new THREE.Group();
    this.bodies = new Map(); // id -> {spec, body, world()}
    this.labels = [];
    const sunSpec = data.find((b) => b.id === 'sun');
    this.sun = makeSun(q, sunSpec.vis.radius);
    this.group.add(this.sun.group);
    this.bodies.set('sun', { spec: sunSpec, radius: sunSpec.vis.radius, world: () => new THREE.Vector3(), focusDist: sunSpec.vis.radius * 5 });

    this.orbitLines = new THREE.Group();
    this.group.add(this.orbitLines);
    for (const s of data.filter((b) => b.type === 'planet' || b.type === 'dwarf')) this.addPlanet(renderer, q, s);
    for (const s of data.filter((b) => b.type === 'moon')) this.addMoon(renderer, q, s);
    // Largest moon per planet casts eclipse shadows on it.
    for (const [, e] of this.bodies) if (e.parent && (!e.parent.bigMoon || e.radius > e.parent.bigMoon.radius)) e.parent.bigMoon = e;

    const belt = makeBelt(q.belt, visDistance(2.15), visDistance(3.3));
    this.belt = belt;
    this.group.add(belt);
    this.bodies.set('belt', { spec: { id: 'belt', name: 'Asteroid Belt' }, radius: 2, world: () => new THREE.Vector3(visDistance(2.7), 0, 0).applyAxisAngle(new THREE.Vector3(0, 1, 0), belt.rotation.y + 0.8), focusDist: 7, noPick: true });

    const cSpec = data.find((b) => b.type === 'comet');
    if (cSpec) {
      this.comet = makeComet(q);
      this.cometSpec = cSpec;
      this.group.add(this.comet.group, this.comet.tail);
      this.addOrbitLine(cSpec.orbit, 0x7fc8ff, 0.12, 1024);
      this.bodies.set(cSpec.id, { spec: cSpec, radius: 0.3, world: () => this.comet.group.position.clone(), focusDist: 6 });
    }
    this.galaxy = makeGalaxy(q.galaxy);
    this.galaxy.position.set(-2600, 1100, -4300);
    this.galaxy.rotation.set(0.9, 0.3, 0.4);
    this.blackHole = makeBlackHole(8);
    this.blackHole.group.position.set(3400, -600, 2600);
    this.group.add(this.galaxy, this.blackHole.group);
    this.bodies.set('galaxy', { spec: { id: 'galaxy', name: 'Spiral Galaxy' }, radius: 600, world: () => this.galaxy.position.clone(), focusDist: 1700, noPick: true });
    this.bodies.set('blackhole', { spec: { id: 'blackhole', name: 'Black Hole' }, radius: 8, world: () => this.blackHole.group.position.clone(), focusDist: 70, noPick: true });

    this.pointLight = new THREE.PointLight(0xfff2e0, 1.3, 0, 0);
    this.group.add(this.pointLight, new THREE.AmbientLight(0x223040, 0.35));
  }

  addOrbitLine(o, color, opacity, n = 256) {
    const pts = [];
    for (let i = 0; i <= n; i++) {
      // Sample by mean anomaly so eccentric orbits get points spread evenly in time.
      pts.push(compress(orbitPosition({ ...o, L0: o.peri }, (i / n) * o.period)));
    }
    const line = new THREE.Line(new THREE.BufferGeometry().setFromPoints(pts),
      new THREE.LineBasicMaterial({ color, transparent: true, opacity, depthWrite: false, blending: THREE.AdditiveBlending }));
    this.orbitLines.add(line);
    return line;
  }

  addPlanet(renderer, q, s) {
    const radius = visRadius(s.diameterKm);
    const body = makeBody(renderer, q, s.vis, radius);
    body.tilt.rotation.z = (s.tilt || 0) * DEG;
    this.group.add(body.root);
    const line = this.addOrbitLine(s.orbit, 0x8fb4ff, 0.16);
    const entry = { spec: s, body, radius, line, world: () => body.root.position.clone(), focusDist: radius * (s.vis.ring ? 7.5 : 4.8), spin: 0 };
    this.bodies.set(s.id, entry);
  }

  addMoon(renderer, q, s) {
    const parent = this.bodies.get(s.parent);
    if (!parent) return;
    const radius = Math.max(visRadius(s.diameterKm), s.vis.minRadius || 0.05);
    const body = makeBody(renderer, q, s.vis, radius);
    const orbit = new THREE.Group();
    parent.body.tilt.add(orbit);
    orbit.add(body.root);
    const dist = parent.radius * s.vis.visDist;
    const ring = new THREE.Line(new THREE.BufferGeometry().setFromPoints(
      Array.from({ length: 129 }, (_, i) => new THREE.Vector3(Math.cos(i / 128 * Math.PI * 2) * dist, 0, Math.sin(i / 128 * Math.PI * 2) * dist))),
    new THREE.LineBasicMaterial({ color: 0x8fb4ff, transparent: true, opacity: 0.1, depthWrite: false }));
    parent.body.tilt.add(ring);
    this.moonOrbitLines = (this.moonOrbitLines || []).concat(ring);
    const phase = (s.vis.seed * 2.3) % (Math.PI * 2);
    const entry = {
      spec: s, body, radius, dist, orbit, phase, parent,
      world: () => body.root.getWorldPosition(new THREE.Vector3()), focusDist: Math.max(radius * 5, 0.5), spin: 0,
    };
    this.bodies.set(s.id, entry);
  }

  setOrbitsVisible(v) {
    this.orbitLines.visible = v;
    for (const l of this.moonOrbitLines || []) l.visible = v;
  }

  update(dt, days, speed) {
    for (const [id, e] of this.bodies) {
      const s = e.spec;
      if (!e.body) continue;
      if (s.orbit) e.body.root.position.copy(compress(orbitPosition(s.orbit, days)));
      else if (e.orbit) {
        const a = e.phase + (2 * Math.PI * days) / s.orbitDays;
        e.body.root.position.set(Math.cos(a) * e.dist, 0, -Math.sin(a) * e.dist);
      }
      // Spin at the true rate, capped so fast time-warp doesn't strobe.
      const w = (2 * Math.PI * 24) / s.rotationHours * speed;
      e.spin += Math.sign(w) * Math.min(Math.abs(w), 4) * dt;
      e.body.spin.rotation.y = e.spin;
      if (s.vis.clouds) e.body.mat.uniforms.uCloudOff.value = (e.body.mat.uniforms.uCloudOff.value + dt * 0.004 * Math.min(speed, 3)) % 1;
      syncBodyShadows(e.body);
    }
    // Eclipses: each moon can be shadowed by its planet and vice versa (largest moon).
    for (const [, e] of this.bodies) {
      if (!e.parent) continue;
      const mu = e.body.mat.uniforms;
      mu.uOcc.value.copy(e.parent.body.root.position); mu.uOccR.value = e.parent.radius;
      if (e.parent.bigMoon === e) { const pu = e.parent.body.mat.uniforms; pu.uOcc.value.copy(e.world()); pu.uOccR.value = e.radius; }
    }
    this.belt.rotation.y += dt * speed * (2 * Math.PI / 1680);
    if (this.comet) {
      const p = orbitPosition(this.cometSpec.orbit, days);
      const r = Math.hypot(...p);
      const pos = compress(p);
      const prev = this.comet.group.position.clone();
      this.comet.group.position.copy(pos);
      const vel = pos.clone().sub(prev).divideScalar(Math.max(dt, 1e-3));
      const activity = THREE.MathUtils.clamp(2.2 / (r * r), 0, 1.5);
      updateComet(this.comet, dt, tmp.copy(pos).normalize(), vel.clampLength(0, 30), activity);
      this.comet.coma.visible = activity > 0.02;
    }
    this.galaxy.rotation.y += dt * 0.01;
  }

  pickables() {
    return [...this.bodies.entries()].filter(([, e]) => !e.noPick).map(([id, e]) => ({ id, pos: e.world(), radius: e.radius, parentPos: e.parent?.world() }));
  }
}
