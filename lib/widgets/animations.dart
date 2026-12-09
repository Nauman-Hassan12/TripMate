import 'package:flutter/material.dart';

/// Fades a list item in while it slides up a little. Items further down
/// the list start slightly later ([index]), so a list appears one card
/// after another. It only plays the first time the item is shown.
class FadeSlideIn extends StatelessWidget {
  final int index;
  final Widget child;

  const FadeSlideIn({super.key, this.index = 0, required this.child});

  @override
  Widget build(BuildContext context) {
    final delay = 60 * index.clamp(0, 6); // ms; capped for long lists
    final total = 350 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}

/// A progress bar that slides smoothly to a new value instead of jumping.
class AnimatedBar extends StatelessWidget {
  final double value;
  final Color? color;
  final double minHeight;

  const AnimatedBar({
    super.key,
    required this.value,
    this.color,
    this.minHeight = 8,
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0, 1).toDouble()),
    duration: const Duration(milliseconds: 600),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => LinearProgressIndicator(
      value: v,
      minHeight: minHeight,
      color: color,
      borderRadius: BorderRadius.circular(minHeight / 2),
    ),
  );
}

/// Cross-fades between loading, empty, error and content views.
/// Give each view a different [Key] so the switch is noticed.
Widget smoothSwitch(Widget child) => AnimatedSwitcher(
  duration: const Duration(milliseconds: 300),
  switchInCurve: Curves.easeOut,
  switchOutCurve: Curves.easeIn,
  child: child,
);

/// Hero tag shared by a trip's picture on its card and on its overview,
/// so the picture grows smoothly from one screen to the other.
String tripHeroTag(int? tripId) => 'trip-scene-$tripId';
