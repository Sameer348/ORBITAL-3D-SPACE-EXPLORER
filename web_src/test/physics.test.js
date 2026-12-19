import { test } from 'node:test';
import assert from 'node:assert/strict';
import { step, collide, energy, momentum, circularSpeed, solveKepler, orbitPosition, radiusFromDensity } from '../src/physics.js';

const body = (id, m, r, x, z, vx, vz) => ({ id, m, r, x, y: 0, z, vx, vy: 0, vz });

test('circular orbit keeps radius and energy over 10 orbits', () => {
  const v = circularSpeed(1000, 50);
  const bodies = [body('s', 1000, 4, 0, 0, 0, 0), body('p', 1e-6, 1, 50, 0, 0, v)];
  const e0 = energy(bodies, 0);
  const period = 2 * Math.PI * 50 / v, dt = period / 2000;
  for (let i = 0; i < 20000; i++) step(bodies, dt, 0);
  const p = bodies[1];
  assert.ok(Math.abs(Math.hypot(p.x - bodies[0].x, p.z - bodies[0].z) - 50) < 0.05);
  assert.ok(Math.abs((energy(bodies, 0) - e0) / e0) < 1e-6);
});

test('figure-eight three-body choreography returns after one period', () => {
  const x1 = [-0.97000436, 0.24308753], v3 = [-0.93240737, -0.86473146];
  const bodies = [
    body('a', 1, 0.01, x1[0], x1[1], -v3[0] / 2, -v3[1] / 2),
    body('b', 1, 0.01, -x1[0], -x1[1], -v3[0] / 2, -v3[1] / 2),
    body('c', 1, 0.01, 0, 0, v3[0], v3[1]),
  ];
  const T = 6.32591398, n = 20000;
  for (let i = 0; i < n; i++) step(bodies, T / n, 0);
  assert.ok(Math.hypot(bodies[0].x - x1[0], bodies[0].z - x1[1]) < 1e-3);
});

test('merge conserves mass and momentum, combines volume', () => {
  const bodies = [body('a', 3, 2, 0, 0, 1, 0), body('b', 1, 1, 2.5, 0, -2, 1)];
  const p0 = momentum(bodies);
  const ev = collide(bodies);
  assert.equal(ev.length, 1);
  assert.equal(bodies.length, 1);
  assert.equal(bodies[0].id, 'a');
  assert.equal(bodies[0].m, 4);
  assert.deepEqual(momentum(bodies).map((x) => +x.toFixed(9)), p0.map((x) => +x.toFixed(9)));
  assert.ok(Math.abs(bodies[0].r - Math.cbrt(9)) < 1e-12);
});

test('no merge when bodies are apart', () => {
  const bodies = [body('a', 1, 1, 0, 0, 0, 0), body('b', 1, 1, 2.01, 0, 0, 0)];
  assert.equal(collide(bodies).length, 0);
});

test('Kepler solver satisfies the equation, including high eccentricity', () => {
  for (const e of [0, 0.2, 0.967, 0.999]) for (const M of [-3, -0.1, 0.5, 2.9]) {
    const E = solveKepler(M, e);
    assert.ok(Math.abs(E - e * Math.sin(E) - M) < 1e-9, `e=${e} M=${M}`);
  }
});

test('Earth at J2000 is ~0.983 AU from the Sun (near perihelion)', () => {
  const earth = { a: 1.00000261, e: 0.01671123, i: 0, node: 0, peri: 102.93768, L0: 100.46457, period: 365.256 };
  const [x, y, z] = orbitPosition(earth, 0);
  const r = Math.hypot(x, y, z);
  assert.ok(r > 0.981 && r < 0.985, `r=${r}`);
});

test('radius from density', () => {
  assert.ok(Math.abs(radiusFromDensity(4 / 3 * Math.PI * 8, 1) - 2) < 1e-12);
});
