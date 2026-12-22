import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/theme/horror_theme.dart';

class CreepyBackground extends StatefulWidget {
  const CreepyBackground({
    super.key,
    required this.child,
    this.intensity = 1.0,
  });

  final Widget child;
  final double intensity;

  @override
  State<CreepyBackground> createState() => _CreepyBackgroundState();
}

class _CreepyBackgroundState extends State<CreepyBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<_DustMote> _motes = List.generate(28, _DustMote.seeded);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _CreepyBackdropPainter(
                progress: _controller.value,
                motes: _motes,
                intensity: widget.intensity,
              ),
              size: Size.infinite,
            );
          },
        ),
        widget.child,
      ],
    );
  }
}

class _DustMote {
  const _DustMote({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.phase,
    required this.isEmber,
  });

  final double x;
  final double y;
  final double radius;
  final double speed;
  final double phase;
  final bool isEmber;

  factory _DustMote.seeded(int index) {
    final rng = Random(index * 7919 + 13);
    return _DustMote(
      x: rng.nextDouble(),
      y: rng.nextDouble(),
      radius: 1.2 + rng.nextDouble() * 2.4,
      speed: 0.35 + rng.nextDouble() * 0.85,
      phase: rng.nextDouble() * pi * 2,
      isEmber: index % 4 == 0,
    );
  }
}

class _CreepyBackdropPainter extends CustomPainter {
  _CreepyBackdropPainter({
    required this.progress,
    required this.motes,
    required this.intensity,
  });

  final double progress;
  final List<_DustMote> motes;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = HorrorColors.pitchBlack);

    final flicker = 0.72 +
        0.18 * sin(progress * pi * 8) +
        0.10 * sin(progress * pi * 21);

    // Sweeping flashlight amber beam from top-left
    final beamOrigin = Offset(size.width * 0.14, size.height * 0.18);
    final sweepAngle = 0.42 + 0.14 * sin(progress * pi * 2);
    final beamPath = Path()
      ..moveTo(beamOrigin.dx, beamOrigin.dy)
      ..lineTo(
        beamOrigin.dx + cos(sweepAngle - 0.25) * size.width * 1.1,
        beamOrigin.dy + sin(sweepAngle - 0.25) * size.width * 1.1,
      )
      ..lineTo(
        beamOrigin.dx + cos(sweepAngle + 0.25) * size.width * 1.1,
        beamOrigin.dy + sin(sweepAngle + 0.25) * size.width * 1.1,
      )
      ..close();

    final beamPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.75, -0.65),
        radius: 1.25,
        colors: [
          HorrorColors.flashlightAmber.withValues(alpha: 0.12 * flicker * intensity),
          HorrorColors.flashlightAmber.withValues(alpha: 0.03 * flicker * intensity),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawPath(beamPath, beamPaint);

    // Lurking crimson pulse from bottom-right shadow
    final crimsonGlow = Paint()
      ..shader = RadialGradient(
        center: Alignment(
          0.72 + 0.08 * sin(progress * pi * 2),
          0.75 + 0.06 * cos(progress * pi * 2),
        ),
        radius: 0.85,
        colors: [
          HorrorColors.bloodCrimson.withValues(alpha: 0.22 * flicker * intensity),
          HorrorColors.darkSlate.withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, crimsonGlow);

    // Subtle drifting fog bands
    for (var i = 0; i < 3; i++) {
      final yBase = size.height * (0.28 + i * 0.26);
      final xShift = sin((progress + i * 0.33) * pi * 2) * size.width * 0.08;
      final fogRect = Rect.fromCenter(
        center: Offset(size.width * 0.5 + xShift, yBase),
        width: size.width * 1.25,
        height: size.height * 0.22,
      );
      canvas.drawOval(
        fogRect,
        Paint()
          ..color = HorrorColors.darkSlate.withValues(alpha: 0.24)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 36),
      );
    }

    // Floating dust & ember particles
    for (final mote in motes) {
      final y = ((mote.y - progress * mote.speed) % 1.0) * size.height;
      final x = (mote.x * size.width) +
          sin(progress * pi * 4 + mote.phase) * 14.0;
      final alpha = 0.22 + 0.35 * (0.5 + 0.5 * sin(progress * pi * 6 + mote.phase));
      final color = mote.isEmber
          ? HorrorColors.glowingEmber.withValues(alpha: alpha * 0.75)
          : HorrorColors.flashlightAmber.withValues(alpha: alpha * 0.45);
      canvas.drawCircle(Offset(x, y), mote.radius, Paint()..color = color);
    }

    // Subtle CRT scanlines
    final scanPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scanPaint);
    }

    // Heavy vignette around edges
    final vignette = Paint()
      ..shader = RadialGradient(
        radius: 0.95,
        colors: [
          Colors.transparent,
          HorrorColors.pitchBlack.withValues(alpha: 0.88),
        ],
        stops: const [0.48, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, vignette);
  }

  @override
  bool shouldRepaint(covariant _CreepyBackdropPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.intensity != intensity;
  }
}
