import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Frosted panel. The tint stays readable even where the platform cannot blur the 3D view beneath.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 22, this.padding = const EdgeInsets.all(16), this.strong = false});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: r,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: strong
                  ? const [Color(0xCC0E1426), Color(0xE6060912)]
                  : const [Color(0xB8121A30), Color(0xD6060912)], // dark enough to read over bright planets (platform views can't be blurred)
            ),
            border: Border.all(color: OC.hairline, width: 0.8),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Scales to 0.97 while pressed so every tap gets immediate feedback.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap, this.semanticLabel, this.enabled = true});
  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && widget.onTap != null;
    return Semantics(
      button: true,
      enabled: active,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: active ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: active
            ? () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              }
            : null,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 140),
          curve: easeOutStrong,
          child: AnimatedOpacity(opacity: active ? 1 : 0.4, duration: const Duration(milliseconds: 160), child: widget.child),
        ),
      ),
    );
  }
}

/// Round glass icon button, 44pt minimum touch target.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({super.key, required this.icon, required this.onTap, required this.label, this.active = false, this.size = 44});
  final IconData icon;
  final VoidCallback? onTap;
  final String label;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Pressable(
        semanticLabel: label,
        onTap: onTap,
        child: Glass(
          radius: size / 2,
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: size,
            height: size,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Icon(icon, key: ValueKey('$icon$active'), size: size * 0.45, color: active ? OC.ion : OC.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// Selectable capsule.
class Chip2 extends StatelessWidget {
  const Chip2({super.key, required this.label, required this.selected, required this.onTap, this.icon});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: label,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: easeOutStrong,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(40),
          color: selected ? OC.ion.withValues(alpha: 0.18) : const Color(0x14FFFFFF),
          border: Border.all(color: selected ? OC.ion.withValues(alpha: 0.7) : OC.hairline, width: 0.8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 15, color: selected ? OC.ion : OC.inkDim), const SizedBox(width: 6)],
          Text(label, style: TextStyle(color: selected ? OC.ink : OC.inkDim, fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

/// Primary call to action with the ion→violet gradient.
class GlowButton extends StatelessWidget {
  const GlowButton({super.key, required this.label, required this.onTap, this.icon, this.compact = false});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: label,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 22, vertical: compact ? 10 : 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(40),
          gradient: OC.accent,
          boxShadow: [BoxShadow(color: OC.ion.withValues(alpha: 0.35), blurRadius: 22, spreadRadius: -6)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 18, color: const Color(0xFF071022)), const SizedBox(width: 8)],
          Text(label, style: const TextStyle(color: Color(0xFF071022), fontWeight: FontWeight.w700, fontSize: 14, letterSpacing: 0.3)),
        ]),
      ),
    );
  }
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: Theme.of(context).textTheme.labelSmall!.copyWith(color: color));
}

/// Short-lived message at the top of the screen.
void showToast(BuildContext context, String text, {IconData icon = Icons.auto_awesome}) {
  final overlay = Overlay.of(context);
  late OverlayEntry e;
  e = OverlayEntry(builder: (_) => _Toast(text: text, icon: icon, onDone: () => e.remove()));
  overlay.insert(e);
}

class _Toast extends StatefulWidget {
  const _Toast({required this.text, required this.icon, required this.onDone});
  final String text;
  final IconData icon;
  final VoidCallback onDone;
  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 400))..forward();
  late final Timer _hide;
  @override
  void initState() {
    super.initState();
    _hide = Timer(const Duration(milliseconds: 2400), () async {
      await c.animateBack(0, duration: const Duration(milliseconds: 250));
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _hide.cancel();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: c, curve: easeOutStrong);
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 64,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(a),
            child: Center(
              child: Glass(
                strong: true,
                radius: 30,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(widget.icon, size: 16, color: OC.solar),
                  const SizedBox(width: 8),
                  Flexible(child: Text(widget.text, style: const TextStyle(color: OC.ink, fontSize: 13, fontWeight: FontWeight.w600, decoration: TextDecoration.none))),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
