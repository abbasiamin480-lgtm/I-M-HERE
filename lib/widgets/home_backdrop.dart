import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/theme/horror_theme.dart';

/// Atmospheric horror backdrop featuring `assets/images/home.png`, subtle
/// light flicker, drifting fog/dust motes, and a deep vignette.
class HomeBackdrop extends StatefulWidget {
  const HomeBackdrop({
    super.key,
    required this.child,
    this.darkenOpacity = 0.35,
  });

  final Widget child;
  final double darkenOpacity;

  @override
  State<HomeBackdrop> createState() => _HomeBackdropState();
}

class _HomeBackdropState extends State<HomeBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<_FogDustMote> _motes = List.generate(30, _FogDustMote.seeded);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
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
        Image.asset(
          'assets/images/home.png',
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: HorrorColors.pitchBlack),
        ),
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _HomeAtmospherePainter(
                progress: _controller.value,
                motes: _motes,
                darkenOpacity: widget.darkenOpacity,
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

class _FogDustMote {
  const _FogDustMote({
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

  factory _FogDustMote.seeded(int index) {
    final rng = Random(index * 6271 + 19);
    return _FogDustMote(
      x: rng.nextDouble(),
      y: rng.nextDouble(),
      radius: 1.2 + rng.nextDouble() * 2.5,
      speed: 0.25 + rng.nextDouble() * 0.75,
      phase: rng.nextDouble() * pi * 2,
      isEmber: index % 5 == 0,
    );
  }
}

class _HomeAtmospherePainter extends CustomPainter {
  _HomeAtmospherePainter({
    required this.progress,
    required this.motes,
    required this.darkenOpacity,
  });

  final double progress;
  final List<_FogDustMote> motes;
  final double darkenOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Subtle horror light flicker
    final flickerWave = sin(progress * pi * 12) * sin(progress * pi * 31);
    final extraDark = flickerWave > 0.75 ? 0.14 : 0.0;
    canvas.drawRect(
      rect,
      Paint()
        ..color = HorrorColors.pitchBlack.withValues(
          alpha: (darkenOpacity + extraDark).clamp(0.0, 0.92),
        ),
    );

    // Drifting fog bands
    for (var i = 0; i < 3; i++) {
      final yBase = size.height * (0.28 + i * 0.28);
      final xShift = sin((progress + i * 0.33) * pi * 2) * size.width * 0.09;
      final fogRect = Rect.fromCenter(
        center: Offset(size.width * 0.5 + xShift, yBase),
        width: size.width * 1.35,
        height: size.height * 0.24,
      );
      canvas.drawOval(
        fogRect,
        Paint()
          ..color = HorrorColors.darkSlate.withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
      );
    }

    // Floating dust & ember particles
    for (final mote in motes) {
      final y = ((mote.y - progress * mote.speed) % 1.0) * size.height;
      final x = (mote.x * size.width) +
          sin(progress * pi * 4 + mote.phase) * 16.0;
      final alpha =
          0.20 + 0.38 * (0.5 + 0.5 * sin(progress * pi * 6 + mote.phase));
      final color = mote.isEmber
          ? HorrorColors.glowingEmber.withValues(alpha: alpha * 0.75)
          : HorrorColors.flashlightAmber.withValues(alpha: alpha * 0.42);
      canvas.drawCircle(Offset(x, y), mote.radius, Paint()..color = color);
    }

    // Heavy horror vignette
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: 0.95,
          colors: [
            Colors.transparent,
            HorrorColors.pitchBlack.withValues(alpha: 0.88),
          ],
          stops: const [0.42, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _HomeAtmospherePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.darkenOpacity != darkenOpacity;
  }
}
