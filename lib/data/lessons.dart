import 'dart:math' as math;

import '../sim/space_system.dart';

class LessonStep {
  const LessonStep(this.title, this.body, [this.scene = const []]);
  final String title, body;

  /// Engine commands that set up this step's 3D demonstration (empty keeps the previous scene).
  final List<Map<String, dynamic>> scene;
}

class Lesson {
  const Lesson(this.id, this.title, this.subtitle, this.steps);
  final String id, title, subtitle;
  final List<LessonStep> steps;
}

Map<String, dynamic> _focus(String id, {bool close = false, double? dist, double? phi}) =>
    {'type': 'focus', 'id': id, 'mode': 'solar', 'orbit': true, 'close': close, 'dist': ?dist, 'phi': ?phi};
const _solar = {'type': 'mode', 'mode': 'solar'};
Map<String, dynamic> _time(double speed, {int? date}) => {'type': 'time', 'speed': speed, 'paused': false, 'date': ?date};
Map<String, dynamic> _sandbox(List<Map<String, dynamic>> bodies, {double ts = 3, double phi = 0.85}) =>
    {'type': 'sandbox', 'bodies': bodies, 'timeScale': ts, 'phi': phi};
const _camera = {'type': 'sandboxCtl', 'tool': 'camera', 'trails': true};
const _launch = {'type': 'sandboxCtl', 'tool': 'launch', 'launchKind': 'planet', 'launchMass': 1.0};

/// Three planets at the same distance with too little, just enough, and too much speed.
List<Map<String, dynamic>> _speedDemo() {
  final v = math.sqrt(kG * 1000 / 40);
  Map<String, dynamic> p(String id, String name, double a, double f, List<double> c) => {
        'id': id, 'name': name, 'kind': 'planet', 'm': 0.001, 'r': 0.9, 'x': 40 * math.cos(a), 'y': 0.0, 'z': 40 * math.sin(a),
        'vx': -v * f * math.sin(a), 'vy': 0.0, 'vz': v * f * math.cos(a), 'vis': {'style': 'rocky', 'seed': 2.0, 'tint': true, 'c1': c, 'c2': c, 'trail': 0},
      };
  return [
    {'id': 's', 'name': 'Star', 'kind': 'star', 'm': 1000.0, 'r': 4.0, 'x': 0.0, 'y': 0.0, 'z': 0.0, 'vx': 0.0, 'vy': 0.0, 'vz': 0.0, 'fixed': true, 'temp': 5800.0},
    p('slow', 'Too slow', 0, 0.55, [1, 0.45, 0.35]),
    p('just', 'Circular', 2.1, 1.0, [0.5, 0.9, 1]),
    p('fast', 'Escaping', 4.2, 1.5, [0.7, 1, 0.5]),
  ];
}

/// Fixed stars of different temperatures, side by side, for comparing colour.
List<Map<String, dynamic>> _starColours() => [
      for (final (i, t, r) in [(0, 3200.0, 1.6), (1, 5800.0, 2.4), (2, 11000.0, 3.4)])
        {'id': 's$i', 'name': '${t.round()} K', 'kind': 'star', 'm': 1.0, 'r': r, 'x': (i - 1) * 16.0, 'y': 0.0, 'z': 0.0, 'vx': 0.0, 'vy': 0.0, 'vz': 0.0, 'fixed': true, 'temp': t},
    ];

