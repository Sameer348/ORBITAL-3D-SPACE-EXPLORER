import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital/data/catalog.dart';
import 'package:orbital/sim/space_system.dart';
import 'package:orbital/storage/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('catalog', () {
    final c = Catalog.parse(File('assets/data/bodies.json').readAsStringSync());

    test('has the Sun, nine planets/dwarf, moons and a comet with unique ids', () {
      expect(c.byId('sun'), isNotNull);
      expect(c.planets.length, 9);
      expect(c.bodies.where((b) => b.type == 'moon').length, greaterThanOrEqualTo(13));
      expect(c.byId('halley'), isNotNull);
      expect(c.bodies.map((b) => b.id).toSet().length, c.bodies.length);
    });

    test('every moon has a known parent and every planet an orbit for the engine', () {
      for (final m in c.bodies.where((b) => b.type == 'moon')) {
        expect(c.byId(m.parent), isNotNull, reason: m.id);
        expect(m.raw['vis']['visDist'], isA<num>(), reason: m.id);
      }
      for (final p in c.planets) {
        expect(p.raw['orbit'], isA<Map>(), reason: p.id);
      }
    });

    test('info rows render for every body', () {
      for (final b in c.bodies) {
        final rows = b.stats(c);
        expect(rows.length, greaterThanOrEqualTo(8));
        expect(rows.every((r) => r.$2.isNotEmpty), isTrue, reason: b.id);
      }
    });

    test('formatters', () {
      expect(formatMass(5.97e24), '5.97 × 10²⁴ kg');
      expect(groupDigits(142984), '142,984');
      expect(formatRotation(-5832.5), '243 days (retrograde)');
      expect(formatRotation(23.9), '23.9 hours');
      expect(formatPeriod(4331), '11.9 years');
      expect(formatDistance(1), '1 AU · 150 million km');
    });
  });

  group('space system', () {
    test('density and gravity edits keep the other quantity consistent', () {
      final b = SpaceBody(id: 'x', name: 'X', kind: BodyKind.planet, mass: 8, radius: 2);
      b.setDensity(b.density / 8);
      expect(b.radius, closeTo(4, 1e-9));
      expect(b.mass, 8);
      b.setSurfaceGravity(1);
      expect(b.mass, closeTo(16, 1e-9));
      expect(b.surfaceGravity, closeTo(1, 1e-9));
    });

    test('values are clamped at the trust boundary', () {
      final b = SpaceBody(id: 'x', name: 'X', kind: BodyKind.planet, mass: -5, radius: 1e9, distance: double.nan);
      expect(b.mass, SpaceBody.minMass);
      expect(b.radius, SpaceBody.maxRadius);
      expect(b.distance, SpaceBody.minDistance);
      b.setDensity(-1);
      expect(b.radius, SpaceBody.maxRadius);
    });

    test('sim bodies: circular speeds, moons ride their planet, zero net momentum', () {
      final s = SpaceSystem.starter();
      final sim = s.toSimBodies();
      Map<String, dynamic> by(String id) => sim.firstWhere((e) => e['id'] == id);
      final star = by('star'), p2 = by('p2'), moon = by('m1');
      final rel = math.sqrt(math.pow(p2['vx'] - star['vx'], 2) + math.pow(p2['vz'] - star['vz'], 2));
      expect(rel, closeTo(math.sqrt(1001.2 / 42), 1e-9));
      final d = math.sqrt(math.pow(moon['x'] - p2['x'], 2) + math.pow(moon['z'] - p2['z'], 2));
      expect(d, closeTo(4, 1e-9));
      final mv = math.sqrt(math.pow(moon['vx'] - p2['vx'], 2) + math.pow(moon['vz'] - p2['vz'], 2));
      expect(mv, closeTo(math.sqrt((1.2 + 0.02) / 4), 1e-9));
      var px = 0.0, pz = 0.0;
      for (final b in sim) {
        px += b['m'] * b['vx'];
        pz += b['m'] * b['vz'];
      }
      expect(px.abs() + pz.abs(), lessThan(1e-9));
    });

    test('removing a planet removes its moons; parents exclude own satellites', () {
      final s = SpaceSystem.starter();
      expect(s.parentsFor(s.byId('p2')!).any((b) => b.id == 'm1'), isFalse);
      s.remove('p2');
      expect(s.byId('m1'), isNull);
    });

    test('json round trip drops dangling parents and bad fields', () {
      final s = SpaceSystem.fromJson({
        'name': '  ',
        'bodies': [
          {'id': 'a', 'kind': 'star', 'mass': 'lots'},
          {'id': 'b', 'kind': 'moon', 'parentId': 'ghost', 'style': '<script>'},
          {'id': 'a', 'kind': 'planet'},
          'junk',
        ],
      });
      expect(s.name, 'My System');
      expect(s.bodies.length, 2);
      expect(s.byId('a')!.mass, 1);
      expect(s.byId('b')!.parentId, isNull);
      expect(s.byId('b')!.style, 'rocky');
      expect(SpaceSystem.fromJson(s.toJson()).toJson(), s.toJson());
    });

    test('every preset builds finite bodies', () {
      for (final id in SandboxPresets.ids) {
        final list = SandboxPresets.build(id);
        expect(list, isNotEmpty);
        for (final b in list) {
          for (final k in ['m', 'r', 'x', 'z', 'vx', 'vz']) {
            expect((b[k] as num).isFinite, isTrue, reason: '$id ${b['id']} $k');
          }
        }
      }
    });
  });

  group('stores', () {
    test('settings and systems persist locally, corrupt data falls back', () async {
      SharedPreferences.setMockInitialValues({'systems.v1': 'not json', 'settings.v1': '{"quality":"warp9"}'});
      final st = await Stores.open();
      expect(st.loadSystems(), isEmpty);
      expect(st.loadSettings().quality, 'auto');
      final s = SpaceSystem.starter()..name = 'Alpha';
      await st.saveSystem(s);
      await st.saveSystem(s.copy()..name = 'Beta');
      final list = await st.saveSystem(s.copy()..bodies.removeLast());
      expect(list.map((e) => e.name), ['Alpha', 'Beta']);
      expect(list.first.bodies.length, 4);
      expect((await st.deleteSystem('Alpha')).map((e) => e.name), ['Beta']);
      await st.saveSettings(Settings(quality: 'ultra', labels: false));
      expect(st.loadSettings().quality, 'ultra');
      expect(st.loadSettings().labels, isFalse);
    });
  });
}
