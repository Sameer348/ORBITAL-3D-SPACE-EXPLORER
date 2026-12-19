import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../sim/space_system.dart';
import '../ui/common.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';

const _palette = [0xFF7FA8FF, 0xFF7FE3FF, 0xFFA391FF, 0xFFFF7A3D, 0xFFE0B080, 0xFFE06C6C, 0xFF8FD18A, 0xFFF2F2F2];
const _styleNames = {'rocky': 'Rocky', 'earth': 'Ocean world', 'mars': 'Desert', 'gas': 'Gas giant', 'ice': 'Ice giant', 'lava': 'Lava', 'europa': 'Ice shell', 'venus': 'Cloudy'};

class CreatorScreen extends StatefulWidget {
  const CreatorScreen({super.key});
  @override
  State<CreatorScreen> createState() => _CreatorScreenState();
}

class _CreatorScreenState extends State<CreatorScreen> {
  late SpaceSystem _sys;
  String? _sel;
  final List<Map<String, dynamic>> _history = [];
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _pushTimer;
  bool _panelOpen = true;
  bool _firstPush = true;

  @override
  void initState() {
    super.initState();
    _sys = SpaceSystem.starter();
    _sel = 'p2';
    _push(now: true);
    _sub = AppScope.read(context).scene.events.listen((m) {
      if (m['type'] == 'selected' && m['mode'] == 'sandbox' && _sys.byId(m['id'] as String?) != null) {
        setState(() {
          _sel = m['id'] as String;
          _panelOpen = true;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _pushTimer?.cancel();
    super.dispose();
  }

  /// Sends the system to the engine; slider drags are throttled to ~12 updates/s.
  void _push({bool now = false}) {
    void go() {
      final first = _firstPush;
      _firstPush = false;
      AppScope.read(context).scene.setScene([
        {'type': 'sandbox', 'bodies': _sys.toSimBodies(), 'timeScale': 3.0, 'keepCamera': !first, 'shiftY': 0.24},
        {'type': 'sandboxCtl', 'tool': 'camera', 'trails': true},
      ]);
    }

    if (now) {
      _pushTimer?.cancel();
      go();
    } else if (!(_pushTimer?.isActive ?? false)) {
      _pushTimer = Timer(const Duration(milliseconds: 80), () {
        if (mounted) go();
      });
    }
  }

  void _snapshot() {
    _history.add(_sys.toJson());
    if (_history.length > 60) _history.removeAt(0);
  }

  void _edit(void Function() change, {bool snapshot = true, bool now = false}) {
    if (snapshot) _snapshot();
    setState(change);
    _push(now: now);
  }

  void _undo() {
    if (_history.isEmpty) return;
    setState(() {
      _sys = SpaceSystem.fromJson(_history.removeLast());
      if (_sys.byId(_sel) == null) _sel = _sys.bodies.isEmpty ? null : _sys.bodies.first.id;
    });
    _push(now: true);
  }

  Future<void> _reset() async {
    final ok = await _confirm('Start over?', 'This replaces the current system with the starter system. You can undo this.');
    if (ok != true) return;
    _edit(() {
      _sys = SpaceSystem.starter();
      _sel = 'p2';
    }, now: true);
  }

  void _add(BodyKind kind) {
    if (_sys.bodies.length >= SpaceSystem.maxBodies) {
      showToast(context, 'A system can hold up to ${SpaceSystem.maxBodies} bodies', icon: Icons.info_outline_rounded);
      return;
    }
    final rnd = math.Random();
    final id = 'b${DateTime.now().microsecondsSinceEpoch}';
    final n = _sys.bodies.where((b) => b.kind == kind).length + 1;
    final parent = kind == BodyKind.moon ? (_sys.byId(_sel)?.kind == BodyKind.planet ? _sel : _sys.bodies.where((b) => b.kind == BodyKind.planet).firstOrNull?.id) : null;
    if (kind == BodyKind.moon && parent == null) {
      showToast(context, 'Add a planet first, then give it moons', icon: Icons.info_outline_rounded);
      return;
    }
    final style = surfaceStyles[rnd.nextInt(surfaceStyles.length)];
    final b = switch (kind) {
      BodyKind.star => SpaceBody(id: id, name: 'Star $n', kind: kind, mass: 300, radius: 2.5, distance: 160, phase: rnd.nextDouble() * 360, temperature: 3500 + rnd.nextDouble() * 7000),
      BodyKind.blackhole => SpaceBody(id: id, name: 'Black Hole $n', kind: kind, mass: 1500, radius: 1.5, distance: 180, phase: rnd.nextDouble() * 360),
      BodyKind.moon => SpaceBody(id: id, name: 'Moon $n', kind: kind, parentId: parent, mass: 0.02, radius: 0.35, distance: 4 + rnd.nextDouble() * 3, phase: rnd.nextDouble() * 360, style: 'rocky', color: 0xFFC8C8D0, seed: rnd.nextDouble() * 20),
      BodyKind.planet => SpaceBody(id: id, name: 'Planet $n', kind: kind, mass: 1, radius: 1, distance: 30 + rnd.nextDouble() * 100, phase: rnd.nextDouble() * 360, style: style, color: _palette[rnd.nextInt(_palette.length)], seed: rnd.nextDouble() * 20),
    };
    _edit(() {
      _sys.bodies.add(b);
      _sel = id;
      _panelOpen = true;
    }, now: true);
  }

  Future<bool?> _confirm(String title, String body, {String action = 'Continue'}) => showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
          ],
        ),
      );

  Future<void> _save() async {
    final app = AppScope.read(context);
    final name = await showDialog<String>(context: context, builder: (_) => _NameDialog(initial: _sys.name));
    if (name == null || name.isEmpty) return;
    final exists = app.stores.loadSystems().any((s) => s.name == name);
    if (exists && name != _sys.name && await _confirm('Replace “$name”?', 'A saved system already has this name.', action: 'Replace') != true) return;
    _sys.name = name;
    await app.stores.saveSystem(_sys);
    if (mounted) {
      setState(() {});
      showToast(context, 'Saved “$name”', icon: Icons.check_circle_outline_rounded);
    }
  }

  Future<void> _load() async {
    final app = AppScope.read(context);
    var list = app.stores.loadSystems();
    final picked = await showModalBottomSheet<SpaceSystem>(
      context: context,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Capped(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Glass(
              strong: true,
              radius: 26,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Saved systems', style: Theme.of(c).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (list.isEmpty)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text('Nothing saved yet. Build a system and tap Save.', style: Theme.of(c).textTheme.bodyMedium)),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.5),
                  child: ListView(shrinkWrap: true, children: [
                    for (final s in list)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.name, style: const TextStyle(color: OC.ink)),
                        subtitle: Text('${s.bodies.length} bodies · ${shortDate(s.savedAt)}', style: const TextStyle(color: OC.inkDim)),
                        onTap: () => Navigator.pop(c, s),
                        trailing: IconButton(
                          tooltip: 'Delete ${s.name}',
                          icon: const Icon(Icons.delete_outline_rounded, color: OC.danger),
                          onPressed: () async {
                            final ok = await _confirm('Delete “${s.name}”?', 'This saved system will be removed from this device.', action: 'Delete');
                            if (ok == true) {
                              final next = await app.stores.deleteSystem(s.name);
                              set(() => list = next);
                            }
                          },
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
    if (picked == null) return;
    _edit(() {
      _sys = picked.copy();
      _sel = _sys.bodies.isEmpty ? null : _sys.bodies.first.id;
    }, now: true);
  }

  @override
  Widget build(BuildContext context) {
    final sel = _sys.byId(_sel);
    final h = MediaQuery.sizeOf(context).height;
    return SafeArea(
      child: Column(children: [
        TopBar(title: _sys.name, subtitle: 'Create Your System · ${_sys.bodies.length} bodies', trailing: [
          GlassIconButton(icon: Icons.undo_rounded, label: 'Undo', onTap: _history.isEmpty ? null : _undo),
          GlassIconButton(icon: Icons.folder_open_rounded, label: 'Load', onTap: _load),
          GlassIconButton(icon: Icons.save_outlined, label: 'Save', onTap: _save),
        ]),
        const Spacer(),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final b in _sys.bodies)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Chip2(
                  label: b.name,
                  icon: switch (b.kind) {
                    BodyKind.star => Icons.wb_sunny_outlined,
                    BodyKind.moon => Icons.brightness_2_outlined,
                    BodyKind.blackhole => Icons.radio_button_checked_rounded,
                    BodyKind.planet => Icons.public_rounded,
                  },
                  selected: b.id == _sel,
                  onTap: () => setState(() {
                    _panelOpen = b.id != _sel || !_panelOpen;
                    _sel = b.id;
                  }),
                ),
              ),
            PopupMenuButton<BodyKind>(
              tooltip: 'Add body',
              color: const Color(0xF20B1020),
              onSelected: _add,
              itemBuilder: (_) => const [
                PopupMenuItem(value: BodyKind.planet, child: Text('Planet')),
                PopupMenuItem(value: BodyKind.moon, child: Text('Moon')),
                PopupMenuItem(value: BodyKind.star, child: Text('Star')),
                PopupMenuItem(value: BodyKind.blackhole, child: Text('Black hole')),
              ],
              child: const IgnorePointer(child: GlowButton(label: 'Add', icon: Icons.add_rounded, compact: true, onTap: _noop)),
            ),
            const SizedBox(width: 8),
            Chip2(label: 'Reset', icon: Icons.restart_alt_rounded, selected: false, onTap: _reset),
          ]),
        ),
        const SizedBox(height: 10),
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: easeOutStrong,
          alignment: Alignment.bottomCenter,
          child: sel == null || !_panelOpen
              ? const SizedBox(width: double.infinity, height: 0)
              : Capped(
                  max: 680,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: h * 0.44),
                      child: Glass(padding: EdgeInsets.zero, child: _editor(sel)),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }

  static void _noop() {}

  Widget _editor(SpaceBody b) {
    final t = Theme.of(context).textTheme;
    final isPrimary = _sys.primary?.id == b.id;
    final parents = _sys.parentsFor(b).where((p) => p.kind != BodyKind.moon).toList();
    final circular = _sys.circularSpeedFor(b);
    return ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 18), shrinkWrap: true, children: [
      Row(children: [
        Expanded(
          child: TextFormField(
            key: ValueKey('name-${b.id}'),
            initialValue: b.name,
            maxLength: 24,
            style: t.titleMedium,
            decoration: const InputDecoration(counterText: '', hintText: 'Name'),
            onChanged: (v) => _edit(() => b.name = v.trim().isEmpty ? 'Body' : v.trim(), snapshot: false),
          ),
        ),
        const SizedBox(width: 10),
        GlassIconButton(icon: Icons.delete_outline_rounded, label: 'Delete ${b.name}', size: 40, onTap: () => _edit(() {
          _sys.remove(b.id);
          _sel = _sys.bodies.isEmpty ? null : _sys.bodies.first.id;
        }, now: true)),
      ]),
      const SizedBox(height: 6),
      Text(isPrimary ? 'Primary — everything without a parent orbits this body.' : 'Orbits ${_sys.byId(b.parentId)?.name ?? _sys.primary?.name ?? 'nothing (add a star)'}', style: t.bodySmall),
      if (!isPrimary && parents.isNotEmpty) ...[
        const SizedBox(height: 10),
        const Eyebrow('Orbits around'),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Chip2(label: 'System centre', selected: b.parentId == null, onTap: () => _edit(() {
            b.parentId = null;
            if (b.kind == BodyKind.moon) b.kind = BodyKind.planet;
          }, now: true)),
          for (final p in parents.where((p) => p.id != _sys.primary?.id))
            Chip2(label: p.name, selected: b.parentId == p.id, onTap: () => _edit(() => b.parentId = p.id, now: true)),
        ]),
      ],
      const SizedBox(height: 8),
      _logSlider('Mass', b.mass, SpaceBody.minMass, SpaceBody.maxMass, (v) => b.setMass(v)),
      _slider('Radius', b.radius, SpaceBody.minRadius, SpaceBody.maxRadius, (v) => b.setRadius(v)),
      _logSlider('Density', b.density, 1e-4, 50, (v) => b.setDensity(v), hint: 'resizes the body, keeps mass'),
      _logSlider('Surface gravity', b.surfaceGravity, 1e-3, 5000, (v) => b.setSurfaceGravity(v), hint: 'changes mass, keeps size'),
      if (!isPrimary) ...[
        _slider('Orbital distance', b.distance, SpaceBody.minDistance, SpaceBody.maxDistance, (v) => b.setDistance(v)),
        _slider('Orbital speed', b.speed ?? circular, 0, math.max(SpaceBody.maxSpeed, circular), (v) => b.setSpeed(v),
            trailing: Chip2(label: 'Circular', selected: b.speed == null, onTap: () => _edit(() => b.setSpeed(null), now: true))),
        _slider('Start angle', b.phase, 0, 360, (v) => b.phase = v, unit: '°'),
      ],
      if (b.kind == BodyKind.star) _slider('Temperature', b.temperature, 2500, 30000, (v) => b.temperature = v, unit: ' K'),
      if (b.kind == BodyKind.planet || b.kind == BodyKind.moon) ...[
        _logSlider('Day length', b.dayHours.abs(), 1, 500, (v) => b.dayHours = v * (b.dayHours.isNegative ? -1 : 1), unit: ' h',
            trailing: Chip2(label: 'Retrograde', selected: b.dayHours < 0, onTap: () => _edit(() => b.dayHours = -b.dayHours, now: true))),
        const SizedBox(height: 10),
        const Eyebrow('Surface'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in surfaceStyles) Chip2(label: _styleNames[s]!, selected: b.style == s, onTap: () => _edit(() => b.style = s, now: true)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final c in _palette)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Pressable(
                semanticLabel: 'Colour',
                onTap: () => _edit(() => b.color = c, now: true),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(c),
                    border: Border.all(color: b.color == c ? Colors.white : Colors.transparent, width: 2),
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Chip2(label: 'New surface', icon: Icons.shuffle_rounded, selected: false, onTap: () => _edit(() => b.seed = math.Random().nextDouble() * 20, now: true)),
          Chip2(label: 'Rings', icon: Icons.blur_circular_rounded, selected: b.ring, onTap: () => _edit(() => b.ring = !b.ring, now: true)),
        ]),
      ],
    ]);
  }

