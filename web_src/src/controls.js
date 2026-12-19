import * as THREE from 'three';

const ease = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);

// Touch camera: 1 finger orbits, pinch zooms, 2 fingers pan, tap selects, double tap focuses.
// Follows a moving target and flies between targets in log-distance space.
export class CameraRig {
  constructor(camera, el, handlers) {
    this.camera = camera; this.el = el; this.h = handlers;
    this.target = new THREE.Vector3();
    this.offset = new THREE.Vector3(); // pan offset relative to the followed object
    this.dist = 120; this.theta = 0.6; this.phi = 1.15;
    this.minDist = 0.2; this.maxDist = 4000;
    this.follow = null; // () => Vector3
    this.vel = { t: 0, p: 0 };
    this.autoRotate = 0;
    this.fly = null;
    this.enabled = true; this.tool = 'camera';
    this.pointers = new Map();
    this.lastTap = 0;
    el.style.touchAction = 'none';
    el.addEventListener('pointerdown', (e) => this.down(e));
    el.addEventListener('pointermove', (e) => this.move(e));
    for (const t of ['pointerup', 'pointercancel']) el.addEventListener(t, (e) => this.up(e));
    el.addEventListener('wheel', (e) => { e.preventDefault(); this.zoom(Math.exp(e.deltaY * 0.0012)); }, { passive: false });
  }
  down(e) {
    this.el.setPointerCapture(e.pointerId);
    this.pointers.set(e.pointerId, { x: e.clientX, y: e.clientY, sx: e.clientX, sy: e.clientY, t: performance.now() });
    this.vel.t = this.vel.p = 0;
    if (this.fly && this.fly.interruptible) this.fly = null;
    this.h.interact?.();
    if (this.tool !== 'camera' && this.pointers.size === 1) this.h.toolDown?.(e.clientX, e.clientY);
  }
  move(e) {
    const p = this.pointers.get(e.pointerId);
    if (!p) return;
    const dx = e.clientX - p.x, dy = e.clientY - p.y;
    if (this.pointers.size === 1) {
      if (this.tool !== 'camera') { this.h.toolMove?.(e.clientX, e.clientY); }
      else if (this.enabled) { this.rotate(dx, dy); this.vel.t = -dx * 0.005; this.vel.p = -dy * 0.005; }
    } else if (this.pointers.size === 2 && this.enabled) {
      const [a, b] = [...this.pointers.values()];
      const before = Math.hypot(a.x - b.x, a.y - b.y);
      const mx0 = (a.x + b.x) / 2, my0 = (a.y + b.y) / 2;
      p.x = e.clientX; p.y = e.clientY;
      const after = Math.hypot(a.x - b.x, a.y - b.y);
      if (after > 0) this.zoom(before / after);
      this.pan((a.x + b.x) / 2 - mx0, (a.y + b.y) / 2 - my0);
      return;
    }
    p.x = e.clientX; p.y = e.clientY;
  }
  up(e) {
    const p = this.pointers.get(e.pointerId);
    this.pointers.delete(e.pointerId);
    if (!p) return;
    if (this.tool !== 'camera' && this.pointers.size === 0) { this.h.toolUp?.(e.clientX, e.clientY); return; }
    const moved = Math.hypot(e.clientX - p.sx, e.clientY - p.sy), dt = performance.now() - p.t;
    if (moved < 10 && dt < 300 && this.pointers.size === 0) {
      const now = performance.now();
      if (now - this.lastTap < 320) { this.lastTap = 0; this.h.doubleTap?.(e.clientX, e.clientY); }
      else { this.lastTap = now; this.h.tap?.(e.clientX, e.clientY); }
    }
  }
  rotate(dx, dy) {
    this.theta -= dx * 0.005;
    this.phi = THREE.MathUtils.clamp(this.phi - dy * 0.005, 0.05, Math.PI - 0.05);
  }
  zoom(f) {
    this.dist = THREE.MathUtils.clamp(this.dist * f, this.minDist, this.maxDist);
    if (this.fly) this.fly.d1 = THREE.MathUtils.clamp(this.fly.d1 * f, this.minDist, this.maxDist);
  }
  pan(dx, dy) {
    const s = this.dist * 0.0018;
    const right = new THREE.Vector3().setFromMatrixColumn(this.camera.matrix, 0);
    const up = new THREE.Vector3().setFromMatrixColumn(this.camera.matrix, 1);
    this.offset.addScaledVector(right, -dx * s).addScaledVector(up, dy * s);
  }
  // Fly to a (possibly moving) target. getPos: () => Vector3.
  flyTo(getPos, dist, { theta, phi, duration = 1.8, follow = true, interruptible = true } = {}) {
    const from = this.currentTarget().clone();
    this.fly = {
      getPos, from, d0: this.dist, d1: dist, t0: this.theta, t1: theta ?? this.theta, p0: this.phi, p1: phi ?? this.phi,
      o0: this.offset.clone(), time: 0, duration, follow, interruptible,
    };
    // Spin the short way round.
    const dT = ((this.fly.t1 - this.fly.t0 + Math.PI * 3) % (Math.PI * 2)) - Math.PI;
    this.fly.t1 = this.fly.t0 + dT;
  }
  currentTarget() {
    return this.follow ? this.follow().clone().add(this.offset) : this.target.clone().add(this.offset);
  }
  reset(dist = 260) {
    this.follow = null; this.target.set(0, 0, 0);
    this.flyTo(() => new THREE.Vector3(), dist, { theta: 0.6, phi: 1.12, follow: false });
  }
  update(dt) {
    if (this.fly) {
      const f = this.fly;
      f.time += dt;
      const k = ease(Math.min(1, f.time / f.duration));
      const to = f.getPos();
      const pos = f.from.clone().lerp(to, k);
      this.offset.copy(f.o0).multiplyScalar(1 - k);
      this.target.copy(pos);
      this.dist = Math.exp(THREE.MathUtils.lerp(Math.log(f.d0), Math.log(f.d1), k));
      this.theta = THREE.MathUtils.lerp(f.t0, f.t1, k);
      this.phi = THREE.MathUtils.lerp(f.p0, f.p1, k);
      this.follow = null;
      if (k >= 1) {
        this.fly = null;
        if (f.follow) { this.follow = f.getPos; this.target.set(0, 0, 0); this.offset.set(0, 0, 0); }
        this.h.arrived?.();
      }
    } else if (this.pointers.size === 0) {
      this.theta += this.vel.t; this.phi = THREE.MathUtils.clamp(this.phi + this.vel.p, 0.05, Math.PI - 0.05);
      this.vel.t *= Math.pow(0.02, dt); this.vel.p *= Math.pow(0.02, dt);
      this.theta += this.autoRotate * dt;
    }
    const t = this.currentTarget();
    const sp = Math.sin(this.phi);
    this.camera.position.set(t.x + this.dist * sp * Math.sin(this.theta), t.y + this.dist * Math.cos(this.phi), t.z + this.dist * sp * Math.cos(this.theta));
    this.camera.lookAt(t);
    return t;
  }
}
