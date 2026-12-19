import 'package:flutter/material.dart';

import '../app.dart';
import '../ui/common.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';

/// Close-up view of one body at a time with a carousel to hop between worlds.
class PlanetExplorerScreen extends StatefulWidget {
  const PlanetExplorerScreen({super.key, this.initialId});
  final String? initialId;
  @override
  State<PlanetExplorerScreen> createState() => _PlanetExplorerScreenState();
}

class _PlanetExplorerScreenState extends State<PlanetExplorerScreen> {
  late String _id;
  bool _orbit = true;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final app = AppScope.read(context);
    _id = app.catalog.byId(widget.initialId) != null ? widget.initialId! : 'earth';
    app.scene.setScene([
      {'type': 'mode', 'mode': 'solar'},
      {'type': 'time', 'speed': 0.04, 'paused': false},
      {'type': 'focus', 'id': _id, 'close': true, 'orbit': true},
    ]);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected(animate: false));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(String id) {
    if (id == _id) return;
    setState(() => _id = id);
    AppScope.read(context).scene.setScene([
      {'type': 'mode', 'mode': 'solar'},
      {'type': 'time', 'speed': 0.04, 'paused': false},
      {'type': 'focus', 'id': id, 'close': true, 'orbit': _orbit},
    ]);
    _scrollToSelected();
  }

  void _scrollToSelected({bool animate = true}) {
    if (!_scroll.hasClients) return;
    final i = AppScope.read(context).catalog.explorable.indexWhere((b) => b.id == _id);
    final target = (i * 116.0 - MediaQuery.sizeOf(context).width / 2 + 58).clamp(0.0, _scroll.position.maxScrollExtent);
    animate ? _scroll.animateTo(target, duration: const Duration(milliseconds: 420), curve: easeInOutStrong) : _scroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final b = app.catalog.byId(_id)!;
    final list = app.catalog.explorable;
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Column(children: [
        TopBar(title: 'Planet Explorer', subtitle: 'Drag to rotate · pinch to zoom', trailing: [
          GlassIconButton(icon: Icons.threesixty_rounded, label: 'Orbit view', active: _orbit, onTap: () {
            setState(() => _orbit = !_orbit);
            app.scene.send({'type': 'orbitView', 'on': _orbit});
          }),
          GlassIconButton(icon: Icons.center_focus_strong_rounded, label: 'Recenter', onTap: () => app.scene.send({'type': 'focus', 'id': _id, 'close': true, 'orbit': _orbit})),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: easeOutStrong,
            layoutBuilder: (c, p) => Stack(alignment: Alignment.topLeft, children: [...p, ?c]),
            child: Align(
              key: ValueKey(_id),
              alignment: Alignment.topLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Eyebrow(b.kindLabel, color: OC.ion),
                const SizedBox(height: 4),
                Text(b.name.toUpperCase(), style: t.displaySmall!.copyWith(fontSize: 34, letterSpacing: 8)),
              ]),
            ),
          ),
        ),
        const Spacer(),
        Capped(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Glass(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.summary, style: t.bodyMedium!.copyWith(color: OC.ink), maxLines: 3, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 12),
                Row(children: [
                  _mini('Diameter', statOf(b, app.catalog, 'Diameter')),
                  _mini('Gravity', statOf(b, app.catalog, 'Surface')),
                  _mini('Day', statOf(b, app.catalog, 'Rotation')),
                ]),
                const SizedBox(height: 12),
                Chip2(label: 'Full details', icon: Icons.info_outline_rounded, selected: false, onTap: () => showBodyDetails(context, _id, onMoon: _go)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 92,
          child: ListView.separated(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _thumb(list[i].id, list[i].name, list[i].type),
          ),
        ),
        const SizedBox(height: 8),
      ]),
    );
  }

  Widget _mini(String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Eyebrow(label),
          const SizedBox(height: 3),
          Text(value, style: Theme.of(context).textTheme.titleSmall!.copyWith(fontSize: 13), maxLines: 2),
        ]),
      );

  static const _swatch = {
    'sun': [Color(0xFFFFE08A), Color(0xFFFF7A1A)], 'mercury': [Color(0xFFB9B2AA), Color(0xFF5E5853)],
    'venus': [Color(0xFFF7E2B0), Color(0xFFC79A55)], 'earth': [Color(0xFF7FC1FF), Color(0xFF1F5A9E)],
    'mars': [Color(0xFFE0814F), Color(0xFF7A3417)], 'jupiter': [Color(0xFFF1DCC0), Color(0xFFB07A55)],
    'saturn': [Color(0xFFF4E3BE), Color(0xFFB79A6A)], 'uranus': [Color(0xFFC3F2F6), Color(0xFF5DB3C2)],
    'neptune': [Color(0xFF6E92FF), Color(0xFF213E9E)], 'pluto': [Color(0xFFEAD7BE), Color(0xFF7A5A44)],
    'halley': [Color(0xFFBFE6FF), Color(0xFF3D6A8A)],
  };

  Widget _thumb(String id, String name, String type) {
    final sel = id == _id;
    final c = _swatch[id] ?? const [Color(0xFFD8D8DC), Color(0xFF5A5A62)];
    return Pressable(
      semanticLabel: name,
      onTap: () => _go(id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: easeOutStrong,
        width: 106,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: sel ? OC.ion.withValues(alpha: 0.14) : const Color(0x66080C18),
          border: Border.all(color: sel ? OC.ion.withValues(alpha: 0.75) : OC.hairline, width: 0.8),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: c, center: const Alignment(-0.35, -0.35)),
              boxShadow: [BoxShadow(color: c.first.withValues(alpha: sel ? 0.5 : 0.15), blurRadius: 14)],
            ),
          ),
          const SizedBox(height: 8),
          Text(name, style: TextStyle(color: sel ? OC.ink : OC.inkDim, fontSize: 12, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }
}
