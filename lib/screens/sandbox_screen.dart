import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../sim/space_system.dart';
import '../ui/common.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';

const launchKinds = [('planet', 'Planet', Icons.public_rounded), ('moon', 'Moon', Icons.brightness_2_outlined), ('star', 'Star', Icons.wb_sunny_outlined), ('blackhole', 'Black hole', Icons.radio_button_checked_rounded)];

class SandboxScreen extends StatefulWidget {
  const SandboxScreen({super.key});
  @override
  State<SandboxScreen> createState() => _SandboxScreenState();
}

class _SandboxScreenState extends State<SandboxScreen> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  String _preset = 'system';
  bool _paused = false, _trails = true, _launch = false;
  double _speed = 3, _mass = 1;
  String _kind = 'planet';
  Map<String, dynamic> _stats = const {};

  @override
  void initState() {
    super.initState();
    final app = AppScope.read(context);
    _load('system');
    _sub = app.scene.events.listen((m) {
      if (!mounted) return;
      switch (m['type']) {
        case 'sandboxStats':
          setState(() => _stats = m);
        case 'collision':
          showToast(context, '${m['a']} absorbed ${m['b']}', icon: Icons.flare_rounded);
        case 'launched':
          showToast(context, 'Launched a ${m['kind'] == 'blackhole' ? 'black hole' : m['kind']}', icon: Icons.rocket_launch_rounded);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _load(String id) {
    _preset = id;
    _speed = SandboxPresets.timeScales[id] ?? 3;
    _paused = false;
    AppScope.read(context).scene.setScene([
      {'type': 'sandbox', 'bodies': SandboxPresets.build(id), 'timeScale': _speed, 'phi': id == 'figure8' ? 0.3 : 0.85},
      {'type': 'sandboxCtl', 'tool': _launch ? 'launch' : 'camera', 'trails': _trails, 'launchKind': _kind, 'launchMass': _mass},
    ]);
  }

  void _ctl(Map<String, dynamic> c) => AppScope.read(context).scene.send({'type': 'sandboxCtl', ...c});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Stack(children: [
        Column(children: [
          TopBar(title: 'Gravity Sandbox', subtitle: 'Newtonian N-body · leapfrog integrator', trailing: [
            GlassIconButton(icon: Icons.restart_alt_rounded, label: 'Restart experiment', onTap: () => setState(() => _load(_preset))),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
              for (final id in SandboxPresets.ids)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Chip2(label: SandboxPresets.names[id]!, selected: _preset == id, onTap: () => setState(() => _load(id))),
                ),
            ]),
          ),
          const Spacer(),
          if (_launch)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Drag across space to aim · release to launch', style: t.bodySmall!.copyWith(color: OC.solar)),
            ),
          Capped(child: _controls(t)),
          const SizedBox(height: 8),
        ]),
        Positioned(right: 16, top: 120, child: _hud(t)),
      ]),
    );
  }

  Widget _hud(TextTheme t) {
    String n(Object? v) => v is num ? v.toString() : '—';
    final drift = _stats['energyDrift'];
    return Glass(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _hudRow('Bodies', n(_stats['bodies'])),
        _hudRow('Mergers', n(_stats['collisions'])),
        _hudRow('Sim time', _stats['time'] is num ? (_stats['time'] as num).toStringAsFixed(0) : '—'),
        _hudRow('Energy drift', drift is num ? '${(drift * 100).toStringAsFixed(drift < 0.001 ? 4 : 2)}%' : '—'),
      ]),
    );
  }

  Widget _hudRow(String l, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 84, child: Eyebrow(l)),
          Text(v, style: const TextStyle(color: OC.ink, fontSize: 12.5, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      );

  Widget _controls(TextTheme t) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Glass(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            GlassIconButton(
              icon: _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              label: _paused ? 'Resume' : 'Pause',
              size: 40,
              onTap: () {
                setState(() => _paused = !_paused);
                _ctl({'paused': _paused});
              },
            ),
            const SizedBox(width: 6),
            const Icon(Icons.speed_rounded, size: 18, color: OC.inkDim),
            Expanded(
              child: Semantics(
                label: 'Time acceleration',
                child: Slider(
                  value: math.log(_speed) / math.ln10,
                  min: -0.3,
                  max: 1.4,
                  onChanged: (v) {
                    setState(() => _speed = math.pow(10, v).toDouble());
                    _ctl({'timeScale': _speed});
                  },
                ),
              ),
            ),
            Text('×${_speed.toStringAsFixed(1)}', style: t.bodySmall),
            const SizedBox(width: 6),
          ]),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            Chip2(label: 'Trails', icon: Icons.gesture_rounded, selected: _trails, onTap: () {
              setState(() => _trails = !_trails);
              _ctl({'trails': _trails});
            }),
            Chip2(label: 'Clear', icon: Icons.cleaning_services_outlined, selected: false, onTap: () => _ctl({'clearTrails': true})),
            Chip2(label: _launch ? 'Launching' : 'Launch', icon: Icons.rocket_launch_rounded, selected: _launch, onTap: () {
              setState(() => _launch = !_launch);
              _ctl({'tool': _launch ? 'launch' : 'camera'});
            }),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: easeOutStrong,
            child: !_launch
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final (id, label, icon) in launchKinds)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Chip2(label: label, icon: icon, selected: _kind == id, onTap: () {
                                setState(() => _kind = id);
                                _ctl({'launchKind': id});
                              }),
                            ),
                        ]),
                      ),
                      Row(children: [
                        const SizedBox(width: 6),
                        Text('Mass', style: t.bodySmall),
                        Expanded(
                          child: Slider(
                            value: _mass,
                            min: 0.2,
                            max: 10,
                            onChanged: (v) {
                              setState(() => _mass = v);
                              _ctl({'launchMass': v});
                            },
                          ),
                        ),
                        Text('×${_mass.toStringAsFixed(1)}', style: t.bodySmall),
                        const SizedBox(width: 6),
                      ]),
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }
}
