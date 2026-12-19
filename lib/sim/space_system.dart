import 'dart:math' as math;

/// Gravitational constant in sandbox units (matches the JS engine).
const double kG = 1.0;

enum BodyKind { star, planet, moon, blackhole }

/// Surface looks the engine can bake.
const surfaceStyles = ['rocky', 'earth', 'mars', 'gas', 'ice', 'lava', 'europa', 'venus'];

double _clamp(double v, double lo, double hi) => v.isNaN ? lo : v.clamp(lo, hi).toDouble();

/// A body the user designs in the creator. Orbit is given relative to its
/// parent (or to the system's primary when it has none).
class SpaceBody {
  SpaceBody({
    required this.id,
    required this.name,
    required this.kind,
    this.parentId,
    double mass = 1,
    double radius = 1,
    double distance = 40,
    this.speed,
    this.phase = 0,
    double dayHours = 24,
    this.style = 'rocky',
    this.color = 0xFF7FA8FF,
    this.seed = 1,
    this.ring = false,
    double temperature = 5800,
  })  : mass = _clamp(mass, minMass, maxMass),
        radius = _clamp(radius, minRadius, maxRadius),
        distance = _clamp(distance, minDistance, maxDistance),
        dayHours = dayHours.abs() < 1 ? (dayHours.isNegative ? -1 : 1) : _clamp(dayHours, -500, 500),
        temperature = _clamp(temperature, 2500, 30000);

  static const minMass = 0.001, maxMass = 20000.0;
  static const minRadius = 0.1, maxRadius = 12.0;
  static const minDistance = 2.0, maxDistance = 400.0;
  static const maxSpeed = 80.0;

  final String id;
  String name;
  BodyKind kind;
  String? parentId;
  double mass, radius, distance;

  /// Orbital speed; null means "circular orbit" (computed from the parent's mass).
  double? speed;

  /// Starting angle around the parent, degrees.
  double phase;

  /// Visual day length in hours; negative spins backwards.
  double dayHours;
  String style;
  int color;
  double seed;
  bool ring;
  double temperature;

  double get volume => 4 / 3 * math.pi * radius * radius * radius;
  double get density => mass / volume;
  double get surfaceGravity => kG * mass / (radius * radius);

  /// Changing density keeps mass and resizes the body.
  void setDensity(double rho) {
    if (rho <= 0 || rho.isNaN) return;
    radius = _clamp(math.pow(3 * mass / (4 * math.pi * rho), 1 / 3).toDouble(), minRadius, maxRadius);
  }

  /// Changing surface gravity keeps radius and changes mass.
  void setSurfaceGravity(double g) {
    if (g <= 0 || g.isNaN) return;
    mass = _clamp(g * radius * radius / kG, minMass, maxMass);
  }

  void setMass(double m) => mass = _clamp(m, minMass, maxMass);
  void setRadius(double r) => radius = _clamp(r, minRadius, maxRadius);
  void setDistance(double d) => distance = _clamp(d, minDistance, maxDistance);
  void setSpeed(double? v) => speed = v == null ? null : _clamp(v, 0, maxSpeed);

  SpaceBody copy() => SpaceBody.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'kind': kind.name, 'parentId': parentId, 'mass': mass, 'radius': radius,
        'distance': distance, 'speed': speed, 'phase': phase, 'dayHours': dayHours, 'style': style,
        'color': color, 'seed': seed, 'ring': ring, 'temperature': temperature,
      };

  static double _d(Object? v, double fb) => v is num && v.isFinite ? v.toDouble() : fb;

  factory SpaceBody.fromJson(Map<String, dynamic> j) {
    final kind = BodyKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => BodyKind.planet);
    final style = surfaceStyles.contains(j['style']) ? j['style'] as String : 'rocky';
    final name = (j['name'] is String && (j['name'] as String).trim().isNotEmpty) ? (j['name'] as String).trim() : 'Body';
    return SpaceBody(
      id: j['id'] is String ? j['id'] as String : 'b${DateTime.now().microsecondsSinceEpoch}',
      name: name.length > 24 ? name.substring(0, 24) : name,
      kind: kind,
      parentId: j['parentId'] is String ? j['parentId'] as String : null,
      mass: _d(j['mass'], 1), radius: _d(j['radius'], 1), distance: _d(j['distance'], 40),
      speed: j['speed'] is num ? _d(j['speed'], 0) : null,
      phase: _d(j['phase'], 0), dayHours: _d(j['dayHours'], 24), style: style,
      color: j['color'] is int ? j['color'] as int : 0xFF7FA8FF,
      seed: _d(j['seed'], 1), ring: j['ring'] == true, temperature: _d(j['temperature'], 5800),
    );
  }
}

