import * as THREE from 'three';
import { bakeSurface, bakeSky } from './bake.js';
import { planetMaterial, atmosphereMaterial, ringTexture, ringMaterial, sunMaterial, coronaMaterial, pointsMaterial, glowMaterial, accretionMaterial } from './materials.js';

export const PROFILES = {
  low: { pr: 1.25, seg: 40, tex: 512, oct: 4, bloom: 0, stars: 2500, belt: 600, ringP: 0, galaxy: 8000, sky: 1024, trail: 180, msaa: 0, tail: 250 },
  medium: { pr: 1.75, seg: 64, tex: 1024, oct: 5, bloom: 0.5, stars: 4500, belt: 1500, ringP: 3000, galaxy: 16000, sky: 2048, trail: 360, msaa: 0, tail: 500 },
  high: { pr: 2, seg: 96, tex: 2048, oct: 6, bloom: 1, stars: 7000, belt: 3000, ringP: 8000, galaxy: 30000, sky: 4096, trail: 700, msaa: 4, tail: 900 },
  ultra: { pr: 3, seg: 128, tex: 2048, oct: 8, bloom: 1, stars: 10000, belt: 6000, ringP: 16000, galaxy: 50000, sky: 4096, trail: 1200, msaa: 4, tail: 1500 },
};

// Compressed scales: sizes and distances keep their order but fit on one screen.
export const visRadius = (diameterKm) => 0.9 * Math.pow(diameterKm / 12742, 0.55);
export const visDistance = (au) => 34 * Math.pow(au, 0.6);

const sphereCache = new Map();
function sphere(seg, lumpy) {
  const key = seg + (lumpy ? 'l' + lumpy : '');
  if (sphereCache.has(key)) return sphereCache.get(key);
  const g = new THREE.SphereGeometry(1, seg, seg / 2);
  if (lumpy) {
    const p = g.attributes.position, v = new THREE.Vector3();
    for (let i = 0; i < p.count; i++) {
      v.fromBufferAttribute(p, i);
      const k = 1 + 0.18 * Math.sin(v.x * 3 + lumpy) * Math.cos(v.y * 2.3) + 0.1 * Math.sin(v.z * 5 + lumpy * 2) + 0.06 * Math.sin((v.x + v.y) * 9);
      p.setXYZ(i, v.x * k * 1.15, v.y * k * 0.85, v.z * k);
    }
    g.computeVertexNormals();
  }
  sphereCache.set(key, g);
  return g;
}

// A lit, textured body. Hierarchy: root (position) -> tilt -> spin (mesh) + ring/atmosphere.
export function makeBody(renderer, q, vis, radius, shared = null) {
  const root = new THREE.Group(), tilt = new THREE.Group(), spin = new THREE.Group();
  root.add(tilt); tilt.add(spin);
  const small = radius < 0.3;
  const texW = Math.min(renderer.capabilities.maxTextureSize, vis.style === 'earth' && q.name === 'ultra' ? 4096 : small ? Math.max(256, q.tex / 4) : q.tex);
  const surface = shared || bakeSurface(renderer, vis, texW, q.oct);
  const ring = vis.ring ? ringTexture(vis.ring.kind) : null;
  const rocky = ['rocky', 'mars', 'ganymede', 'callisto', 'pluto', 'europa', 'io', 'earth', 'lava'].includes(vis.style);
  const mat = planetMaterial(surface, {
    bump: rocky ? (vis.style === 'earth' ? 3.5 : 6) : 0,
    clouds: !!vis.clouds, spec: vis.style === 'earth' ? 1 : 0,
    shear: vis.style === 'gas' ? 0.0004 : 0,
    atmo: vis.atmo, atmoK: vis.style === 'earth' ? 0.55 : vis.style === 'venus' || vis.style === 'titan' ? 0.7 : 0.28,
    emitK: vis.night ? 1.4 : vis.style === 'lava' ? 2.2 : 0, emitAlways: vis.style === 'lava',
    emit: vis.style === 'lava' ? [1.0, 0.35, 0.08] : undefined, ringTex: ring,
  });
  const mesh = new THREE.Mesh(sphere(small ? Math.max(24, q.seg / 2) : q.seg, vis.lumpy ? vis.seed : 0), mat);
  mesh.scale.setScalar(radius);
  spin.add(mesh);
  const body = { root, tilt, spin, mesh, mat, radius, surface, shared: !!shared, atmo: null, ring: null };
  if (vis.atmo && vis.style !== 'rocky') {
    const a = new THREE.Mesh(sphere(q.seg), atmosphereMaterial(vis.atmo, vis.style === 'earth' ? 0.75 : vis.style === 'gas' || vis.style === 'ice' ? 0.3 : 0.5));
    a.scale.setScalar(radius * (vis.style === 'earth' ? 1.055 : 1.035));
    tilt.add(a);
    body.atmo = a;
  }
  if (vis.ring) {
    const inner = radius * vis.ring.inner, outer = radius * vis.ring.outer;
    const rm = new THREE.Mesh(new THREE.RingGeometry(inner, outer, 256, 1), ringMaterial(ring, inner, outer));
    rm.rotation.x = -Math.PI / 2;
    rm.renderOrder = 2;
    tilt.add(rm);
    body.ring = { mesh: rm, inner, outer };
    mat.uniforms.uRing.value = 1; mat.uniforms.uRingIn.value = inner; mat.uniforms.uRingOut.value = outer;
    if (q.ringP && vis.ring.kind === 'saturn') {
      const pts = ringParticles(q.ringP, radius * 1.53, radius * 2.25);
      pts.rotation.x = -Math.PI / 2;
      tilt.add(pts);
      body.ringParticles = pts;
    }
  }
  return body;
}

