import 'dart:math';

import 'package:flutter/material.dart';

/// Colours for one painted landscape: sky, sun, three mountain layers,
/// the lake and the trees.
class ScenePalette {
  final Color skyTop, skyBottom, sun, far, mid, near, water, trees;

  const ScenePalette({
    required this.skyTop,
    required this.skyBottom,
    required this.sun,
    required this.far,
    required this.mid,
    required this.near,
    required this.water,
    required this.trees,
  });
}

/// Morning, day, dusk and the app's own green. Each trip gets one of these.
const scenePalettes = [
  ScenePalette(
    skyTop: Color(0xffff9e7a),
    skyBottom: Color(0xffffe3b8),
    sun: Color(0xfffff3b0),
    far: Color(0xffb29bc2),
    mid: Color(0xff7d6fa6),
    near: Color(0xff44497d),
    water: Color(0xff8fb0d0),
    trees: Color(0xff2b3558),
  ),
  ScenePalette(
    skyTop: Color(0xff3d8fd6),
    skyBottom: Color(0xffbfe4f7),
    sun: Color(0xfffff8d6),
    far: Color(0xff9fbccc),
    mid: Color(0xff5e8f7c),
    near: Color(0xff2f6b4f),
    water: Color(0xff5ba4c8),
    trees: Color(0xff1e4d37),
  ),
  ScenePalette(
    skyTop: Color(0xff2e1f5e),
    skyBottom: Color(0xfff28c6b),
    sun: Color(0xffffd18a),
    far: Color(0xff7a5a96),
    mid: Color(0xff4f3d78),
    near: Color(0xff2a2450),
    water: Color(0xff8c6ba8),
    trees: Color(0xff1b1736),
  ),
  ScenePalette(
    skyTop: Color(0xff176b5b),
    skyBottom: Color(0xffa6dccb),
    sun: Color(0xfffff8e1),
    far: Color(0xff7fb3a5),
    mid: Color(0xff3f8070),
    near: Color(0xff22574a),
    water: Color(0xff4e9c8a),
    trees: Color(0xff123d33),
  ),
];

/// A number that is always the same for the same text, so a trip keeps
/// its scene every time the app opens (String.hashCode is not guaranteed
/// to stay the same between runs).
int stableSeed(String text) =>
    text.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x7fffffff);

/// A painted mountain-and-lake landscape. It is drawn in code, so it needs
/// no image files or internet. [seed] decides the shape and colours.
/// With [animate], the sun rises and the scene fades in once when shown.
class LandscapeScene extends StatelessWidget {
  final int seed;
  final bool animate;

  /// Forces a palette (index into [scenePalettes]) instead of the seed's.
  final int? palette;

  const LandscapeScene({
    super.key,
    required this.seed,
    this.animate = false,
    this.palette,
  });

  ScenePalette get _palette =>
      scenePalettes[(palette ?? seed) % scenePalettes.length];

  @override
  Widget build(BuildContext context) {
    Widget paint(double progress) => CustomPaint(
      painter: LandscapePainter(seed, _palette, progress),
      child: const SizedBox.expand(),
    );
    if (!animate) return paint(1);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
      builder: (_, t, _) => paint(t),
    );
  }
}

class LandscapePainter extends CustomPainter {
  final int seed;
  final ScenePalette colors;

  /// 0 = sun below the hills, 1 = sun fully risen.
  final double progress;

  LandscapePainter(this.seed, this.colors, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0) return;
    final rng = Random(seed);
    final rect = Offset.zero & size;

