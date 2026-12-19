import 'package:flutter/material.dart';

/// ORBITAL visual language: near-black space, cool ion-blue accent, warm solar gold.
abstract final class OC {
  static const bg = Color(0xFF020308);
  static const ink = Color(0xFFEAF1FF);
  static const inkDim = Color(0xFF9DABC4);
  static const inkFaint = Color(0xFF5E6B84);
  static const ion = Color(0xFF7FE3FF);
  static const violet = Color(0xFFA391FF);
  static const solar = Color(0xFFFFC46B);
  static const danger = Color(0xFFFF7A7A);
  static const glassFill = Color(0x1AFFFFFF);
  static const glassDark = Color(0x8C070B16);
  static const hairline = Color(0x24FFFFFF);
  static const accent = LinearGradient(colors: [ion, violet]);
}

/// Strong ease-out for entering UI; ease-in-out for things moving on screen.
const easeOutStrong = Cubic(0.23, 1, 0.32, 1);
const easeInOutStrong = Cubic(0.77, 0, 0.175, 1);

ThemeData orbitalTheme() {
  const display = TextStyle(color: OC.ink, fontWeight: FontWeight.w300, letterSpacing: 6);
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: Colors.transparent,
    colorScheme: const ColorScheme.dark(primary: OC.ion, secondary: OC.violet, surface: Color(0xFF0B1020), onSurface: OC.ink),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      displaySmall: display.copyWith(fontSize: 34),
      headlineSmall: const TextStyle(color: OC.ink, fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: 0.2),
      titleMedium: const TextStyle(color: OC.ink, fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 0.1),
      titleSmall: const TextStyle(color: OC.ink, fontSize: 14, fontWeight: FontWeight.w600),
      bodyMedium: const TextStyle(color: OC.inkDim, fontSize: 14, height: 1.45),
      bodySmall: const TextStyle(color: OC.inkDim, fontSize: 12, height: 1.4),
      labelSmall: const TextStyle(color: OC.inkFaint, fontSize: 10.5, fontWeight: FontWeight.w600, letterSpacing: 1.6),
    ),
    sliderTheme: const SliderThemeData(
      trackHeight: 3,
      activeTrackColor: OC.ion,
      inactiveTrackColor: Color(0x33FFFFFF),
      thumbColor: Colors.white,
      overlayColor: Color(0x227FE3FF),
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8, elevation: 0),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : OC.inkDim),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? OC.ion.withValues(alpha: 0.85) : const Color(0x22FFFFFF)),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.transparent, elevation: 0),
    dialogTheme: const DialogThemeData(backgroundColor: Color(0xF00B1020)),
    inputDecorationTheme: const InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Color(0x14FFFFFF),
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide.none),
      hintStyle: TextStyle(color: OC.inkFaint),
    ),
  );
}