const _n = new THREE.Vector3(), _c = new THREE.Vector3();
// Per-frame: feed ring geometry (world space) to the planet and ring shaders for mutual shadows.
export function syncBodyShadows(body) {
  if (!body.ring) return;
  body.root.getWorldPosition(_c);
  _n.set(0, 1, 0).applyQuaternion(body.tilt.getWorldQuaternion(new THREE.Quaternion()));
  const u = body.mat.uniforms;
  u.uRingC.value.copy(_c); u.uRingN.value.copy(_n);
  const ru = body.ring.mesh.material.uniforms;
  ru.uPC.value.copy(_c); ru.uPR.value = body.radius;
}

export function disposeBody(body) {
  if (!body.shared) body.surface.targets.forEach((t) => t.dispose());
  body.mat.dispose();
  body.atmo?.material.dispose();
  if (body.ring) { body.ring.mesh.geometry.dispose(); body.ring.mesh.material.dispose(); body.mat.uniforms.ringTex.value?.dispose(); }
  if (body.ringParticles) { body.ringParticles.geometry.dispose(); body.ringParticles.material.dispose(); }
}

function ringParticles(count, inner, outer) {
  const pos = new Float32Array(count * 3), col = new Float32Array(count * 3), size = new Float32Array(count);
  for (let i = 0; i < count; i++) {
    const r = inner + (outer - inner) * Math.random(), a = Math.random() * Math.PI * 2;
    if (r > inner + (outer - inner) * 0.55 && r < inner + (outer - inner) * 0.62) { i--; continue; }
    pos.set([Math.cos(a) * r, Math.sin(a) * r, (Math.random() - 0.5) * 0.02], i * 3);
    const b = 0.5 + Math.random() * 0.5;
    col.set([0.9 * b, 0.84 * b, 0.74 * b], i * 3);
    size[i] = 0.4 + Math.random() * 1.6;
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('aColor', new THREE.BufferAttribute(col, 3));
  g.setAttribute('aSize', new THREE.BufferAttribute(size, 1));
  const m = pointsMaterial({ sizeAtten: true, opacity: 0.9, fadeNear: 12 });
  m.uniforms.uAtten.value = 6;
  const p = new THREE.Points(g, m);
  p.frustumCulled = false;
  return p;
}

export function makeSun(q, radius, tint = [1, 1, 1]) {
  const group = new THREE.Group();
  const mat = sunMaterial();
  mat.uniforms.uTint.value.setRGB(...tint);
  const mesh = new THREE.Mesh(sphere(q.seg), mat);
  mesh.scale.setScalar(radius);
  group.add(mesh);
  const corona = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), coronaMaterial([1.0 * tint[0], 0.6 * tint[1], 0.25 * tint[2]], q.bloom ? 0.55 : 1.2));
  corona.scale.setScalar(radius * 7);
  corona.renderOrder = 3;
  const halo = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glowMaterial([1.0 * tint[0], 0.55 * tint[1], 0.25 * tint[2]], 0.12));
  halo.scale.setScalar(radius * 14);
  group.add(corona, halo);
  return { group, mesh, mat, corona, halo, radius };
}