    // Sky
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.skyTop, colors.skyBottom],
        ).createShader(rect),
    );

    // Sun with a soft glow; rises as progress goes from 0 to 1.
    final sunX = w * (0.2 + 0.6 * rng.nextDouble());
    final sunY = h * (0.75 - 0.45 * progress);
    final r = h * 0.11;
    canvas.drawCircle(
      Offset(sunX, sunY),
      r * 3,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                colors.sun.withValues(alpha: 0.55),
                colors.sun.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(sunX, sunY), radius: r * 3),
            ),
    );
    canvas.drawCircle(Offset(sunX, sunY), r, Paint()..color = colors.sun);

    // Clouds
    final cloud = Paint()..color = Colors.white.withValues(alpha: 0.35);
    for (var i = 0; i < 3; i++) {
      final cx = w * rng.nextDouble(), cy = h * (0.12 + 0.2 * rng.nextDouble());
      final cw = w * (0.12 + 0.1 * rng.nextDouble());
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy), width: cw, height: h * 0.06),
        cloud,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + cw * 0.2, cy - h * 0.025),
          width: cw * 0.6,
          height: h * 0.06,
        ),
        cloud,
      );
    }

    // Three mountain ranges, far to near. The far one has snow caps.
    _range(
      canvas,
      size,
      rng,
      baseY: h * 0.55,
      height: h * 0.32,
      peaks: 5,
      color: colors.far,
      snow: true,
    );
    _range(
      canvas,
      size,
      rng,
      baseY: h * 0.66,
      height: h * 0.22,
      peaks: 4,
      color: colors.mid,
    );
    _range(
      canvas,
      size,
      rng,
      baseY: h * 0.76,
      height: h * 0.12,
      peaks: 6,
      color: colors.near,
    );

    // Lake with light ripples
    final lakeTop = h * 0.8;
    final lake = Rect.fromLTRB(0, lakeTop, w, h);
    canvas.drawRect(
      lake,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.water, Color.lerp(colors.water, colors.near, 0.5)!],
        ).createShader(lake),
    );
    final ripple = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..strokeWidth = 1.2;
    for (var i = 0; i < 6; i++) {
      final y = lakeTop + (h - lakeTop) * (0.2 + 0.7 * rng.nextDouble());
      final x = w * rng.nextDouble();
      canvas.drawLine(Offset(x, y), Offset(x + w * 0.08, y), ripple);
    }

    // Pine trees along the shore
    final tree = Paint()..color = colors.trees;
    final count = 5 + rng.nextInt(6);
    for (var i = 0; i < count; i++) {
      final x = w * rng.nextDouble();
      final th = h * (0.1 + 0.08 * rng.nextDouble());
      final tw = th * 0.45;
      final base = lakeTop + 1;
      for (var layer = 0; layer < 3; layer++) {
        final top = base - th + layer * th * 0.22;
        final bottom = base - th * 0.15 - (2 - layer) * th * 0.18;
        canvas.drawPath(
          Path()
            ..moveTo(x, top)
            ..lineTo(x - tw / 2 * (0.6 + layer * 0.2), bottom)
            ..lineTo(x + tw / 2 * (0.6 + layer * 0.2), bottom)
            ..close(),
          tree,
        );
      }
    }
  }

  void _range(
    Canvas canvas,
    Size size,
    Random rng, {
    required double baseY,
    required double height,
    required int peaks,
    required Color color,
    bool snow = false,
  }) {
    final w = size.width, h = size.height;
    // Alternating high (peak) and low (valley) points across the width.
    final points = <Offset>[Offset(0, baseY - height * 0.3 * rng.nextDouble())];
    final step = w / (peaks * 2);
    for (var i = 1; i <= peaks * 2; i++) {
      final isPeak = i.isOdd;
      final y = isPeak
          ? baseY - height * (0.55 + 0.45 * rng.nextDouble())
          : baseY - height * 0.25 * rng.nextDouble();
      // Small random shift so peaks are not evenly spaced; the last point
      // stays exactly on the right edge so the range has no gap there.
      final jitter = i == peaks * 2 ? 0 : step * 0.4 * (rng.nextDouble() - 0.5);
      points.add(Offset(step * i + jitter, y));
    }
    final path = Path()..moveTo(0, h);
    for (final p in points) {
      path.lineTo(p.dx, p.dy);
    }
    path
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(path, Paint()..color = color);

    if (!snow) return;
    final snowPaint = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (var i = 1; i < points.length - 1; i += 2) {
      final tip = points[i], left = points[i - 1], right = points[i + 1];
      const t = 0.28; // how far down the slopes the snow reaches
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(Offset.lerp(tip, left, t)!.dx, Offset.lerp(tip, left, t)!.dy)
          ..lineTo(tip.dx, Offset.lerp(tip, left, t * 0.6)!.dy)
          ..lineTo(
            Offset.lerp(tip, right, t)!.dx,
            Offset.lerp(tip, right, t)!.dy,
          )
          ..close(),
        snowPaint,
      );
    }
  }

  @override
  bool shouldRepaint(LandscapePainter old) =>
      old.seed != seed || old.colors != colors || old.progress != progress;
}
