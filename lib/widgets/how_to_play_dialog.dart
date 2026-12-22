import 'package:material_ui/material_ui.dart';

import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import 'horror_widgets.dart';

Future<void> showHowToPlayDialog(BuildContext context) {
  FeedbackService.instance.playClick();
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.82),
    builder: (_) => const _HowToPlayDialog(),
  );
}

class _HowToPlayDialog extends StatelessWidget {
  const _HowToPlayDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: HorrorPanel(
          borderColor: HorrorColors.flashlightAmber.withValues(alpha: 0.8),
          padding: const EdgeInsets.all(18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.help_outline,
                      color: HorrorColors.flashlightAmber,
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'HOW TO PLAY',
                        style: TextStyle(
                          fontFamily: HorrorPalette.displayFont,
                          fontSize: 30,
                          letterSpacing: 2.0,
                          color: HorrorColors.flashlightAmber,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        FeedbackService.instance.playClick();
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(
                        Icons.close,
                        color: HorrorColors.boneWhite,
                      ),
                    ),
                  ],
                ),
                const Divider(color: HorrorColors.slateBorder, height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cards = const [
                      _GuideCard(
                        step: '1',
                        icon: Icons.directions_run,
                        accent: HorrorColors.flashlightAmber,
                        title: 'SPREAD OUT & 5s FREEZE',
                        description:
                            'You have 10s to scatter across the mansion. When the 5s FREEZE hits, everyone locks and one player awakens as THE MONSTER!',
                      ),
                      _GuideCard(
                        step: '2',
                        icon: Icons.electrical_services,
                        accent: Color(0xFF7ED957),
                        title: 'REPAIR 4 FUSES TO ESCAPE',
                        description:
                            'Find and hold REPAIR on all 4 Fuse Boxes. Progress is saved if interrupted. Slam doors behind you or hide in closets to survive!',
                      ),
                      _GuideCard(
                        step: '3',
                        icon: Icons.health_and_safety,
                        accent: HorrorColors.glowingEmber,
                        title: 'RESCUE CAGED TEAMMATES',
                        description:
                            'Caught survivors are locked in Cursed Cages (25s first, 15s repeat). Hold RESCUE before their timer hits zero to free them with a speed boost!',
                      ),
                    ];
                    if (constraints.maxWidth < 520) {
                      return Column(
                        children: [
                          for (var i = 0; i < cards.length; i++) ...[
                            cards[i],
                            if (i < cards.length - 1) const SizedBox(height: 10),
                          ],
                        ],
                      );
                    }
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: cards[0]),
                          const SizedBox(width: 12),
                          Expanded(child: cards[1]),
                          const SizedBox(width: 12),
                          Expanded(child: cards[2]),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                HorrorButton(
                  label: 'GOT IT',
                  compact: true,
                  primaryColor: HorrorColors.bloodCrimson,
                  accentColor: HorrorColors.glowingEmber,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    required this.step,
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
  });

  final String step;
  final IconData icon;
  final Color accent;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HorrorColors.pitchBlack.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.7), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.2),
                  border: Border.all(color: accent, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  step,
                  style: TextStyle(
                    fontFamily: HorrorPalette.displayFont,
                    fontSize: 18,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Icon(icon, color: accent, size: 22),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontFamily: HorrorPalette.displayFont,
              fontSize: 19,
              letterSpacing: 1.2,
              color: accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: const TextStyle(
              fontFamily: HorrorPalette.hudFont,
              fontSize: 12,
              height: 1.4,
              color: HorrorColors.boneWhite,
            ),
          ),
        ],
      ),
    );
  }
}