export function makeSky(renderer, q) {
  const group = new THREE.Group();
  const rt = bakeSky(renderer, Math.min(q.sky, renderer.capabilities.maxTextureSize), q.oct);
  const skyMat = new THREE.MeshBasicMaterial({ map: rt.texture, side: THREE.BackSide, depthWrite: false, toneMapped: false });
  const sky = new THREE.Mesh(new THREE.SphereGeometry(9000, 64, 32), skyMat);
  sky.renderOrder = -10;
  group.add(sky);
  const n = q.stars, pos = new Float32Array(n * 3), col = new Float32Array(n * 3), size = new Float32Array(n);
  const tints = [[0.62, 0.72, 1.0], [0.85, 0.9, 1.0], [1, 1, 1], [1.0, 0.93, 0.78], [1.0, 0.78, 0.55], [1.0, 0.62, 0.45]];
  const gn = new THREE.Vector3(0.35, 0.86, 0.37).normalize(), v = new THREE.Vector3();
  for (let i = 0; i < n; i++) {
    do { v.set(Math.random() * 2 - 1, Math.random() * 2 - 1, Math.random() * 2 - 1); } while (v.lengthSq() > 1 || v.lengthSq() < 0.01);
    v.normalize();
    if (i % 3 === 0 && Math.abs(v.dot(gn)) > 0.25) { i--; continue; } // crowd stars toward the Milky Way band
    pos.set([v.x * 8500, v.y * 8500, v.z * 8500], i * 3);
    const mag = Math.pow(Math.random(), 6);
    const t = tints[Math.floor(Math.random() * tints.length)];
    const b = 0.35 + 1.4 * mag;
    col.set([t[0] * b, t[1] * b, t[2] * b], i * 3);
    size[i] = 1.2 + 4.2 * mag;
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('aColor', new THREE.BufferAttribute(col, 3));
  g.setAttribute('aSize', new THREE.BufferAttribute(size, 1));
  const stars = new THREE.Points(g, pointsMaterial({ twinkle: 1 }));
  stars.frustumCulled = false;
  stars.renderOrder = -9;
  group.add(stars);
  return { group, stars, rt };
}

export function makeBelt(count, inner, outer) {
  const geo = new THREE.IcosahedronGeometry(1, 1);
  const p = geo.attributes.position, v = new THREE.Vector3();
  for (let i = 0; i < p.count; i++) {
    v.fromBufferAttribute(p, i);
    const k = 1 + 0.25 * Math.sin(v.x * 4.1) * Math.cos(v.y * 3.3 + v.z * 2.0);
    p.setXYZ(i, v.x * k, v.y * k * 0.8, v.z * k);
  }
  geo.computeVertexNormals();
  const mat = new THREE.MeshStandardMaterial({ color: 0xb3a796, roughness: 0.95, metalness: 0.05, flatShading: true });
  const mesh = new THREE.InstancedMesh(geo, mat, count);
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), s = new THREE.Vector3(), pos = new THREE.Vector3(), c = new THREE.Color();
  for (let i = 0; i < count; i++) {
    const r = inner + (outer - inner) * Math.pow(Math.random(), 0.8), a = Math.random() * Math.PI * 2;
    pos.set(Math.cos(a) * r, (Math.random() - 0.5) * (outer - inner) * 0.12, Math.sin(a) * r);
    q.setFromEuler(new THREE.Euler(Math.random() * 6, Math.random() * 6, Math.random() * 6));
    const sz = 0.012 + Math.pow(Math.random(), 6) * 0.1;
    s.set(sz * (0.7 + Math.random() * 0.6), sz, sz * (0.7 + Math.random() * 0.6));
    mesh.setMatrixAt(i, m.compose(pos, q, s));
    const b = 0.6 + Math.random() * 0.5;
    mesh.setColorAt(i, c.setRGB(b, b * (0.9 + Math.random() * 0.12), b * 0.85));
  }
  mesh.frustumCulled = false;
  return mesh;
}

