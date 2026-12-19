import 'dart:async';

import 'package:flutter/material.dart';

import 'data/catalog.dart';
import 'scene/scene_controller.dart';
import 'scene/scene_view.dart';
import 'screens/creator_screen.dart';
import 'screens/explore_screen.dart';
import 'screens/home_screen.dart';
import 'screens/journeys_screen.dart';
import 'screens/learn_screen.dart';
import 'screens/planet_explorer_screen.dart';
import 'screens/sandbox_screen.dart';
import 'screens/settings_screen.dart';
import 'storage/stores.dart';
import 'ui/theme.dart';

enum Dest { home, explore, planets, sandbox, creator, learn, lesson, journeys, settings }

class Loc {
  const Loc(this.page, [this.arg]);
  final Dest page;
  final String? arg;
}

/// App-wide state: data, settings, the shared 3D scene and a small page stack.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState(this.catalog, this.stores) : settings = stores.loadSettings() {
    scene = SceneController(initPayload: () => {'bodies': catalog.rawJson, 'quality': settings.quality, 'settings': settings.engine});
  }

  final Catalog catalog;
  final Stores stores;
  final Settings settings;
  late final SceneController scene;
  final List<Loc> stack = [const Loc(Dest.home)];
  Loc get route => stack.last;

  void push(Dest p, [String? arg]) {
    stack.add(Loc(p, arg));
    notifyListeners();
  }

  /// Replaces the top page (used to jump from Explore to Planet Explorer without stacking).
  void replace(Dest p, [String? arg]) {
    stack[stack.length - 1] = Loc(p, arg);
    notifyListeners();
  }

  bool pop() {
    if (stack.length <= 1) return false;
    stack.removeLast();
    notifyListeners();
    return true;
  }

  Future<void> updateSettings(void Function(Settings s) change) async {
    final oldQuality = settings.quality;
    change(settings);
    await stores.saveSettings(settings);
    if (settings.quality != oldQuality) {
      scene.reload();
    } else {
      scene.send({'type': 'settings', ...settings.engine});
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Stop rendering in the background to save battery.
    scene.send({'type': 'sleep', 'value': state != AppLifecycleState.resumed});
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState app, required super.child}) : super(notifier: app);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class OrbitalApp extends StatefulWidget {
  const OrbitalApp({super.key, required this.app});
  final AppState app;
  @override
  State<OrbitalApp> createState() => _OrbitalAppState();
}

class _OrbitalAppState extends State<OrbitalApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(widget.app);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(widget.app);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      app: widget.app,
      child: MaterialApp(
        title: 'Orbital',
        debugShowCheckedModeBanner: false,
        theme: orbitalTheme(),
        home: const Shell(),
      ),
    );
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key});

  Widget _page(Loc r) => switch (r.page) {
        Dest.home => const HomeScreen(),
        Dest.explore => const ExploreScreen(),
        Dest.planets => PlanetExplorerScreen(initialId: r.arg),
        Dest.sandbox => const SandboxScreen(),
        Dest.creator => const CreatorScreen(),
        Dest.learn => const LearnScreen(),
        Dest.lesson => LessonScreen(lessonId: r.arg ?? 'formation'),
        Dest.journeys => const JourneysScreen(),
        Dest.settings => const SettingsScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return PopScope(
      canPop: app.stack.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) app.pop();
      },
      child: Material(
        color: OC.bg,
        type: MaterialType.canvas,
        child: Stack(fit: StackFit.expand, children: [
          SceneView(scene: app.scene),
          // Pages float over the 3D scene; each keyed by its position in the stack so
          // returning to a page rebuilds it and re-sends its scene setup.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            reverseDuration: const Duration(milliseconds: 200),
            switchInCurve: easeOutStrong,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(a), child: child),
            ),
            layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev.map((p) => IgnorePointer(child: p)), ?cur]),
            child: KeyedSubtree(key: ValueKey('${app.stack.length}-${app.route.page}-${app.route.arg}'), child: _page(app.route)),
          ),
          if (app.settings.showFps)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 4,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ListenableBuilder(
                  listenable: app.scene,
                  builder: (_, _) => Text('${app.scene.fps} FPS · ${app.scene.quality}',
                      textAlign: TextAlign.center, style: const TextStyle(color: OC.ion, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1)),
                ),
              ),
            ),
          const _Splash(),
        ]),
      ),
    );
  }
}

/// Covers the screen until the engine has baked its textures and drawn a frame.
class _Splash extends StatefulWidget {
  const _Splash();
  @override
  State<_Splash> createState() => _SplashState();
}

class _SplashState extends State<_Splash> {
  bool _minTimePassed = false, _timedOut = false, _gone = false;
  late final Timer _min, _timeout;

  @override
  void initState() {
    super.initState();
    _min = Timer(const Duration(milliseconds: 1100), () => setState(() => _minTimePassed = true));
    // Never trap the user on the splash if the engine fails to start.
    _timeout = Timer(const Duration(seconds: 15), () => setState(() => _timedOut = true));
  }

  @override
  void dispose() {
    _min.cancel();
    _timeout.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    final scene = AppScope.of(context).scene;
    return ListenableBuilder(
      listenable: scene,
      builder: (context, _) {
        final done = _minTimePassed && scene.ready || _timedOut;
        return IgnorePointer(
          ignoring: done,
          child: AnimatedOpacity(
            opacity: done ? 0 : 1,
            duration: const Duration(milliseconds: 700),
            curve: easeOutStrong,
            onEnd: () {
              if (done) setState(() => _gone = true);
            },
            child: const ColoredBox(color: OC.bg, child: SplashMark()),
          ),
        );
      },
    );
  }
}

class SplashMark extends StatelessWidget {
  const SplashMark({super.key});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 74,
          height: 74,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: OC.ion.withValues(alpha: 0.5), width: 1),
            gradient: const RadialGradient(colors: [Color(0xFFFFF1C9), OC.solar, Color(0x00FF8A3D)], stops: [0, 0.18, 0.45]),
          ),
        ),
        const SizedBox(height: 28),
        Text('ORBITAL', style: t.displaySmall!.copyWith(letterSpacing: 14, fontSize: 30)),
        const SizedBox(height: 10),
        Text('EXPLORE · LEARN · CREATE', style: t.labelSmall!.copyWith(letterSpacing: 4, color: OC.inkDim)),
        const SizedBox(height: 36),
        const SizedBox(width: 120, child: LinearProgressIndicator(minHeight: 1.5, color: OC.ion, backgroundColor: Color(0x22FFFFFF))),
      ]),
    );
  }
}
