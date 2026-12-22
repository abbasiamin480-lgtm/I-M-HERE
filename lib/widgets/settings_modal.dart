import 'package:material_ui/material_ui.dart';

import '../core/services/audio_manager.dart';
import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import 'horror_widgets.dart';

Future<void> showAudioSettingsModal(BuildContext context) {
  FeedbackService.instance.playClick();
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.78),
    builder: (_) => const _AudioSettingsDialog(),
  );
}

class _AudioSettingsDialog extends StatelessWidget {
  const _AudioSettingsDialog();

  @override
  Widget build(BuildContext context) {
    final audio = AudioManager.instance;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: HorrorPanel(
          borderColor: HorrorColors.bloodCrimson.withValues(alpha: 0.9),
          padding: const EdgeInsets.all(20),
          child: ListenableBuilder(
            listenable: audio,
            builder: (context, _) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.settings,
                          color: HorrorColors.glowingEmber,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'AUDIO SETTINGS',
                            style: TextStyle(
                              fontFamily: HorrorPalette.displayFont,
                              fontSize: 28,
                              letterSpacing: 2.0,
                              color: HorrorColors.glowingEmber,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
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
                    const Divider(color: HorrorColors.slateBorder, height: 18),
                    _VolumeControlRow(
                      title: "MUSIC (I'm here)",
                      icon: audio.bgmMuted ? Icons.music_off : Icons.music_note,
                      volume: audio.bgmVolume,
                      muted: audio.bgmMuted,
                      accentColor: HorrorColors.glowingEmber,
                      onToggleMute: () {
                        FeedbackService.instance.playClick();
                        audio.toggleBgmMute();
                      },
                      onVolumeChanged: audio.setBgmVolume,
                    ),
                    const SizedBox(height: 14),
                    _VolumeControlRow(
                      title: 'SOUND EFFECTS (SFX)',
                      icon: audio.sfxMuted ? Icons.volume_off : Icons.volume_up,
                      volume: audio.sfxVolume,
                      muted: audio.sfxMuted,
                      accentColor: HorrorColors.flashlightAmber,
                      onToggleMute: () {
                        audio.toggleSfxMute();
                      },
                      onVolumeChanged: audio.setSfxVolume,
                    ),
                    const SizedBox(height: 18),
                    HorrorButton(
                      label: 'DONE',
                      compact: true,
                      primaryColor: HorrorColors.bloodCrimson,
                      accentColor: HorrorColors.glowingEmber,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _VolumeControlRow extends StatelessWidget {
  const _VolumeControlRow({
    required this.title,
    required this.icon,
    required this.volume,
    required this.muted,
    required this.accentColor,
    required this.onToggleMute,
    required this.onVolumeChanged,
  });

  final String title;
  final IconData icon;
  final double volume;
  final bool muted;
  final Color accentColor;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onVolumeChanged;

  @override
  Widget build(BuildContext context) {
    final pct = muted ? 0 : (volume * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: HorrorColors.pitchBlack.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: muted
              ? HorrorColors.slateBorder
              : accentColor.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: muted ? HorrorColors.ashGrey : accentColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: HorrorColors.boneWhite,
                  ),
                ),
              ),
              Text(
                muted ? 'MUTED' : '$pct%',
                style: TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: muted ? HorrorColors.glowingEmber : accentColor,
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onToggleMute,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: muted
                        ? HorrorColors.bloodCrimson.withValues(alpha: 0.35)
                        : HorrorColors.darkSlate,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: muted
                          ? HorrorColors.glowingEmber
                          : HorrorColors.slateBorder,
                    ),
                  ),
                  child: Text(
                    muted ? 'UNMUTE' : 'MUTE',
                    style: const TextStyle(
                      fontFamily: HorrorPalette.hudFont,
                      fontSize: 10,
                      color: HorrorColors.boneWhite,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: muted ? HorrorColors.ashGrey : accentColor,
              inactiveTrackColor: HorrorColors.slateBorder,
              thumbColor: muted ? HorrorColors.ashGrey : accentColor,
              overlayColor: accentColor.withValues(alpha: 0.2),
            ),
            child: Slider(
              value: muted ? 0.0 : volume,
              onChanged: onVolumeChanged,
            ),
          ),
        ],
      ),
    );
  }
}