export function makeComet(q) {
  const group = new THREE.Group();
  const nucleus = new THREE.Mesh(sphere(24, 3.3), new THREE.MeshStandardMaterial({ color: 0x5a544d, roughness: 1 }));
  nucleus.scale.setScalar(0.12);
  const coma = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glowMaterial([0.6, 0.85, 1.0], 1.2));
  coma.scale.setScalar(2.2);
  group.add(nucleus, coma);
  const n = q.tail;
  const pos = new Float32Array(n * 3), col = new Float32Array(n * 3), size = new Float32Array(n);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('aColor', new THREE.BufferAttribute(col, 3));
  g.setAttribute('aSize', new THREE.BufferAttribute(size, 1));
  const tail = new THREE.Points(g, pointsMaterial({ sizeAtten: true, opacity: 0.8 }));
  tail.material.uniforms.uAtten.value = 40;
  tail.frustumCulled = false;
  const parts = Array.from({ length: n }, () => ({ life: Math.random(), ion: Math.random() < 0.4, x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: 0 }));
  return { group, tail, coma, parts, nucleus };
}

// Advance tail particles: ion tail streams straight anti-sunward, dust tail lags along the orbit.
export function updateComet(c, dt, sunDir, vel, activity, q) {
  const pos = c.tail.geometry.attributes.position.array, col = c.tail.geometry.attributes.aColor.array, size = c.tail.geometry.attributes.aSize.array;
  const p = c.group.position;
  c.coma.scale.setScalar(0.6 + 3.5 * activity);
  c.coma.material.uniforms.uK.value = 0.4 + activity * 1.6;
  for (let i = 0; i < c.parts.length; i++) {
    const s = c.parts[i];
    s.life += dt * (0.35 + Math.random() * 0.2);
    if (s.life >= 1) {
      s.life = 0;
      s.x = p.x + (Math.random() - 0.5) * 0.1; s.y = p.y + (Math.random() - 0.5) * 0.1; s.z = p.z + (Math.random() - 0.5) * 0.1;
      const sp = (s.ion ? 22 : 9) * activity;
      s.vx = -sunDir.x * sp - (s.ion ? 0 : vel.x * 0.3) + (Math.random() - 0.5) * 0.8;
      s.vy = -sunDir.y * sp - (s.ion ? 0 : vel.y * 0.3) + (Math.random() - 0.5) * 0.8;
      s.vz = -sunDir.z * sp - (s.ion ? 0 : vel.z * 0.3) + (Math.random() - 0.5) * 0.8;
    }
    s.x += s.vx * dt; s.y += s.vy * dt; s.z += s.vz * dt;
    pos[i * 3] = s.x; pos[i * 3 + 1] = s.y; pos[i * 3 + 2] = s.z;
    const f = (1 - s.life) * activity;
    if (s.ion) col.set([0.35 * f, 0.65 * f, 1.2 * f], i * 3); else col.set([1.0 * f, 0.9 * f, 0.75 * f], i * 3);
    size[i] = (s.ion ? 0.6 : 1.1) * (0.5 + s.life * 2.5);
  }
  c.tail.geometry.attributes.position.needsUpdate = true;
  c.tail.geometry.attributes.aColor.needsUpdate = true;
  c.tail.geometry.attributes.aSize.needsUpdate = true;
}

export function makeGalaxy(count, radius = 600) {
  const pos = new Float32Array(count * 3), col = new Float32Array(count * 3), size = new Float32Array(count);
  const arms = 4;
  for (let i = 0; i < count; i++) {
    const t = Math.pow(Math.random(), 1.6);
    const r = t * radius;
    const arm = (i % arms) / arms * Math.PI * 2;
    const spread = (1 - t * 0.4) * 0.95;
    const a = arm + Math.log(1 + r / 40) * 2.4 + (Math.random() - 0.5) * spread * 2;
    const h = (Math.random() - 0.5) * radius * 0.06 * (1 - t) * (i % 5 === 0 ? 3 : 1);
    pos.set([Math.cos(a) * r + (Math.random() - 0.5) * 18, h, Math.sin(a) * r + (Math.random() - 0.5) * 18], i * 3);
    const core = Math.exp(-t * 6);
    const blue = Math.random() < 0.15 && t > 0.2;
    const b = 0.25 + core * 1.8;
    col.set(blue ? [0.45 * b, 0.6 * b, 1.2 * b] : [1.0 * b, (0.78 + 0.1 * t) * b, (0.55 + 0.35 * t) * b], i * 3);
    size[i] = 1 + Math.random() * 2.5 + core * 4;
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('aColor', new THREE.BufferAttribute(col, 3));
  g.setAttribute('aSize', new THREE.BufferAttribute(size, 1));
  const m = pointsMaterial({ sizeAtten: true, opacity: 0.7 });
  m.uniforms.uAtten.value = 900;
  const p = new THREE.Points(g, m);
  p.frustumCulled = false;
  const core = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glowMaterial([1.0, 0.82, 0.6], 0.45));
  core.scale.setScalar(radius * 0.38);
  const group = new THREE.Group();
  group.add(p, core);
  return group;
}

