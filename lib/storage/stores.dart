import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../sim/space_system.dart';

const qualityLevels = ['auto', 'low', 'medium', 'high', 'ultra'];

class Settings {
  Settings({this.quality = 'auto', this.labels = true, this.orbits = true, this.audio = false, this.showFps = false});
  String quality;
  bool labels, orbits, audio, showFps;

  Map<String, dynamic> get engine => {'labels': labels, 'orbits': orbits, 'audio': audio};
}

/// Local-only persistence: settings and saved custom systems. Nothing leaves the device.
class Stores {
  Stores(this._p);
  final SharedPreferences _p;
  static const _kSettings = 'settings.v1', _kSystems = 'systems.v1';

  static Future<Stores> open() async => Stores(await SharedPreferences.getInstance());

  Settings loadSettings() {
    try {
      final j = jsonDecode(_p.getString(_kSettings) ?? '{}') as Map<String, dynamic>;
      return Settings(
        quality: qualityLevels.contains(j['quality']) ? j['quality'] as String : 'auto',
        labels: j['labels'] != false,
        orbits: j['orbits'] != false,
        audio: j['audio'] == true,
        showFps: j['showFps'] == true,
      );
    } catch (_) {
      return Settings(); // corrupt prefs: fall back to defaults rather than crash
    }
  }

  Future<void> saveSettings(Settings s) => _p.setString(_kSettings,
      jsonEncode({'quality': s.quality, 'labels': s.labels, 'orbits': s.orbits, 'audio': s.audio, 'showFps': s.showFps}));

  List<SpaceSystem> loadSystems() {
    try {
      final list = jsonDecode(_p.getString(_kSystems) ?? '[]') as List;
      return [for (final e in list) if (e is Map) SpaceSystem.fromJson(Map<String, dynamic>.from(e))];
    } catch (_) {
      return [];
    }
  }

  /// Saves (or replaces by name) a system. Returns the updated list.
  Future<List<SpaceSystem>> saveSystem(SpaceSystem s) async {
    final list = loadSystems()..removeWhere((e) => e.name == s.name);
    final copy = s.copy()..savedAt = DateTime.now();
    list.insert(0, copy);
    await _write(list.take(50).toList());
    return loadSystems();
  }

  Future<List<SpaceSystem>> deleteSystem(String name) async {
    await _write(loadSystems()..removeWhere((e) => e.name == name));
    return loadSystems();
  }

  Future<void> clearSystems() => _p.remove(_kSystems);

  Future<void> _write(List<SpaceSystem> list) => _p.setString(_kSystems, jsonEncode([for (final s in list) s.toJson()]));
}
