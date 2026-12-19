import 'package:flutter/material.dart';

import '../app.dart';
import '../data/lessons.dart';
import '../ui/common.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});
  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  @override
  void initState() {
    super.initState();
    AppScope.read(context).scene.setScene([
      {'type': 'mode', 'mode': 'solar'},
      {'type': 'time', 'speed': 3, 'paused': false},
      {'type': 'view', 'preset': 'home'},
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Column(children: [
        const TopBar(title: 'Astronomy Learning', subtitle: '9 interactive lessons'),
        Expanded(
          child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.white], stops: [0, 0.06]).createShader(r),
            blendMode: BlendMode.dstIn,
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: wide ? 3 : 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 188),
              itemCount: lessons.length,
              itemBuilder: (_, i) {
                final l = lessons[i];
                return Pressable(
                  semanticLabel: l.title,
                  onTap: () => app.push(Dest.lesson, l.id),
                  child: Glass(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${i + 1}'.padLeft(2, '0'), style: t.displaySmall!.copyWith(fontSize: 26, letterSpacing: 2, color: OC.ion.withValues(alpha: 0.8))),
                      const Spacer(),
                      Text(l.title, style: t.titleSmall, maxLines: 2),
                      const SizedBox(height: 3),
                      Text(l.subtitle, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Eyebrow('${l.steps.length} steps'),
                    ]),
                  ),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, required this.lessonId});
  final String lessonId;
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late final Lesson _lesson = lessonById(widget.lessonId);
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _apply(0);
  }

  /// Applies the latest scene set-up at or before step [i], so jumping backwards restores the right demo.
  void _apply(int i) {
    var k = i;
    while (k > 0 && _lesson.steps[k].scene.isEmpty) {
      k--;
    }
    final cmds = <Map<String, dynamic>>[];
    // Rebuild from the step that last defined a full scene, then layer later tweaks.
    var start = k;
    while (start > 0 && !_lesson.steps[start].scene.any((c) => c['type'] == 'sandbox' || c['type'] == 'mode')) {
      start--;
    }
    for (var s = start; s <= i; s++) {
      cmds.addAll(_lesson.steps[s].scene);
    }
    AppScope.read(context).scene.setScene(cmds);
  }

  void _go(int i) {
    if (i < 0) return;
    if (i >= _lesson.steps.length) {
      AppScope.read(context).pop();
      return;
    }
    setState(() => _i = i);
    // Moving forward only needs this step's commands; backwards needs a rebuild.
    if (i > 0 && _lesson.steps[i].scene.isEmpty) return;
    _apply(i);
  }

  @override
  Widget build(BuildContext context) {
    final s = _lesson.steps[_i];
    final t = Theme.of(context).textTheme;
    final last = _i == _lesson.steps.length - 1;
    return SafeArea(
      child: Column(children: [
        TopBar(title: _lesson.title, subtitle: 'Step ${_i + 1} of ${_lesson.steps.length} · touch the scene to explore'),
        const Spacer(),
        Capped(
          max: 620,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Glass(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  for (var k = 0; k < _lesson.steps.length; k++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: easeOutStrong,
                      margin: const EdgeInsets.only(right: 5),
                      width: k == _i ? 22 : 6,
                      height: 6,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: k <= _i ? OC.ion : const Color(0x33FFFFFF)),
                    ),
                ]),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: easeOutStrong,
                  layoutBuilder: (c, p) => Stack(alignment: Alignment.topLeft, children: [...p, ?c]),
                  child: Column(
                    key: ValueKey(_i),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.title, style: t.headlineSmall!.copyWith(fontSize: 21)),
                      const SizedBox(height: 8),
                      Text(s.body, style: t.bodyMedium!.copyWith(color: OC.ink.withValues(alpha: 0.86))),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  if (_i > 0) Chip2(label: 'Back', icon: Icons.chevron_left_rounded, selected: false, onTap: () => _go(_i - 1)),
                  const Spacer(),
                  GlowButton(label: last ? 'Finish' : 'Next', compact: true, icon: last ? Icons.check_rounded : Icons.chevron_right_rounded, onTap: () => _go(_i + 1)),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
