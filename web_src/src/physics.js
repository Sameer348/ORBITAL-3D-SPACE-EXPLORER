// N-body gravity in sandbox units (G = 1). Bodies: {id, m, r, x, y, z, vx, vy, vz, ...appearance}.
export const G = 1;

// Kick-drift-kick leapfrog: symplectic, so orbital energy stays bounded over long runs.
export function step(bodies, dt, soft2 = 0.01) {
  const n = bodies.length;
  if (!bodies._a || bodies._a.length !== n * 3) bodies._a = accelerations(bodies, soft2);
  let a = bodies._a;
  for (let i = 0; i < n; i++) {
    const b = bodies[i];
    if (b.fixed) continue;
    b.vx += a[i * 3] * dt * 0.5; b.vy += a[i * 3 + 1] * dt * 0.5; b.vz += a[i * 3 + 2] * dt * 0.5;
    b.x += b.vx * dt; b.y += b.vy * dt; b.z += b.vz * dt;
  }
  a = bodies._a = accelerations(bodies, soft2);
  for (let i = 0; i < n; i++) {
    const b = bodies[i];
    if (b.fixed) continue;
    b.vx += a[i * 3] * dt * 0.5; b.vy += a[i * 3 + 1] * dt * 0.5; b.vz += a[i * 3 + 2] * dt * 0.5;
  }
}

export function accelerations(bodies, soft2 = 0.01) {
  const n = bodies.length;
  const a = new Float64Array(n * 3);
  for (let i = 0; i < n; i++) {
    const bi = bodies[i];
    for (let j = i + 1; j < n; j++) {
      const bj = bodies[j];
      const dx = bj.x - bi.x, dy = bj.y - bi.y, dz = bj.z - bi.z;
      const d2 = dx * dx + dy * dy + dz * dz + soft2;
      const inv = G / (d2 * Math.sqrt(d2));
      a[i * 3] += dx * inv * bj.m; a[i * 3 + 1] += dy * inv * bj.m; a[i * 3 + 2] += dz * inv * bj.m;
      a[j * 3] -= dx * inv * bi.m; a[j * 3 + 1] -= dy * inv * bi.m; a[j * 3 + 2] -= dz * inv * bi.m;
    }
  }
  return a;
}

// Perfectly inelastic merge on contact: mass, momentum and volume are conserved.
// Returns [{survivor, absorbed}] so the renderer can play impact effects.
export function collide(bodies) {
  const events = [];
  for (let i = 0; i < bodies.length; i++) {
    for (let j = i + 1; j < bodies.length; j++) {
      const a = bodies[i], b = bodies[j];
      const dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z;
      const rr = a.r + b.r;
      if (dx * dx + dy * dy + dz * dz >= rr * rr) continue;
      const [big, small] = a.m >= b.m ? [a, b] : [b, a];
      const m = a.m + b.m;
      const px = big.x, py = big.y, pz = big.z;
      big.x = (a.x * a.m + b.x * b.m) / m; big.y = (a.y * a.m + b.y * b.m) / m; big.z = (a.z * a.m + b.z * b.m) / m;
      big.vx = (a.vx * a.m + b.vx * b.m) / m; big.vy = (a.vy * a.m + b.vy * b.m) / m; big.vz = (a.vz * a.m + b.vz * b.m) / m;
      if (big.fixed) { big.x = px; big.y = py; big.z = pz; big.vx = big.vy = big.vz = 0; }
      big.r = Math.cbrt(a.r ** 3 + b.r ** 3);
      big.m = m;
      events.push({ survivor: big, absorbed: small, x: small.x, y: small.y, z: small.z });
      bodies.splice(bodies.indexOf(small), 1);
      bodies._a = null;
      i = -1; // restart: indices shifted
      break;
    }
  }
  return events;
}

export function energy(bodies, soft2 = 0.01) {
  let k = 0, u = 0;
  for (let i = 0; i < bodies.length; i++) {
    const a = bodies[i];
    k += 0.5 * a.m * (a.vx * a.vx + a.vy * a.vy + a.vz * a.vz);
    for (let j = i + 1; j < bodies.length; j++) {
      const b = bodies[j];
      const d = Math.sqrt((b.x - a.x) ** 2 + (b.y - a.y) ** 2 + (b.z - a.z) ** 2 + soft2);
      u -= G * a.m * b.m / d;
    }
  }
  return k + u;
}

export function momentum(bodies) {
  const p = [0, 0, 0];
  for (const b of bodies) { p[0] += b.m * b.vx; p[1] += b.m * b.vy; p[2] += b.m * b.vz; }
  return p;
}

export const circularSpeed = (centralMass, r) => Math.sqrt(G * centralMass / r);
export const radiusFromDensity = (m, rho) => Math.cbrt((3 * m) / (4 * Math.PI * rho));

// Kepler's equation M = E - e sin E, Newton-Raphson.
export function solveKepler(M, e) {
  M = ((M % (2 * Math.PI)) + 3 * Math.PI) % (2 * Math.PI) - Math.PI;
  let E = e < 0.8 ? M : Math.PI * Math.sign(M || 1);
  for (let k = 0; k < 30; k++) {
    const d = (E - e * Math.sin(E) - M) / (1 - e * Math.cos(E));
    E -= d;
    if (Math.abs(d) < 1e-12) break;
  }
  return E;
}

const RAD = Math.PI / 180;
// Heliocentric ecliptic position (AU) from J2000 mean elements; returns [x, y, z] with y = ecliptic north.
export function orbitPosition(o, daysSinceJ2000) {
  const n = 360 / o.period; // deg/day
  const M = (o.L0 - o.peri + n * daysSinceJ2000) * RAD;
  const E = solveKepler(M, o.e);
  const xv = o.a * (Math.cos(E) - o.e);
  const yv = o.a * Math.sqrt(1 - o.e * o.e) * Math.sin(E);
  const v = Math.atan2(yv, xv), r = Math.hypot(xv, yv);
  const N = o.node * RAD, i = o.i * RAD, w = (o.peri - o.node) * RAD;
  const xh = r * (Math.cos(N) * Math.cos(v + w) - Math.sin(N) * Math.sin(v + w) * Math.cos(i));
  const yh = r * (Math.sin(N) * Math.cos(v + w) + Math.cos(N) * Math.sin(v + w) * Math.cos(i));
  const zh = r * Math.sin(v + w) * Math.sin(i);
  return [xh, zh, -yh];
}

export const J2000 = Date.UTC(2000, 0, 1, 12);
export const daysSinceJ2000 = (ms) => (ms - J2000) / 86400000;
