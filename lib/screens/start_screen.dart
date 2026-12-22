import 'package:material_ui/material_ui.dart';

import '../core/services/audio_manager.dart';
import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import '../network/network_controller.dart';
import '../widgets/home_backdrop.dart';
import '../widgets/how_to_play_dialog.dart';
import '../widgets/settings_modal.dart';
import 'mode_selection_screen.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({
    super.key,
    required this.controller,
  });

  final NetworkController controller;

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    AudioManager.instance.startBgm();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _openModeSelection() {
    FeedbackService.instance.playClick();
    FeedbackService.instance.vibrateShort();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, _, _) =>
            ModeSelectionScreen(controller: widget.controller),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HorrorColors.pitchBlack,
      body: HomeBackdrop(
        darkenOpacity: 0.44,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Stack(
              children: [
                // Top-right corner Settings & How To Play buttons
                Positioned(
                  top: 0,
                  right: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CornerIconButton(
                        tooltip: 'HOW TO PLAY',
                        icon: Icons.question_mark_rounded,
                        label: 'HOW TO PLAY',
                        accent: HorrorColors.flashlightAmber,
                        onPressed: () => showHowToPlayDialog(context),
                      ),
                      const SizedBox(width: 10),
                      _CornerIconButton(
                        tooltip: 'SETTINGS',
                        icon: Icons.settings,
                        accent: HorrorColors.glowingEmber,
                        onPressed: () => showAudioSettingsModal(context),
                      ),
                    ],
                  ),
                ),
                // Center title + single prominent START button
                Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, _) {
                            final glow = 14.0 + 14.0 * _pulseController.value;
                            return Text(
                              "I'm here",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: HorrorPalette.displayFont,
                                fontSize: 78,
                                height: 1.0,
                                letterSpacing: 4.0,
                                color: HorrorColors.glowingEmber,
                                shadows: [
                                  Shadow(
                                    color: HorrorColors.bloodCrimson,
                                    blurRadius: glow,
                                  ),
                                  const Shadow(
                                    color: Colors.black,
                                    offset: Offset(4, 4),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'SURVIVE THE DARKNESS  •  TRUST NO ONE',
                          style: TextStyle(
                            fontFamily: HorrorPalette.hudFont,
                            fontSize: 12,
                            letterSpacing: 2.2,
                            color: HorrorColors.flashlightAmber,
                          ),
                        ),
                        const SizedBox(height: 36),
                        AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, _) {
                            final glow = 0.35 + 0.35 * _pulseController.value;
                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: _openModeSelection,
                                child: Ink(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 62,
                                    vertical: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        HorrorColors.bloodCrimson,
                                        Color(0xFF3E0408),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: HorrorColors.glowingEmber,
                                      width: 2.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: HorrorColors.glowingEmber
                                            .withValues(alpha: glow),
                                        blurRadius: 24,
                                        spreadRadius: 2,
                                      ),
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.75),
                                        offset: const Offset(0, 6),
                                        blurRadius: 14,
                                      ),
                                    ],
                                  ),
                                  child: const Text(
                                    'START',
                                    style: TextStyle(
                                      fontFamily: HorrorPalette.displayFont,
                                      fontSize: 36,
                                      letterSpacing: 4.0,
                                      color: HorrorColors.boneWhite,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CornerIconButton extends StatelessWidget {
  const _CornerIconButton({
    required this.tooltip,
    required this.icon,
    required this.accent,
    required this.onPressed,
    this.label,
  });

  final String tooltip;
  final IconData icon;
  final Color accent;
  final VoidCallback onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Ink(
            padding: EdgeInsets.symmetric(
              horizontal: label != null ? 12 : 10,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: HorrorColors.pitchBlack.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accent.withValues(alpha: 0.75),
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: accent, size: 19),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    label!,
                    style: TextStyle(
                      fontFamily: HorrorPalette.hudFont,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                      color: accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
