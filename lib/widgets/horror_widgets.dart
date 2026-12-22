import 'package:material_ui/material_ui.dart';

import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import '../models/player_info.dart';

class HorrorPanel extends StatelessWidget {
  const HorrorPanel({
    super.key,
    required this.child,
    this.borderColor = HorrorColors.slateBorder,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final Color borderColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: HorrorColors.darkSlate.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: HorrorColors.pitchBlack.withValues(alpha: 0.75),
            blurRadius: 18,
            spreadRadius: 2,
          ),
        ],
      ),
      child: child,
    );
  }
}

class HorrorButton extends StatelessWidget {
  const HorrorButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primaryColor = HorrorColors.bloodCrimson,
    this.accentColor = HorrorColors.glowingEmber,
    this.textColor = HorrorColors.boneWhite,
    this.isLoading = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color primaryColor;
  final Color accentColor;
  final Color textColor;
  final bool isLoading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: enabled
              ? () {
                  FeedbackService.instance.playClick();
                  FeedbackService.instance.vibrateShort();
                  onPressed!();
                }
              : null,
          child: Ink(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 14 : 20,
              vertical: compact ? 10 : 14,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  primaryColor,
                  Color.lerp(primaryColor, HorrorColors.pitchBlack, 0.45)!,
                ],
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: enabled ? accentColor : HorrorColors.slateBorder,
                width: 1.6,
              ),
              boxShadow: enabled
                  ? [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.28),
                        blurRadius: 12,
                        spreadRadius: 0.5,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isLoading) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                ] else if (icon != null) ...[
                  Icon(icon, color: textColor, size: compact ? 18 : 20),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: HorrorPalette.displayFont,
                      fontSize: compact ? 18 : 22,
                      letterSpacing: 1.8,
                      color: textColor,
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

class PlayerAvatarBadge extends StatelessWidget {
  const PlayerAvatarBadge({
    super.key,
    required this.colorValue,
    this.size = 34,
    this.isHunter = false,
  });

  final int colorValue;
  final double size;
  final bool isHunter;

  @override
  Widget build(BuildContext context) {
    final color = Color(colorValue);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.24),
        border: Border.all(
          color: isHunter ? HorrorColors.glowingEmber : color,
          width: 2.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isHunter ? HorrorColors.glowingEmber : color)
                .withValues(alpha: 0.4),
            blurRadius: 8,
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: size * 0.48,
          height: size * 0.48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isHunter ? HorrorColors.glowingEmber : color,
          ),
        ),
      ),
    );
  }
}

class PlayerRowCard extends StatelessWidget {
  const PlayerRowCard({
    super.key,
    required this.player,
    required this.isLocalPlayer,
  });

  final PlayerInfo player;
  final bool isLocalPlayer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: HorrorColors.pitchBlack.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isLocalPlayer
              ? HorrorColors.flashlightAmber.withValues(alpha: 0.8)
              : HorrorColors.slateBorder,
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          PlayerAvatarBadge(
            colorValue: player.colorValue,
            size: 30,
            isHunter: player.isHunter,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              player.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: HorrorPalette.hudFont,
                fontSize: 15,
                color: HorrorColors.boneWhite,
              ),
            ),
          ),
          if (player.isHost)
            _TagPill(
              text: 'HOST',
              color: HorrorColors.glowingEmber,
            ),
          if (isLocalPlayer) ...[
            const SizedBox(width: 6),
            _TagPill(
              text: 'YOU',
              color: HorrorColors.flashlightAmber,
            ),
          ],
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color, width: 1),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: HorrorPalette.hudFont,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
