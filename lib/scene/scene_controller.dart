import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Talks to the WebGL engine in the web view. Commands sent before the engine
/// is ready are queued; the current screen's base scene is replayed after a
/// reload (quality change).
class SceneController extends ChangeNotifier {
  SceneController({required this.initPayload});

  /// Builds the `init` message (bodies, quality, settings) on demand.
  final Map<String, dynamic> Function() initPayload;

  Future<void> Function(String js)? _run;
  bool ready = false;
  int fps = 0;
  String quality = '';
  DateTime? simDate;
  String? lastError;
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _events.stream;
  final List<Map<String, dynamic>> _queue = [];
  List<Map<String, dynamic>> _base = const [];

  /// Every command, for tests and debugging.
  final List<Map<String, dynamic>> sent = [];

  void attach(Future<void> Function(String js) run) => _run = run;

  /// Sets the commands that define the current screen; re-sent after reloads.
  void setScene(List<Map<String, dynamic>> cmds) {
    _base = cmds;
    cmds.forEach(send);
  }

  void send(Map<String, dynamic> cmd) {
    sent.add(cmd);
    if (sent.length > 200) sent.removeRange(0, 100);
    if (!ready) {
      _queue.add(cmd);
      return;
    }
    _post(cmd);
  }

  void _post(Map<String, dynamic> cmd) {
    // Double-encode: the JS receives a string literal, so no command text is ever evaluated as code.
    _run?.call('window.Orbital && Orbital.cmd(${jsonEncode(jsonEncode(cmd))})').catchError((Object e) {
      lastError = '$e';
    });
  }

  void onMessage(String raw) {
    Map<String, dynamic> m;
    try {
      final d = jsonDecode(raw);
      if (d is! Map<String, dynamic> || d['type'] is! String) return;
      m = d;
    } catch (_) {
      return; // ignore malformed messages from the page
    }
    switch (m['type']) {
      case 'loaded':
        ready = false;
        _post({'type': 'init', ...initPayload()});
      case 'ready':
        ready = true;
        quality = '${m['quality']}';
        final pending = [..._base, ..._queue.where((c) => !_base.contains(c))];
        _queue.clear();
        pending.forEach(_post);
        notifyListeners();
      case 'fps':
        final v = m['value'];
        if (v is num && v.round() != fps) {
          fps = v.round();
          notifyListeners();
        }
      case 'date':
        final ms = m['ms'];
        if (ms is num && ms.abs() < 8.64e15) {
          simDate = DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true);
          notifyListeners();
        }
      case 'error':
        lastError = '${m['message']}';
        debugPrint('Orbital engine: $lastError');
    }
    _events.add(m);
  }

  /// Rebuilds the engine at a new quality level (it reloads and asks for init again).
  /// A user's explicit choice clears any GPU ceiling the engine set after a lost context.
  void reload() {
    ready = false;
    _run?.call("try{localStorage.removeItem('orbital.gpuCap')}catch(e){}location.reload()");
  }

  @override
  void dispose() {
    _events.close();
    super.dispose();
  }
}
