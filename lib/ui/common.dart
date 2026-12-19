import 'package:flutter/material.dart';

import '../app.dart';
import '../data/catalog.dart';
import 'glass.dart';
import 'theme.dart';

/// Back button, title block and optional trailing actions, inside the safe area.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.subtitle, this.trailing = const [], this.onBack});
  final String title;
  final String? subtitle;
  final List<Widget> trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(children: [
        GlassIconButton(icon: Icons.arrow_back_ios_new_rounded, label: 'Back', onTap: onBack ?? app.pop),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: t.titleMedium!.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
            if (subtitle != null) Text(subtitle!, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        for (final w in trailing) Padding(padding: const EdgeInsets.only(left: 8), child: w),
      ]),
    );
  }
}

/// Content width cap so tablet layouts don't stretch panels edge to edge.
class Capped extends StatelessWidget {
  const Capped({super.key, required this.child, this.max = 640});
  final Widget child;
  final double max;
  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child));
}

class StatRow extends StatelessWidget {
  const StatRow(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 132, child: Text(label, style: t.bodySmall)),
        Expanded(child: Text(value, style: t.titleSmall!.copyWith(fontWeight: FontWeight.w500, height: 1.35))),
      ]),
    );
  }
}

/// Full information panel for a celestial body, in a draggable glass sheet.
Future<void> showBodyDetails(BuildContext context, String id, {VoidCallback? onExplore, void Function(String moonId)? onMoon}) {
  final app = AppScope.read(context);
  final b = app.catalog.byId(id);
  if (b == null) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: Colors.black26,
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scroll) => Capped(
        max: 720,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Glass(
            strong: true,
            radius: 28,
            padding: EdgeInsets.zero,
            child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(22, 12, 22, 28), children: [
              Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: OC.hairline, borderRadius: BorderRadius.circular(4)))),
              const SizedBox(height: 18),
              Eyebrow(b.kindLabel, color: OC.ion),
              const SizedBox(height: 6),
              Text(b.name, style: Theme.of(ctx).textTheme.headlineSmall!.copyWith(fontSize: 30, fontWeight: FontWeight.w300, letterSpacing: 1)),
              const SizedBox(height: 12),
              Text(b.summary, style: Theme.of(ctx).textTheme.bodyMedium),
              if (onExplore != null) ...[
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerLeft,
                  child: GlowButton(label: 'Explore ${b.name}', icon: Icons.travel_explore_rounded, onTap: () {
                    Navigator.pop(ctx);
                    onExplore();
                  }),
                ),
              ],
              const SizedBox(height: 22),
              const Eyebrow('Key data'),
              const SizedBox(height: 4),
              for (final (l, v) in b.stats(app.catalog)) StatRow(l, v),
              const SizedBox(height: 18),
              const Eyebrow('Did you know'),
              const SizedBox(height: 8),
              for (final f in b.facts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 6, color: OC.solar)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(f, style: Theme.of(ctx).textTheme.bodyMedium!.copyWith(color: OC.ink))),
                  ]),
                ),
              if (onMoon != null && app.catalog.moonsOf(id).isNotEmpty) ...[
                const SizedBox(height: 12),
                const Eyebrow('Major moons'),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in app.catalog.moonsOf(id))
                    Chip2(label: m.name, selected: false, icon: Icons.brightness_2_outlined, onTap: () {
                      Navigator.pop(ctx);
                      onMoon(m.id);
                    }),
                ]),
              ],
            ]),
          ),
        ),
      ),
    ),
  );
}

String shortDate(DateTime? d) {
  if (d == null) return '';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

/// Picks one of [CelestialBody.stats] rows by label prefix (for compact cards).
String statOf(CelestialBody b, Catalog c, String prefix) =>
    b.stats(c).firstWhere((r) => r.$1.startsWith(prefix), orElse: () => ('', '—')).$2;
