import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../scene/scene_controller.dart';
import '../ui/common.dart';
import '../ui/glass.dart';
import '../ui/orbit_icons.dart';
import '../ui/theme.dart';

const journeys = [
  ('grand', 'The Grand Tour', 'Sun to Pluto in one sweeping flight', '14 stops'),
  ('rings', 'Ring Dive', 'Skim Saturn\'s ring plane and its moons', '5 stops'),
  ('jovian', 'Jovian Moons', 'Io, Europa, Ganymede and Callisto', '6 stops'),
  ('comet', 'Comet Chase', 'Ride along with Halley in 2061', '3 stops'),
  ('deep', 'Deep Space', 'A spiral galaxy and a black hole', '4 stops'),
];

class JourneysScreen extends StatefulWidget {
  const JourneysScreen({super.key});
  @override
  State<JourneysScreen> createState() => _JourneysScreenState();
}

class _JourneysScreenState extends State<JourneysScreen> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  late final SceneController _scene = AppScope.read(context).scene;
  bool _ship = true, _playing = false, _paused = false, _ended = false;
  String? _journey;
  Map<String, dynamic>? _step;

  @override
  void initState() {
    super.initState();
    final scene = _scene;
    _idle(scene);
    _sub = scene.events.listen((m) {
      if (!mounted) return;
      if (m['type'] == 'tourStep') setState(() => _step = m);
      if (m['type'] == 'tourEnd') setState(() => _ended = true);
    });
  }

  void _idle(SceneController scene) => scene.setScene([
        {'type': 'mode', 'mode': 'solar'},
        {'type': 'time', 'speed': 1, 'paused': false},
        {'type': 'view', 'preset': 'home'},
      ]);

  @override
  void dispose() {
    _sub?.cancel();
    _scene.send({'type': 'tourCtl', 'action': 'stop'});
    super.dispose();
  }

  void _start(String id) {
    setState(() {
      _journey = id;
      _playing = true;
      _paused = false;
      _ended = false;
      _step = null;
    });
    AppScope.read(context).scene.setScene([
      {'type': 'time', 'speed': 0.5, 'paused': false, 'date': DateTime.now().millisecondsSinceEpoch},
      {'type': 'tour', 'id': id, 'ship': _ship},
    ]);
  }

  void _stop() {
    final scene = AppScope.read(context).scene;
    scene.send({'type': 'tourCtl', 'action': 'stop'});
    _idle(scene);
    setState(() => _playing = false);
  }

  @override
  Widget build(BuildContext context) => SafeArea(child: _playing ? _player() : _list());

  Widget _list() {
    final t = Theme.of(context).textTheme;
    return Column(children: [
      const TopBar(title: 'Cinematic Journeys', subtitle: 'Sit back — the camera flies for you'),
      const SizedBox(height: 12),
      Capped(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Glass(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(children: [
              const Icon(Icons.rocket_launch_outlined, color: OC.ion, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text('Spacecraft camera', style: t.titleSmall)),
              Switch(value: _ship, onChanged: (v) => setState(() => _ship = v)),
            ]),
          ),
        ),
      ),
      Expanded(
        child: Capped(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
            for (final (id, title, sub, stops) in journeys)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Pressable(
                  semanticLabel: 'Play $title',
                  onTap: () => _start(id),
                  child: Glass(
                    child: Row(children: [
                      const OrbitIcon(OrbitGlyph.journey, size: 40, t: 0.3),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(title, style: t.titleMedium),
                          const SizedBox(height: 2),
                          Text(sub, style: t.bodySmall),
                          const SizedBox(height: 6),
                          Eyebrow(stops),
                        ]),
                      ),
                      const Icon(Icons.play_circle_fill_rounded, color: OC.ion, size: 34),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    ]);
  }

  Widget _player() {
    final t = Theme.of(context).textTheme;
    final scene = AppScope.read(context).scene;
    final s = _step;
    final count = (s?['count'] as num?)?.toInt() ?? 1;
    final index = (s?['index'] as num?)?.toInt() ?? 0;
    return Column(children: [
      TopBar(
        title: journeys.firstWhere((j) => j.$1 == _journey).$2,
        subtitle: _ended ? 'Journey complete' : 'Stop ${index + 1} of $count',
        onBack: _stop,
        trailing: [
          GlassIconButton(icon: Icons.rocket_launch_outlined, label: 'Spacecraft camera', active: _ship, onTap: () {
            setState(() => _ship = !_ship);
            scene.send({'type': 'tourCtl', 'action': 'ship'});
          }),
        ],
      ),
      const Spacer(),
      Capped(
        max: 600,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Glass(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _ended ? 1 : (index + 1) / count),
                  duration: const Duration(milliseconds: 500),
                  curve: easeOutStrong,
                  builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 2, color: OC.ion, backgroundColor: const Color(0x22FFFFFF)),
                ),
              ),
              const SizedBox(height: 14),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                switchInCurve: easeOutStrong,
                layoutBuilder: (c, p) => Stack(alignment: Alignment.topLeft, children: [...p, ?c]),
                child: Column(
                  key: ValueKey('${_ended}_$index'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_ended ? 'Journey complete' : '${s?['title'] ?? 'Departing…'}', style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w300, letterSpacing: 0.8)),
                    const SizedBox(height: 6),
                    Text(_ended ? 'Drag to look around, or pick another journey.' : '${s?['text'] ?? ''}', style: t.bodyMedium!.copyWith(color: OC.ink.withValues(alpha: 0.85))),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                if (!_ended) ...[
                  GlassIconButton(
                    icon: _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    label: _paused ? 'Resume' : 'Pause',
                    size: 40,
                    onTap: () {
                      setState(() => _paused = !_paused);
                      scene.send({'type': 'tourCtl', 'action': _paused ? 'pause' : 'resume'});
                    },
                  ),
                  const SizedBox(width: 10),
                  GlassIconButton(icon: Icons.skip_next_rounded, label: 'Next stop', size: 40, onTap: () => scene.send({'type': 'tourCtl', 'action': 'next'})),
                ],
                const Spacer(),
                if (_ended) GlowButton(label: 'Replay', compact: true, icon: Icons.replay_rounded, onTap: () => _start(_journey!)),
                const SizedBox(width: 8),
                Chip2(label: _ended ? 'All journeys' : 'End', selected: false, onTap: _stop),
              ]),
            ]),
          ),
        ),
      ),
    ]);
  }
}
