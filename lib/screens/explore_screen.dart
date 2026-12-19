import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../ui/common.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';

/// Speeds in simulated days per real second.
const timeSpeeds = [(1 / 24, '1 hr/s'), (1.0, '1 day/s'), (7.0, '1 wk/s'), (30.0, '1 mo/s'), (365.0, '1 yr/s')];

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  String? _selected;
  double _speed = 1;
  bool _paused = false, _orbitView = false, _free = false;

  @override
  void initState() {
    super.initState();
    final app = AppScope.read(context);
    app.scene.setScene([
      {'type': 'mode', 'mode': 'solar'},
      {'type': 'time', 'speed': _speed, 'paused': false, 'date': DateTime.now().millisecondsSinceEpoch},
      {'type': 'view', 'preset': 'overview'},
    ]);
    _sub = app.scene.events.listen((m) {
      if (m['mode'] != 'solar') return;
      if (m['type'] == 'selected' || m['type'] == 'focused') {
        setState(() {
          _selected = m['id'] as String?;
          if (m['type'] == 'focused') _free = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _send(Map<String, dynamic> c) => AppScope.read(context).scene.send(c);

  void _focus(String id) {
    _send({'type': 'focus', 'id': id, 'orbit': _orbitView});
    setState(() {
      _selected = id;
      _free = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final body = app.catalog.byId(_selected);
    return SafeArea(
      child: Stack(children: [
        Column(children: [
          ListenableBuilder(
            listenable: app.scene,
            builder: (_, _) => TopBar(
              title: 'Solar System',
              subtitle: shortDate(app.scene.simDate),
              trailing: [GlassIconButton(icon: Icons.center_focus_strong_rounded, label: 'Reset camera', onTap: () {
                _send({'type': 'reset'});
                setState(() => _selected = null);
              })],
            ),
          ),
          const Spacer(),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: easeOutStrong,
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(a), child: c)),
            child: body == null
                ? Padding(
                    key: const ValueKey('hint'),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text('Tap a world to select · double-tap to fly there', style: Theme.of(context).textTheme.bodySmall),
                  )
                : Capped(key: ValueKey(body.id), child: _infoCard(app, body.id)),
          ),
          Capped(child: _timeBar()),
          const SizedBox(height: 8),
        ]),
        Positioned(
          right: 16,
          top: 76,
          child: Column(children: [
            GlassIconButton(
              icon: Icons.threesixty_rounded,
              label: 'Orbit view',
              active: _orbitView,
              onTap: () {
                setState(() => _orbitView = !_orbitView);
                _send({'type': 'orbitView', 'on': _orbitView});
              },
            ),
            const SizedBox(height: 10),
            GlassIconButton(
              icon: Icons.open_with_rounded,
              label: 'Free camera',
              active: _free,
              onTap: () {
                setState(() => _free = true);
                _send({'type': 'free'});
              },
            ),
            const SizedBox(height: 10),
            GlassIconButton(
              icon: Icons.label_outline_rounded,
              label: 'Labels',
              active: app.settings.labels,
              onTap: () => app.updateSettings((s) => s.labels = !s.labels),
            ),
            const SizedBox(height: 10),
            GlassIconButton(
              icon: Icons.blur_circular_rounded,
              label: 'Orbit lines',
              active: app.settings.orbits,
              onTap: () => app.updateSettings((s) => s.orbits = !s.orbits),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _infoCard(AppState app, String id) {
    final b = app.catalog.byId(id)!;
    final t = Theme.of(context).textTheme;
    final canExplore = app.catalog.explorable.any((e) => e.id == id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Glass(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Eyebrow(b.kindLabel, color: OC.ion),
                const SizedBox(height: 2),
                Text(b.name, style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w300, letterSpacing: 0.6)),
              ]),
            ),
            GlassIconButton(icon: Icons.close_rounded, label: 'Close', size: 36, onTap: () => setState(() => _selected = null)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _mini('Diameter', statOf(b, app.catalog, 'Diameter')),
            _mini('Gravity', statOf(b, app.catalog, 'Surface')),
            _mini(b.orbitDays != null ? 'Year' : 'Day', b.orbitDays != null ? statOf(b, app.catalog, 'Orbital') : statOf(b, app.catalog, 'Rotation')),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (canExplore) GlowButton(label: 'Explore Planet', compact: true, icon: Icons.travel_explore_rounded, onTap: () => app.push(Dest.planets, id)),
            Chip2(label: 'Fly to', icon: Icons.near_me_rounded, selected: false, onTap: () => _focus(id)),
            Chip2(label: 'Details', icon: Icons.info_outline_rounded, selected: false, onTap: () => showBodyDetails(context, id,
                onExplore: canExplore ? () => app.push(Dest.planets, id) : null, onMoon: _focus)),
          ]),
        ]),
      ),
    );
  }

  Widget _mini(String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Eyebrow(label),
          const SizedBox(height: 3),
          Text(value, style: Theme.of(context).textTheme.titleSmall!.copyWith(fontSize: 13), maxLines: 2),
        ]),
      );

  Widget _timeBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Glass(
        radius: 30,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(children: [
          GlassIconButton(
            icon: _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            label: _paused ? 'Play time' : 'Pause time',
            size: 40,
            onTap: () {
              setState(() => _paused = !_paused);
              _send({'type': 'time', 'paused': _paused});
            },
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [
                for (final (v, l) in timeSpeeds)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Chip2(label: l, selected: _speed == v, onTap: () {
                      setState(() => _speed = v);
                      _send({'type': 'time', 'speed': v});
                    }),
                  ),
                Chip2(label: 'Now', icon: Icons.today_rounded, selected: false, onTap: () => _send({'type': 'time', 'date': DateTime.now().millisecondsSinceEpoch})),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
