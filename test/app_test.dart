import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital/app.dart';
import 'package:orbital/data/catalog.dart';
import 'package:orbital/storage/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _boot(WidgetTester t, {Size size = const Size(390, 844)}) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final app = AppState(Catalog.parse(File('assets/data/bodies.json').readAsStringSync()), await Stores.open());
  await t.pumpWidget(OrbitalApp(app: app));
  app.scene.onMessage('{"type":"ready","quality":"high"}');
  await t.pump(const Duration(seconds: 2));
  await _settle(t);
  return app;
}

/// The home screen animates its icons forever, so settle with fixed pumps.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls the first horizontal list until [f] is built and visible.
Future<void> _reveal(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 120, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right).first);
  await t.ensureVisible(f);
  await _settle(t);
}

Iterable<String> _types(AppState app) => app.scene.sent.map((c) => c['type'] as String);

void main() {
  testWidgets('home shows every section and navigates to each', (t) async {
    final app = await _boot(t);
    expect(find.text('ORBITAL'), findsOneWidget);
    const sections = {
      'Explore Solar System': 'Solar System',
      'Planet Explorer': 'Planet Explorer',
      'Gravity Sandbox': 'Gravity Sandbox',
      'Create Your System': 'My System',
      'Astronomy Learning': 'Astronomy Learning',
      'Cinematic Journeys': 'Cinematic Journeys',
    };
    for (final e in sections.entries) {
      await t.tap(find.text(e.key));
      await _settle(t);
      expect(find.text(e.value), findsWidgets, reason: e.key);
      expect(app.stack.length, 2);
      await t.tap(find.bySemanticsLabel('Back').first);
      await _settle(t);
      expect(app.stack.length, 1);
    }
    await t.tap(find.bySemanticsLabel('Settings'));
    await _settle(t);
    expect(find.text('Graphics quality'.toUpperCase()), findsOneWidget);
  });

  testWidgets('selecting a planet shows its panel and Explore Planet opens the close-up', (t) async {
    final app = await _boot(t);
    app.push(Dest.explore);
    await _settle(t);
    expect(_types(app), contains('view'));
    app.scene.onMessage('{"type":"selected","id":"saturn","mode":"solar"}');
    await _settle(t);
    expect(find.text('Saturn'), findsOneWidget);
    expect(find.text('Gas Giant'.toUpperCase()), findsOneWidget);
    await t.tap(find.text('Explore Planet'));
    await _settle(t);
    expect(app.route.page, Dest.planets);
    expect(app.scene.sent.last, containsPair('id', 'saturn'));
    expect(find.text('SATURN'), findsOneWidget);
  });

  testWidgets('sandbox presets send engine-ready bodies', (t) async {
    final app = await _boot(t);
    app.push(Dest.sandbox);
    await _settle(t);
    await _reveal(t, find.text('Three-Body Dance'));
    await t.tap(find.text('Three-Body Dance'));
    await _settle(t);
    final cmd = app.scene.sent.lastWhere((c) => c['type'] == 'sandbox');
    expect((cmd['bodies'] as List).length, 3);
    app.scene.onMessage('{"type":"sandboxStats","bodies":3,"collisions":0,"time":12.5,"energyDrift":0.00001}');
    await _settle(t);
    expect(find.text('0.0010%'), findsOneWidget);
  });

  testWidgets('creator: add a planet, undo it, and save locally', (t) async {
    final app = await _boot(t);
    app.push(Dest.creator);
    await _settle(t);
    expect(find.text('Thalassa'), findsWidgets);
    await _reveal(t, find.text('Add'));
    await t.tap(find.text('Add'));
    await _settle(t);
    await t.tap(find.text('Planet').last);
    await _settle(t);
    expect(find.text('Planet 4'), findsWidgets);
    await t.tap(find.bySemanticsLabel('Undo'));
    await _settle(t);
    expect(find.text('Planet 4'), findsNothing);
    await t.tap(find.bySemanticsLabel('Save'));
    await _settle(t);
    await t.enterText(find.byType(TextField).last, 'Kepler Test');
    await t.tap(find.text('Save').last);
    await _settle(t);
    expect(app.stores.loadSystems().single.name, 'Kepler Test');
  });

  testWidgets('lesson steps drive the scene and finish returns to the list', (t) async {
    final app = await _boot(t);
    app.push(Dest.learn);
    await _settle(t);
    await t.tap(find.text('Gravity'));
    await _settle(t);
    expect(find.text('Newton\'s law'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.tap(find.text('Next'));
      await _settle(t);
    }
    expect(app.scene.sent.last, containsPair('tool', 'launch'));
    await t.tap(find.text('Finish'));
    await _settle(t);
    expect(app.route.page, Dest.learn);
  });

  testWidgets('quality change persists and reloads the engine; layout fits a tablet', (t) async {
    final app = await _boot(t, size: const Size(1024, 1366));
    app.push(Dest.settings);
    await _settle(t);
    await t.tap(find.text('Ultra'));
    await _settle(t);
    expect(app.stores.loadSettings().quality, 'ultra');
    expect(app.scene.ready, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('malformed engine messages are ignored', (t) async {
    final app = await _boot(t);
    app.scene.onMessage('not json');
    app.scene.onMessage('{"type": 5}');
    app.scene.onMessage('[1,2]');
    await t.pump();
    expect(t.takeException(), isNull);
    expect(app.scene.ready, isTrue);
  });
}