final lessons = <Lesson>[
  Lesson('formation', 'Solar System Formation', 'From a spinning cloud to planets', [
    LessonStep('A collapsing cloud', 'About 4.6 billion years ago a cloud of gas and dust collapsed. Most of it fell to the centre and became the Sun; the rest flattened into a spinning disk.',
        [_sandbox(SandboxPresets.build('formation'), ts: 4, phi: 0.6), _camera]),
    LessonStep('Planetesimals', 'Inside the disk, dust grains stuck together into rocks and then into planetesimals a few kilometres across. Watch them orbit, collide and merge — the counter shows each merger.'),
    LessonStep('Growing planets', 'Collisions conserve momentum and mass, so survivors grow larger and their gravity sweeps up more debris. Speed up time to see a few large bodies take over.',
        [{'type': 'sandboxCtl', 'timeScale': 12.0}]),
    LessonStep('Giants beyond the frost line', 'Far from the young Sun, ice could survive. Cores grew big enough to grab hydrogen and helium gas, becoming giants like Jupiter.',
        [_solar, _time(0.5), _focus('jupiter')]),
    LessonStep('The system today', 'What remains: four rocky planets, four giants, dwarf planets, and leftover rubble in the asteroid belt and beyond Neptune.',
        [_solar, _time(5), {'type': 'view', 'preset': 'overview'}]),
  ]),
  Lesson('gravity', 'Gravity', 'Why orbits are endless falls', [
    LessonStep('Newton\'s law', 'Every mass pulls on every other mass. The force grows with both masses and weakens with the square of the distance: F = G·m₁·m₂ / r².',
        [_sandbox(SandboxPresets.build('system')), _camera]),
    LessonStep('Falling sideways', 'An orbit is a body falling toward the star while moving sideways fast enough to keep missing it. Here three planets start at the same distance with different speeds.',
        [_sandbox(_speedDemo(), ts: 3, phi: 0.5), _camera]),
    LessonStep('Too slow, too fast', 'The red planet is too slow and dives inward on a tight ellipse. The blue one is exactly circular. The green one moves faster than escape speed and leaves forever.'),
    LessonStep('Your turn', 'Drag across space to aim and release to launch a planet. The dashed line predicts its path using the same physics.', [_launch]),
  ]),
  Lesson('planets', 'The Planets', 'Rocky worlds and giants', [
    LessonStep('Rocky inner worlds', 'Mercury, Venus, Earth and Mars are small and dense, made of rock and metal around iron cores.', [_solar, _time(0.05), _focus('mercury', close: true)]),
    LessonStep('Venus and Earth', 'Similar in size, very different in climate: Venus\'s thick CO₂ atmosphere traps heat, while Earth keeps liquid water.', [_focus('earth', close: true)]),
    LessonStep('Gas giants', 'Jupiter and Saturn are mostly hydrogen and helium. They have no solid surface — just deeper, hotter, denser gas.', [_focus('jupiter', close: true)]),
    LessonStep('Ice giants', 'Uranus and Neptune contain more water, ammonia and methane ices. Methane gives them their blue-green colour.', [_focus('neptune', close: true)]),
  ]),
  Lesson('stars', 'Stars', 'Nuclear furnaces in the sky', [
    LessonStep('Our star', 'The Sun fuses hydrogen into helium in its core at about 15 million °C. The energy takes thousands of years to reach the surface.', [_solar, _time(0.3), _focus('sun', close: true)]),
    LessonStep('Colour means temperature', 'Cooler stars glow red, Sun-like stars yellow-white, and the hottest stars blue-white.', [_sandbox(_starColours(), ts: 1, phi: 1.2), _camera]),
    LessonStep('Pairs of stars', 'About half of Sun-like stars have a companion. Two stars orbit their shared centre of mass, and planets can circle both.', [_sandbox(SandboxPresets.build('binary'), ts: 4), _camera]),
  ]),
  Lesson('blackholes', 'Black Holes', 'Where gravity wins', [
    LessonStep('Collapsed giants', 'When a very massive star runs out of fuel, its core can collapse into a region so dense that not even light can escape: a black hole.', [_solar, _focus('blackhole', phi: 1.45)]),
    LessonStep('Accretion disk', 'Gas spiralling inward heats to millions of degrees and glows brightly before it crosses the event horizon. The side moving toward us looks brighter.'),
    LessonStep('Orbiting a black hole', 'Far from the event horizon, a black hole pulls like any other mass. Stars orbit it normally.', [_sandbox(SandboxPresets.build('blackhole'), ts: 5), _camera]),
    LessonStep('Try to escape', 'Launch planets close to the black hole and watch them get swallowed — the merger counter climbs.', [_launch]),
  ]),
  Lesson('galaxies', 'Galaxies', 'Islands of stars', [
    LessonStep('Spiral galaxies', 'Galaxies hold billions of stars, gas and dark matter. In spirals, density waves sweep through the disk and light up arms of young blue stars.', [_solar, _focus('galaxy')]),
    LessonStep('The Milky Way', 'Our Sun is one of roughly 100–400 billion stars in the Milky Way. The pale band across the sky is our galaxy\'s disk seen from inside.', [_solar, _focus('sun', dist: 900, phi: 0.7)]),
    LessonStep('A galactic year', 'The Sun takes about 230 million years to circle the Milky Way\'s centre.'),
  ]),
  Lesson('moons', 'Moons', 'Worlds that orbit worlds', [
    LessonStep('Our Moon', 'The Moon is tidally locked, so the same face always points at Earth. Its gravity raises our ocean tides.', [_solar, _time(0.5), _focus('moon', close: true)]),
    LessonStep('Io', 'Jupiter\'s tidal squeeze heats Io from the inside, powering hundreds of volcanoes.', [_focus('io', close: true)]),
    LessonStep('Europa', 'Under Europa\'s ice shell lies a salty ocean — a prime target in the search for life.', [_focus('europa', close: true)]),
    LessonStep('Titan', 'Titan has a thick nitrogen atmosphere and lakes of liquid methane, the only moon with a dense atmosphere.', [_focus('titan', close: true)]),
  ]),
  Lesson('asteroids', 'Asteroids', 'Rubble of the early system', [
    LessonStep('The main belt', 'Between Mars and Jupiter, millions of rocky bodies circle the Sun. Jupiter\'s gravity stopped them from forming a planet.', [_solar, _time(20), _focus('belt')]),
    LessonStep('Tiny worlds', 'Most asteroids are irregular rubble piles. Mars\'s small moons Phobos and Deimos may be captured asteroids.', [_time(0.3), _focus('phobos', close: true)]),
    LessonStep('Impacts', 'When bodies collide, they can merge or shatter. Try the collision experiment to see momentum at work.', [_sandbox(SandboxPresets.build('collision')), _camera]),
  ]),
  Lesson('comets', 'Comets', 'Icy visitors with tails', [
    LessonStep('Dirty snowballs', 'Comets are lumps of ice and dust from the outer Solar System. Far from the Sun they are dark and inactive.', [_solar, _time(30), {'type': 'view', 'preset': 'overview'}]),
    LessonStep('Halley in 2061', 'Jumping ahead to June 2061: as Halley\'s Comet nears the Sun, its ice turns to gas and forms a glowing coma.',
        [_solar, _time(1, date: DateTime.utc(2061, 6, 20).millisecondsSinceEpoch), _focus('halley', dist: 5)]),
    LessonStep('Two tails', 'The blue ion tail is pushed straight away from the Sun by the solar wind; the dust tail curves along the orbit.', [_focus('halley', dist: 14, phi: 0.9)]),
  ]),
];

Lesson lessonById(String id) => lessons.firstWhere((l) => l.id == id, orElse: () => lessons.first);