  Widget _row(String label, String value, Widget slider, {String? hint, Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Eyebrow(label),
            if (hint != null) ...[const SizedBox(width: 6), Flexible(child: Text(hint, style: const TextStyle(color: OC.inkFaint, fontSize: 10.5), overflow: TextOverflow.ellipsis))],
            const Spacer(),
            Text(value, style: const TextStyle(color: OC.ink, fontSize: 12.5, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
          Row(children: [Expanded(child: slider), ?trailing]),
        ]),
      );

  String _fmt(double v) => v >= 1000 ? v.toStringAsFixed(0) : v >= 10 ? v.toStringAsFixed(1) : v >= 0.1 ? v.toStringAsFixed(2) : v.toStringAsPrecision(2);

  Widget _slider(String label, double v, double lo, double hi, void Function(double) set, {String unit = '', String? hint, Widget? trailing}) => _row(
        label,
        '${_fmt(v)}$unit',
        Semantics(
          label: label,
          child: Slider(
            value: v.clamp(lo, hi),
            min: lo,
            max: hi,
            onChangeStart: (_) => _snapshot(),
            onChanged: (x) => _edit(() => set(x), snapshot: false),
            onChangeEnd: (_) => _push(now: true),
          ),
        ),
        hint: hint,
        trailing: trailing,
      );

  Widget _logSlider(String label, double v, double lo, double hi, void Function(double) set, {String unit = '', String? hint, Widget? trailing}) {
    double l(double x) => math.log(x) / math.ln10;
    return _row(
      label,
      '${_fmt(v)}$unit',
      Semantics(
        label: label,
        child: Slider(
          value: l(v.clamp(lo, hi)),
          min: l(lo),
          max: l(hi),
          onChangeStart: (_) => _snapshot(),
          onChanged: (x) => _edit(() => set(math.pow(10, x).toDouble()), snapshot: false),
          onChangeEnd: (_) => _push(now: true),
        ),
      ),
      hint: hint,
      trailing: trailing,
    );
  }
}

/// Owns its controller so it outlives the dialog's closing animation.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});
  final String initial;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Save system'),
        content: TextField(controller: _ctl, autofocus: true, maxLength: 32, decoration: const InputDecoration(hintText: 'System name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, _ctl.text.trim()), child: const Text('Save')),
        ],
      );
}