class SpaceSystem {
  SpaceSystem({required this.name, required this.bodies, DateTime? savedAt}) : savedAt = savedAt ?? DateTime.now();
  String name;
  final List<SpaceBody> bodies;
  DateTime savedAt;

  SpaceBody? byId(String? id) {
    for (final b in bodies) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// The body everything without a parent orbits: the heaviest star or black hole.
  SpaceBody? get primary {
    SpaceBody? best;
    for (final b in bodies) {
      if (b.parentId != null || !(b.kind == BodyKind.star || b.kind == BodyKind.blackhole)) continue;
      if (best == null || b.mass > best.mass) best = b;
    }
    return best;
  }

  /// Bodies that may act as a parent for [child] (never itself or its own satellites).
  List<SpaceBody> parentsFor(SpaceBody child) => bodies.where((b) {
        if (b.id == child.id) return false;
        String? p = b.parentId;
        while (p != null) {
          if (p == child.id) return false;
          p = byId(p)?.parentId;
        }
        return true;
      }).toList();

  /// Removing a body also removes everything orbiting it.
  void remove(String id) {
    final doomed = {id};
    var grew = true;
    while (grew) {
      grew = false;
      for (final b in bodies) {
        if (b.parentId != null && doomed.contains(b.parentId) && doomed.add(b.id)) grew = true;
      }
    }
    bodies.removeWhere((b) => doomed.contains(b.id));
  }

  double circularSpeedFor(SpaceBody b) {
    final p = b.parentId != null ? byId(b.parentId) : primary;
    if (p == null || p.id == b.id) return 0;
    return math.sqrt(kG * (p.mass + b.mass) / b.distance);
  }

  /// Initial positions and velocities for the N-body engine. The whole system
  /// is shifted so its total momentum is zero and it does not drift away.
  List<Map<String, dynamic>> toSimBodies() {
    final prim = primary;
    final placed = <String, List<double>>{}; // id -> [x, z, vx, vz]
    List<double> place(SpaceBody b, Set<String> visiting) {
      final cached = placed[b.id];
      if (cached != null) return cached;
      if (b.id == prim?.id || !visiting.add(b.id)) return placed[b.id] = [0, 0, 0, 0];
      final parent = b.parentId != null ? byId(b.parentId) : (prim?.id == b.id ? null : prim);
      final origin = parent == null ? [0.0, 0.0, 0.0, 0.0] : place(parent, visiting);
      if (parent == null) return placed[b.id] = [b.distance, 0, 0, 0];
      final a = b.phase * math.pi / 180;
      final v = b.speed ?? circularSpeedFor(b);
      return placed[b.id] = [
        origin[0] + b.distance * math.cos(a),
        origin[1] + b.distance * math.sin(a),
        origin[2] - v * math.sin(a),
        origin[3] + v * math.cos(a),
      ];
    }

    for (final b in bodies) {
      place(b, <String>{});
    }
    var m = 0.0, px = 0.0, pz = 0.0;
    for (final b in bodies) {
      final s = placed[b.id]!;
      m += b.mass;
      px += b.mass * s[2];
      pz += b.mass * s[3];
    }
    final cvx = m > 0 ? px / m : 0, cvz = m > 0 ? pz / m : 0;
    return [
      for (final b in bodies)
        {
          'id': b.id, 'name': b.name, 'kind': b.kind.name, 'm': b.mass, 'r': b.radius,
          'x': placed[b.id]![0], 'y': 0.0, 'z': placed[b.id]![1],
          'vx': placed[b.id]![2] - cvx, 'vy': 0.0, 'vz': placed[b.id]![3] - cvz,
          'spin': 2 * math.pi / b.dayHours * 2.4,
          'temp': b.temperature,
          'vis': _vis(b),
        }
    ];
  }

  static Map<String, dynamic> _vis(SpaceBody b) {
    final r = ((b.color >> 16) & 0xFF) / 255, g = ((b.color >> 8) & 0xFF) / 255, bl = (b.color & 0xFF) / 255;
    return {
      'style': b.style, 'seed': b.seed, 'tint': b.style != 'earth' || b.color != 0xFF7FA8FF,
      'c1': [r, g, bl],
      'c2': [r * 0.6 + 0.4, g * 0.6 + 0.4, bl * 0.6 + 0.4],
      'c3': [r * 0.55, g * 0.55, bl * 0.55],
      if (b.style == 'gas' || b.style == 'ice' || b.style == 'earth' || b.style == 'venus') 'atmo': [r * 0.6 + 0.3, g * 0.6 + 0.3, bl * 0.6 + 0.4],
      if (b.ring) 'ring': {'inner': 1.3, 'outer': 2.3, 'kind': 'saturn'},
      'trail': b.color & 0xFFFFFF,
    };
  }

  Map<String, dynamic> toJson() => {'name': name, 'savedAt': savedAt.toIso8601String(), 'bodies': bodies.map((b) => b.toJson()).toList()};

  factory SpaceSystem.fromJson(Map<String, dynamic> j) {
    final list = j['bodies'] is List ? j['bodies'] as List : const [];
    final bodies = <SpaceBody>[];
    final ids = <String>{};
    for (final e in list.take(maxBodies)) {
      if (e is! Map) continue;
      final b = SpaceBody.fromJson(Map<String, dynamic>.from(e));
      if (ids.add(b.id)) bodies.add(b);
    }
    for (final b in bodies) {
      if (b.parentId != null && !ids.contains(b.parentId)) b.parentId = null;
    }
    final name = j['name'] is String && (j['name'] as String).trim().isNotEmpty ? (j['name'] as String).trim() : 'My System';
    return SpaceSystem(name: name, bodies: bodies, savedAt: DateTime.tryParse('${j['savedAt']}'));
  }

  SpaceSystem copy() => SpaceSystem.fromJson(toJson());

  static const maxBodies = 40;

  static SpaceSystem starter() => SpaceSystem(name: 'My System', bodies: [
        SpaceBody(id: 'star', name: 'Aster', kind: BodyKind.star, mass: 1000, radius: 4, temperature: 5800),
        SpaceBody(id: 'p1', name: 'Ember', kind: BodyKind.planet, mass: 0.6, radius: 0.8, distance: 24, phase: 30, style: 'lava', color: 0xFFFF7A3D, seed: 2),
        SpaceBody(id: 'p2', name: 'Thalassa', kind: BodyKind.planet, mass: 1.2, radius: 1.2, distance: 42, phase: 160, style: 'earth', seed: 4.7),
        SpaceBody(id: 'm1', name: 'Selene', kind: BodyKind.moon, parentId: 'p2', mass: 0.02, radius: 0.35, distance: 4, phase: 0, style: 'rocky', color: 0xFFB8B8C0, seed: 9),
        SpaceBody(id: 'p3', name: 'Goliath', kind: BodyKind.planet, mass: 18, radius: 2.8, distance: 78, phase: 250, style: 'gas', color: 0xFFE0B080, seed: 6.6, ring: true, dayHours: 10),
      ]);
}

/// Ready-made experiments for the gravity sandbox, already in engine format.
class SandboxPresets {
  static const ids = ['system', 'binary', 'figure8', 'collision', 'formation', 'blackhole'];
  static const names = {
    'system': 'Star System', 'binary': 'Binary Stars', 'figure8': 'Three-Body Dance',
    'collision': 'Collision Course', 'formation': 'Planet Formation', 'blackhole': 'Black Hole',
  };
  static const timeScales = {'system': 3.0, 'binary': 4.0, 'figure8': 6.0, 'collision': 3.0, 'formation': 4.0, 'blackhole': 5.0};

