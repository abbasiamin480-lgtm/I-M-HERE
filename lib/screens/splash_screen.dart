import 'package:material_ui/material_ui.dart';

import '../core/services/audio_manager.dart';
import '../core/theme/horror_theme.dart';
import '../network/network_controller.dart';
import '../widgets/home_backdrop.dart';
import 'start_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.controller,
    this.duration = const Duration(milliseconds: 3500),
    this.autoNavigate = true,
  });

  final NetworkController controller;
  final Duration duration;
  final bool autoNavigate;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    AudioManager.instance.preloadAssets();

    _progressController = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            widget.autoNavigate &&
            !_navigated &&
            mounted) {
          _navigated = true;
          Navigator.of(context).pushReplacement(
            PageRouteBuilder<void>(
              transitionDuration: const Duration(milliseconds: 650),
              pageBuilder: (_, _, _) =>
                  StartScreen(controller: widget.controller),
              transitionsBuilder: (_, animation, _, child) =>
                  FadeTransition(opacity: animation, child: child),
            ),
          );
        }
      });

    _progressController.forward();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  String _statusText(double progress) {
    if (progress < 0.34) return 'LOCKING THE DOORS...';
    if (progress < 0.70) return 'HIDING THE FUSES...';
    return 'IT IS WAKING UP...';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HorrorColors.pitchBlack,
      body: HomeBackdrop(
        darkenOpacity: 0.28,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
            child: Column(
              children: [
                const Spacer(),
                Text(
                  "I'm here",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: HorrorPalette.displayFont,
                    fontSize: 72,
                    letterSpacing: 3.5,
                    color: HorrorColors.glowingEmber,
                    shadows: [
                      Shadow(
                        color: HorrorColors.bloodCrimson,
                        blurRadius: 24,
                      ),
                      const Shadow(
                        color: Colors.black,
                        offset: Offset(4, 4),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                AnimatedBuilder(
                  animation: _progressController,
                  builder: (context, _) {
                    final value = _progressController.value.clamp(0.0, 1.0);
                    final pct = (value * 100).round();
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _statusText(value),
                                style: const TextStyle(
                                  fontFamily: HorrorPalette.hudFont,
                                  fontSize: 13,
                                  letterSpacing: 1.8,
                                  color: HorrorColors.flashlightAmber,
                                ),
                              ),
                              Text(
                                '$pct%',
                                style: const TextStyle(
                                  fontFamily: HorrorPalette.hudFont,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: HorrorColors.glowingEmber,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 16,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color:
                                  HorrorColors.pitchBlack.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: HorrorColors.bloodCrimson,
                                width: 1.6,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: HorrorColors.bloodCrimson
                                      .withValues(alpha: 0.45),
                                  blurRadius: 12,
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(7),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: value,
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          HorrorColors.bloodCrimson,
                                          HorrorColors.glowingEmber,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
