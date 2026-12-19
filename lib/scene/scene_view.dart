import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'scene_controller.dart';

/// Full-screen 3D engine. Bundled locally and loaded from app assets, so it works offline.
class SceneView extends StatefulWidget {
  const SceneView({super.key, required this.scene});
  final SceneController scene;

  @override
  State<SceneView> createState() => _SceneViewState();
}

class _SceneViewState extends State<SceneView> {
  WebViewController? _web;

  @override
  void initState() {
    super.initState();
    if (WebViewPlatform.instance == null) return; // widget tests have no platform view
    final params = WebViewPlatform.instance is WebKitWebViewPlatform
        ? WebKitWebViewControllerCreationParams(allowsInlineMediaPlayback: true, mediaTypesRequiringUserAction: const {})
        : const PlatformWebViewControllerCreationParams();
    final web = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF020308))
      ..addJavaScriptChannel('Bridge', onMessageReceived: (m) => widget.scene.onMessage(m.message))
      // The engine never navigates; block anything that tries to leave the bundled page.
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) => r.url.startsWith('file://') || r.url.startsWith('about:')
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ));
    final p = web.platform;
    if (p is AndroidWebViewController) p.setMediaPlaybackRequiresUserGesture(false);
    if (p is WebKitWebViewController && kDebugMode) p.setInspectable(true);
    widget.scene.attach(web.runJavaScript);
    web.loadFlutterAsset('assets/web/index.html');
    _web = web;
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    if (web == null) return const ColoredBox(color: Color(0xFF020308));
    return WebViewWidget(
      controller: web,
      gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
    );
  }
}