  static Map<String, dynamic> _b(String id, String name, String kind, double m, double r, double x, double z, double vx, double vz,
          [Map<String, dynamic>? vis, double temp = 5800]) =>
      {'id': id, 'name': name, 'kind': kind, 'm': m, 'r': r, 'x': x, 'y': 0.0, 'z': z, 'vx': vx, 'vy': 0.0, 'vz': vz, 'temp': temp, 'vis': ?vis};

  static Map<String, dynamic> _look(String style, List<double> c, double seed) => {
        'style': style, 'seed': seed, 'tint': style != 'earth', 'c1': c,
        'c2': [c[0] * 0.6 + 0.4, c[1] * 0.6 + 0.4, c[2] * 0.6 + 0.4], 'c3': [c[0] * 0.55, c[1] * 0.55, c[2] * 0.55],
      };

  static List<Map<String, dynamic>> build(String id) {
    switch (id) {
      case 'binary':
        final v = math.sqrt(kG * 500 / (2 * 40));
        final vp = math.sqrt(kG * 1000 / 110);
        return [
          _b('a', 'Castor', 'star', 500, 3, -20, 0, 0, -v, null, 4200),
          _b('b', 'Pollux', 'star', 500, 3, 20, 0, 0, v, null, 9000),
          _b('p', 'Tatoo', 'planet', 1, 1, 110, 0, 0, vp, _look('mars', [0.9, 0.6, 0.4], 3)),
        ];
      case 'figure8':
        const l = 30.0, m = 300.0;
        final s = math.sqrt(kG * m / l);
        const x1 = -0.97000436, z1 = 0.24308753, v3x = -0.93240737, v3z = -0.86473146;
        return [
          _b('a', 'Alpha', 'star', m, 1.6, x1 * l, z1 * l, -v3x / 2 * s, -v3z / 2 * s, null, 4000),
          _b('b', 'Beta', 'star', m, 1.6, -x1 * l, -z1 * l, -v3x / 2 * s, -v3z / 2 * s, null, 6000),
          _b('c', 'Gamma', 'star', m, 1.6, 0, 0, v3x * s, v3z * s, null, 10000),
        ];
      case 'collision':
        final v = math.sqrt(kG * 800 / 40);
        return [
          _b('s', 'Helios', 'star', 800, 4, 0, 0, 0, 0),
          _b('a', 'Ares', 'planet', 2, 1.3, 40, 0, 0, v, _look('mars', [0.85, 0.45, 0.3], 3.3)),
          _b('b', 'Nyx', 'planet', 1.5, 1.1, -40, 0, 0, v, _look('ice', [0.5, 0.75, 1.0], 7.1)),
        ];
      case 'formation':
        final rnd = math.Random(42);
        final list = [_b('s', 'Protostar', 'star', 1000, 4, 0, 0, 0, 0, null, 5200)];
        for (var i = 0; i < 220; i++) {
          final d = 18 + rnd.nextDouble() * 72, a = rnd.nextDouble() * math.pi * 2;
          final v = math.sqrt(kG * 1000 / d) * (0.97 + rnd.nextDouble() * 0.06);
          list.add(_b('d$i', 'Planetesimal', 'planet', 0.02, 0.25, d * math.cos(a), d * math.sin(a), -v * math.sin(a), v * math.cos(a)));
        }
        return list;
      case 'blackhole':
        Map<String, dynamic> orbit(String id, String name, String kind, double m, double r, double d, double a, [double temp = 5800, Map<String, dynamic>? vis]) {
          final v = math.sqrt(kG * 4000 / d);
          return _b(id, name, kind, m, r, d * math.cos(a), d * math.sin(a), -v * math.sin(a), v * math.cos(a), vis, temp);
        }
        return [
          _b('bh', 'Black Hole', 'blackhole', 4000, 2, 0, 0, 0, 0),
          orbit('s1', 'Blue Giant', 'star', 40, 1.6, 45, 0, 12000),
          orbit('s2', 'Red Dwarf', 'star', 20, 1.1, 70, 2.1, 3300),
          orbit('s3', 'Yellow Star', 'star', 30, 1.4, 100, 4.2, 5800),
          orbit('p1', 'Rogue', 'planet', 1, 0.9, 130, 1.0, 5800, _look('ice', [0.6, 0.8, 1.0], 8)),
        ];
      default:
        final s = SpaceSystem.starter();
        return s.toSimBodies();
    }
  }
}