export function makeBlackHole(radius = 6) {
  const group = new THREE.Group();
  const hole = new THREE.Mesh(sphere(48), new THREE.MeshBasicMaterial({ color: 0x000000 }));
  hole.scale.setScalar(radius);
  const disk = new THREE.Mesh(new THREE.RingGeometry(radius * 1.6, radius * 6, 256, 8), accretionMaterial());
  disk.material.uniforms.uIn.value = radius * 1.6; disk.material.uniforms.uOut.value = radius * 6;
  disk.rotation.x = -Math.PI / 2 + 0.12;
  const photon = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glowMaterial([1.0, 0.8, 0.55], 0.95, 0.52));
  photon.scale.setScalar(radius * 4);
  photon.renderOrder = 4;
  group.add(hole, disk, photon);
  return { group, radius };
}

export function makeShip() {
  const ship = new THREE.Group();
  const hull = new THREE.MeshStandardMaterial({ color: 0x9ea6b2, metalness: 0.6, roughness: 0.5 });
  const gold = new THREE.MeshStandardMaterial({ color: 0xa87a26, metalness: 0.9, roughness: 0.5 });
  const panel = new THREE.MeshStandardMaterial({ color: 0x14244a, metalness: 0.3, roughness: 0.65, emissive: 0x050b1a });
  const body = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.16, 0.7, 24), hull);
  body.rotation.x = Math.PI / 2;
  const nose = new THREE.Mesh(new THREE.ConeGeometry(0.12, 0.25, 24), hull);
  nose.rotation.x = -Math.PI / 2; nose.position.z = -0.47;
  const bus = new THREE.Mesh(new THREE.BoxGeometry(0.26, 0.26, 0.22), gold);
  bus.position.z = 0.2;
  const dish = new THREE.Mesh(new THREE.SphereGeometry(0.18, 24, 12, 0, Math.PI * 2, 0, 0.9), hull);
  dish.position.set(0, 0.2, 0.1); dish.rotation.x = -0.6;
  ship.add(body, nose, bus, dish);
  for (const s of [-1, 1]) {
    const arm = new THREE.Mesh(new THREE.CylinderGeometry(0.01, 0.01, 0.25, 6), hull);
    arm.rotation.z = Math.PI / 2; arm.position.set(s * 0.25, 0, 0.15);
    const p = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.01, 0.24), panel);
    p.position.set(s * 0.68, 0, 0.15);
    ship.add(arm, p);
  }
  const flame = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glowMaterial([0.45, 0.75, 1.0], 0.5));
  flame.scale.setScalar(0.3); flame.position.z = 0.48;
  ship.add(flame);
  ship.userData.flame = flame;
  return ship;
}

export function makeTrail(maxPoints, color) {
  const g = new THREE.BufferGeometry();
  const pos = new Float32Array(maxPoints * 3), col = new Float32Array(maxPoints * 3);
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('color', new THREE.BufferAttribute(col, 3));
  g.setDrawRange(0, 0);
  const line = new THREE.Line(g, new THREE.LineBasicMaterial({ vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false }));
  line.frustumCulled = false;
  return { line, max: maxPoints, n: 0, color: new THREE.Color(color) };
}

// Append a point; the trail fades from head to tail.
export function pushTrail(t, x, y, z) {
  const pos = t.line.geometry.attributes.position.array, col = t.line.geometry.attributes.color.array;
  if (t.n < t.max) t.n++;
  pos.copyWithin(3, 0, (t.n - 1) * 3);
  pos[0] = x; pos[1] = y; pos[2] = z;
  for (let i = 0; i < t.n; i++) {
    const f = Math.pow(1 - i / t.n, 1.6) * 0.9;
    col[i * 3] = t.color.r * f; col[i * 3 + 1] = t.color.g * f; col[i * 3 + 2] = t.color.b * f;
  }
  t.line.geometry.setDrawRange(0, t.n);
  t.line.geometry.attributes.position.needsUpdate = true;
  t.line.geometry.attributes.color.needsUpdate = true;
}
