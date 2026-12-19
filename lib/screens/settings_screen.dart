import 'package:flutter/material.dart';

import '../app.dart';
import '../storage/stores.dart';
import '../ui/common.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';

const _qualityInfo = {
  'auto': 'Picks a profile for this device and lowers resolution if frame rate drops.',
  'low': 'Lightest rendering for older devices: smaller textures, no bloom.',
  'medium': 'Balanced detail and battery life.',
  'high': 'Detailed textures, bloom, ring particles and anti-aliasing.',
  'ultra': 'Maximum detail: 4K Earth, more stars, asteroids and particles.',
};

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    final t = Theme.of(context).textTheme;
    Widget toggle(String title, String sub, bool v, void Function(Settings, bool) set) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title, style: t.titleSmall),
          subtitle: Text(sub, style: t.bodySmall),
          value: v,
          onChanged: (x) => app.updateSettings((st) => set(st, x)),
        );
    return SafeArea(
      child: Column(children: [
        const TopBar(title: 'Settings'),
        Expanded(
          child: Capped(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
              Glass(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Eyebrow('Graphics quality'),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final q in qualityLevels)
                      Chip2(label: q[0].toUpperCase() + q.substring(1), selected: s.quality == q, onTap: () => app.updateSettings((st) => st.quality = q)),
                  ]),
                  const SizedBox(height: 10),
                  Text(_qualityInfo[s.quality]!, style: t.bodySmall),
                  const SizedBox(height: 6),
                  ListenableBuilder(
                    listenable: app.scene,
                    builder: (_, _) => Text(
                      app.scene.ready ? 'Running: ${app.scene.quality} · ${app.scene.fps} FPS' : 'Rebuilding scene…',
                      style: t.bodySmall!.copyWith(color: OC.ion),
                    ),
                  ),
                  const SizedBox(height: 6),
                  toggle('Show frame rate', 'Small FPS counter in the corner', s.showFps, (st, v) => st.showFps = v),
                ]),
              ),
              const SizedBox(height: 12),
              Glass(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Eyebrow('Scene'),
                  toggle('Labels', 'Names next to planets and moons', s.labels, (st, v) => st.labels = v),
                  toggle('Orbit lines', 'Draw each orbit path', s.orbits, (st, v) => st.orbits = v),
                  toggle('Ambient space audio', 'A soft generated drone; starts on your next touch', s.audio, (st, v) => st.audio = v),
                ]),
              ),
              const SizedBox(height: 12),
              Glass(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Eyebrow('Your data'),
                  const SizedBox(height: 8),
                  Text('Settings and saved systems stay on this device. Orbital has no accounts.', style: t.bodySmall),
                  const SizedBox(height: 10),
                  Chip2(label: 'Delete saved systems', icon: Icons.delete_outline_rounded, selected: false, onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Delete all saved systems?'),
                        content: const Text('This cannot be undone.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete', style: TextStyle(color: OC.danger))),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await app.stores.clearSystems();
                      if (context.mounted) showToast(context, 'Saved systems deleted', icon: Icons.check_rounded);
                    }
                  }),
                ]),
              ),
              const SizedBox(height: 12),
              Glass(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Eyebrow('About'),
                  const SizedBox(height: 8),
                  Text('ORBITAL', style: t.titleMedium!.copyWith(letterSpacing: 6)),
                  const SizedBox(height: 4),
                  Text('Explore. Learn. Create.', style: t.bodySmall),
                  const SizedBox(height: 10),
                  Text('No ads. No tracking. No sign-in. Everything works offline.', style: t.bodyMedium!.copyWith(color: OC.ink)),
                  const SizedBox(height: 10),
                  Text('Planet data: NASA planetary fact sheets and JPL orbital elements. Sizes and distances are compressed so everything fits on screen; orbits, periods, tilts and rotation follow real values. Surfaces are procedurally generated.', style: t.bodySmall),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
