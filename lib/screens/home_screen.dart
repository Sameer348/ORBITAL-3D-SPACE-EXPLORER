import 'package:flutter/material.dart';

import '../app.dart';
import '../ui/glass.dart';
import '../ui/orbit_icons.dart';
import '../ui/theme.dart';

class _Entry {
  const _Entry(this.glyph, this.title, this.subtitle, this.page);
  final OrbitGlyph glyph;
  final String title, subtitle;
  final Dest page;
}

const _entries = [
  _Entry(OrbitGlyph.explore, 'Explore Solar System', 'Fly through the real orbits, live', Dest.explore),
  _Entry(OrbitGlyph.planet, 'Planet Explorer', 'Up close with every world', Dest.planets),
  _Entry(OrbitGlyph.gravity, 'Gravity Sandbox', 'N-body physics experiments', Dest.sandbox),
  _Entry(OrbitGlyph.create, 'Create Your System', 'Design stars, planets, moons', Dest.creator),
  _Entry(OrbitGlyph.learn, 'Astronomy Learning', 'Interactive 3D lessons', Dest.learn),
  _Entry(OrbitGlyph.journey, 'Cinematic Journeys', 'Flybys, rings and deep space', Dest.journeys),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 14));
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void initState() {
    super.initState();
    final scene = AppScope.read(context).scene;
    scene.setScene([
      {'type': 'mode', 'mode': 'solar'},
      {'type': 'time', 'speed': 2, 'paused': false},
      {'type': 'view', 'preset': 'home'},
    ]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Decorative icon motion stops when the user prefers reduced motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 700;
    final cols = wide ? 3 : 2;
    return SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 16, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: FadeTransition(
                opacity: CurvedAnimation(parent: _intro, curve: const Interval(0, 0.6, curve: easeOutStrong)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ShaderMask(
                    shaderCallback: (r) => const LinearGradient(colors: [Colors.white, Color(0xFFBFD8FF)]).createShader(r),
                    child: Text('ORBITAL', style: t.displaySmall!.copyWith(fontSize: wide ? 40 : 32, letterSpacing: wide ? 16 : 11)),
                  ),
                  const SizedBox(height: 6),
                  Text('EXPLORE · LEARN · CREATE', style: t.labelSmall!.copyWith(color: OC.inkDim, letterSpacing: 3.5)),
                ]),
              ),
            ),
            GlassIconButton(icon: Icons.tune_rounded, label: 'Settings', onTap: () => app.push(Dest.settings)),
          ]),
        ),
        const Spacer(),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, wide ? 28 : 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: LayoutBuilder(builder: (context, c) {
              const gap = 12.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(spacing: gap, runSpacing: gap, children: [
                for (var i = 0; i < _entries.length; i++)
                  SizedBox(width: w, child: _staggered(i, _card(_entries[i], app, wide))),
              ]);
            }),
          ),
        ),
      ]),
    );
  }

  Widget _staggered(int i, Widget child) {
    final start = 0.15 + i * 0.07;
    final a = CurvedAnimation(parent: _intro, curve: Interval(start, (start + 0.45).clamp(0, 1), curve: easeOutStrong));
    return FadeTransition(
      opacity: a,
      child: SlideTransition(position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(a), child: child),
    );
  }

  Widget _card(_Entry e, AppState app, bool wide) {
    final t = Theme.of(context).textTheme;
    return Pressable(
      semanticLabel: e.title,
      onTap: () => app.push(e.page),
      child: Glass(
        radius: 22,
        padding: EdgeInsets.all(wide ? 18 : 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedBuilder(animation: _loop, builder: (_, _) => OrbitIcon(e.glyph, size: wide ? 42 : 34, t: _loop.value)),
          SizedBox(height: wide ? 18 : 12),
          Text(e.title, style: t.titleSmall!.copyWith(fontSize: wide ? 15 : 13.5), maxLines: 2),
          const SizedBox(height: 3),
          Text(e.subtitle, style: t.bodySmall!.copyWith(fontSize: 11.5), maxLines: 2, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }
}
