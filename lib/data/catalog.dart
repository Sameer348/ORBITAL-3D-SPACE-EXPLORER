import 'dart:convert';

import 'package:flutter/services.dart';

/// One celestial body from assets/data/bodies.json (the same file feeds the 3D engine).
class CelestialBody {
  CelestialBody(this.raw)
      : id = raw['id'] as String,
        name = raw['name'] as String,
        type = raw['type'] as String,
        parent = raw['parent'] as String?,
        diameterKm = (raw['diameterKm'] as num).toDouble(),
        massKg = (raw['massKg'] as num).toDouble(),
        gravity = (raw['gravity'] as num).toDouble(),
        tempC = raw['tempC'] as String,
        rotationHours = (raw['rotationHours'] as num).toDouble(),
        orbitDays = (raw['orbitDays'] as num?)?.toDouble(),
        distanceAU = (raw['distanceAU'] as num?)?.toDouble(),
        distanceKm = (raw['distanceKm'] as num?)?.toDouble(),
        tilt = (raw['tilt'] as num?)?.toDouble() ?? 0,
        atmosphere = raw['atmosphere'] as String,
        moons = raw['moons'] as String,
        summary = raw['summary'] as String,
        facts = List<String>.from(raw['facts'] as List);

  final Map<String, dynamic> raw;
  final String id, name, type, tempC, atmosphere, moons, summary;
  final String? parent;
  final double diameterKm, massKg, gravity, rotationHours, tilt;
  final double? orbitDays, distanceAU, distanceKm;
  final List<String> facts;

  String get kindLabel => switch (type) {
        'star' => 'G-type Star',
        'dwarf' => 'Dwarf Planet',
        'moon' => 'Moon',
        'comet' => 'Periodic Comet',
        _ => const {'jupiter', 'saturn'}.contains(id) ? 'Gas Giant' : const {'uranus', 'neptune'}.contains(id) ? 'Ice Giant' : 'Terrestrial Planet',
      };

  /// Label/value rows for the information panel.
  List<(String, String)> stats(Catalog c) => [
        ('Diameter', '${groupDigits(diameterKm)} km'),
        ('Mass', formatMass(massKg)),
        if (parent != null) ('Distance from ${c.byId(parent!)?.name ?? parent}', '${groupDigits(distanceKm ?? 0)} km')
        else if (type != 'star') ('Distance from Sun', formatDistance(distanceAU ?? 0)),
        ('Surface gravity', '${trimNum(gravity)} m/s²'),
        ('Temperature', '$tempC °C'),
        ('Rotation period', formatRotation(rotationHours)),
        if (orbitDays != null) ('Orbital period', formatPeriod(orbitDays!)),
        ('Axial tilt', '${trimNum(tilt)}°'),
        ('Atmosphere', atmosphere),
        (type == 'star' ? 'Planets' : 'Moons', moons),
      ];
}

class Catalog {
  Catalog(this.bodies, this.rawJson);
  final List<CelestialBody> bodies;
  final List<dynamic> rawJson;

  static Future<Catalog> load([AssetBundle? bundle]) async {
    final text = await (bundle ?? rootBundle).loadString('assets/data/bodies.json');
    return Catalog.parse(text);
  }

  static Catalog parse(String text) {
    final list = (jsonDecode(text) as Map<String, dynamic>)['bodies'] as List;
    return Catalog([for (final b in list) CelestialBody(b as Map<String, dynamic>)], list);
  }

  CelestialBody? byId(String? id) {
    for (final b in bodies) {
      if (b.id == id) return b;
    }
    return null;
  }

  List<CelestialBody> get planets => bodies.where((b) => b.type == 'planet' || b.type == 'dwarf').toList();
  List<CelestialBody> moonsOf(String id) => bodies.where((b) => b.parent == id).toList();

  /// Order used by the Planet Explorer carousel.
  List<CelestialBody> get explorable => [
        for (final b in bodies)
          if (b.type != 'moon' || const {'moon', 'io', 'europa', 'ganymede', 'titan', 'triton'}.contains(b.id)) b,
      ];
}

const _sup = {'-': '⁻', '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹'};

String formatMass(double kg) {
  if (kg <= 0) return '—';
  final s = kg.toStringAsExponential(2).split('e');
  final exp = int.parse(s[1]).toString().split('').map((c) => _sup[c]).join();
  return '${s[0]} × 10$exp kg';
}

String groupDigits(double v) {
  final s = v >= 100 ? v.round().toString() : trimNum(v);
  final parts = s.split('.');
  final buf = StringBuffer();
  for (var i = 0; i < parts[0].length; i++) {
    if (i > 0 && (parts[0].length - i) % 3 == 0) buf.write(',');
    buf.write(parts[0][i]);
  }
  return parts.length > 1 ? '$buf.${parts[1]}' : buf.toString();
}

String trimNum(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e9) return v.round().toString();
  final s = v.abs() < 0.1 ? v.toStringAsPrecision(2) : v.toStringAsFixed(v.abs() < 10 ? 2 : 1);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

String formatDistance(double au) => '${trimNum(au)} AU · ${groupDigits(au * 149.6)} million km';

String formatRotation(double hours) {
  final retro = hours < 0 ? ' (retrograde)' : '';
  final h = hours.abs();
  return h < 48 ? '${trimNum(h)} hours$retro' : '${trimNum(h / 24)} days$retro';
}

String formatPeriod(double days) {
  final retro = days < 0 ? ' (retrograde)' : '';
  final d = days.abs();
  return d < 700 ? '${trimNum(d)} days$retro' : '${trimNum(d / 365.25)} years$retro';
}
