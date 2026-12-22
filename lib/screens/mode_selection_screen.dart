import 'package:material_ui/material_ui.dart';

import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import '../game/bot_ai_controller.dart';
import '../network/network_controller.dart';
import '../widgets/home_backdrop.dart';
import '../widgets/horror_widgets.dart';
import '../widgets/settings_modal.dart';
import 'title_screen.dart';

class ModeSelectionScreen extends StatefulWidget {
  const ModeSelectionScreen({
    super.key,
    required this.controller,
  });

  final NetworkController controller;

  @override
  State<ModeSelectionScreen> createState() => _ModeSelectionScreenState();
}

class _ModeSelectionScreenState extends State<ModeSelectionScreen> {
  bool _showBotSetup = false;
  late final TextEditingController _nameController;
  late int _selectedColorValue;
  int _botCount = 4;
  BotDifficulty _difficulty = BotDifficulty.normal;
  BotRolePreference _rolePreference = BotRolePreference.random;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.controller.localPlayerName,
    );
    _selectedColorValue = widget.controller.localColorValue;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _openLocalMultiplayer() {
    FeedbackService.instance.playClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TitleScreen(controller: widget.controller),
      ),
    );
  }

  Future<void> _startBotHunt() async {
    FeedbackService.instance.playMonsterRoar();
    FeedbackService.instance.vibrateWarning();
    await widget.controller.startOfflineBotMatch(
      playerName: _nameController.text,
      colorValue: _selectedColorValue,
      botCount: _botCount,
      difficulty: _difficulty,
      rolePreference: _rolePreference,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HorrorColors.pitchBlack,
      resizeToAvoidBottomInset: true,
      body: HomeBackdrop(
        darkenOpacity: 0.56,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            child: Column(
              children: [
                _buildHeader(),
                const SizedBox(height: 14),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: _showBotSetup
                        ? _buildBotSetupView()
                        : _buildModeCardsView(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        HorrorButton(
          label: 'BACK',
          icon: Icons.arrow_back,
          compact: true,
          primaryColor: HorrorColors.darkSlate,
          accentColor: HorrorColors.slateBorder,
          onPressed: () {
            if (_showBotSetup) {
              setState(() => _showBotSetup = false);
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Row(
            children: [
              const Text(
                "I'm here",
                style: TextStyle(
                  fontFamily: HorrorPalette.displayFont,
                  fontSize: 32,
                  letterSpacing: 2.2,
                  color: HorrorColors.glowingEmber,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  _showBotSetup ? '•  BOT MATCH SETUP' : '•  SELECT GAME MODE',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 12,
                    letterSpacing: 1.5,
                    color: HorrorColors.flashlightAmber,
                  ),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Settings',
          onPressed: () => showAudioSettingsModal(context),
          icon: const Icon(
            Icons.settings,
            color: HorrorColors.flashlightAmber,
          ),
        ),
      ],
    );
  }

  Widget _buildModeCardsView() {
    return Center(
      key: const ValueKey('mode_cards'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 220
                      ? constraints.maxHeight - 8
                      : 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: _ModeChoiceCard(
                        title: 'OFFLINE VS BOTS',
                        subtitle: 'SINGLE-PLAYER AI SURVIVAL',
                        description:
                            'Enter the mansion solo against smart A* pathfinding bots. Choose bot count, difficulty, and your preferred role.',
                        icon: Icons.smart_toy_outlined,
                        primaryColor: HorrorColors.bloodCrimson,
                        accentColor: HorrorColors.glowingEmber,
                        onTap: () {
                          FeedbackService.instance.playClick();
                          FeedbackService.instance.vibrateShort();
                          setState(() => _showBotSetup = true);
                        },
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: _ModeChoiceCard(
                        title: 'LOCAL MULTIPLAYER',
                        subtitle: 'WI-FI / HOTSPOT HOST & JOIN',
                        description:
                            'Play with friends on the same Wi-Fi or Mobile Hotspot with zero internet required.',
                        icon: Icons.wifi_tethering,
                        primaryColor: HorrorColors.darkSlate,
                        accentColor: HorrorColors.flashlightAmber,
                        onTap: _openLocalMultiplayer,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBotSetupView() {
    return Center(
      key: const ValueKey('bot_setup'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: HorrorPanel(
          borderColor: HorrorColors.bloodCrimson.withValues(alpha: 0.8),
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left: Profile
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'YOUR CALLSIGN',
                        style: TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 12,
                          color: HorrorColors.flashlightAmber,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameController,
                        maxLength: 16,
                        style: const TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 15,
                          color: HorrorColors.boneWhite,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Enter your name...',
                          counterText: '',
                          prefixIcon: Padding(
                            padding: const EdgeInsets.all(10),
                            child: PlayerAvatarBadge(
                              colorValue: _selectedColorValue,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'SOUL COLOR',
                        style: TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 12,
                          color: HorrorColors.flashlightAmber,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: HorrorPalette.characterColors.map((option) {
                          final selected =
                              option.colorValue == _selectedColorValue;
                          return GestureDetector(
                            onTap: () {
                              FeedbackService.instance.playClick();
                              setState(
                                () => _selectedColorValue = option.colorValue,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? option.color.withValues(alpha: 0.24)
                                    : HorrorColors.pitchBlack
                                        .withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: selected
                                      ? option.color
                                      : HorrorColors.slateBorder,
                                  width: selected ? 2.0 : 1.2,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: option.color,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    option.name,
                                    style: const TextStyle(
                                      fontFamily: HorrorPalette.hudFont,
                                      fontSize: 11,
                                      color: HorrorColors.boneWhite,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                // Right: Bot Options & Start Hunt
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'BOT COUNT (3–5)',
                        style: TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 12,
                          color: HorrorColors.flashlightAmber,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [3, 4, 5].map((count) {
                          final selected = _botCount == count;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: count == 5 ? 0 : 8,
                              ),
                              child: _OptionChip(
                                label: '$count BOTS',
                                selected: selected,
                                accent: HorrorColors.flashlightAmber,
                                onTap: () {
                                  FeedbackService.instance.playClick();
                                  setState(() => _botCount = count);
                                },
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'DIFFICULTY',
                        style: TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 12,
                          color: HorrorColors.flashlightAmber,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: BotDifficulty.values.map((diff) {
                          final selected = _difficulty == diff;
                          final accent = diff == BotDifficulty.nightmare
                              ? HorrorColors.glowingEmber
                              : HorrorColors.flashlightAmber;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: diff == BotDifficulty.nightmare ? 0 : 8,
                              ),
                              child: _OptionChip(
                                label: diff.name.toUpperCase(),
                                selected: selected,
                                accent: accent,
                                onTap: () {
                                  FeedbackService.instance.playClick();
                                  setState(() => _difficulty = diff);
                                },
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'ROLE PREFERENCE',
                        style: TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 12,
                          color: HorrorColors.flashlightAmber,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: BotRolePreference.values.map((role) {
                          final selected = _rolePreference == role;
                          final accent = role == BotRolePreference.monster
                              ? HorrorColors.glowingEmber
                              : HorrorColors.flashlightAmber;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right:
                                    role == BotRolePreference.monster ? 0 : 8,
                              ),
                              child: _OptionChip(
                                label: role.name.toUpperCase(),
                                selected: selected,
                                accent: accent,
                                onTap: () {
                                  FeedbackService.instance.playClick();
                                  setState(() => _rolePreference = role);
                                },
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      HorrorButton(
                        label: 'START HUNT',
                        icon: Icons.play_arrow_rounded,
                        primaryColor: HorrorColors.bloodCrimson,
                        accentColor: HorrorColors.glowingEmber,
                        onPressed: _startBotHunt,
                      ),
                    ],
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

class _ModeChoiceCard extends StatelessWidget {
  const _ModeChoiceCard({
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.primaryColor,
    required this.accentColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final Color primaryColor;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                primaryColor.withValues(alpha: 0.92),
                HorrorColors.pitchBlack.withValues(alpha: 0.92),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accentColor, width: 2.0),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: 0.25),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: accentColor, size: 42),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: HorrorPalette.displayFont,
                  fontSize: 30,
                  letterSpacing: 2.0,
                  color: HorrorColors.boneWhite,
                  shadows: [
                    Shadow(color: accentColor, blurRadius: 10),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 11,
                  letterSpacing: 1.4,
                  color: accentColor,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 12,
                  height: 1.35,
                  color: HorrorColors.ashGrey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.25)
              : HorrorColors.pitchBlack.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? accent : HorrorColors.slateBorder,
            width: selected ? 1.8 : 1.2,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: HorrorPalette.hudFont,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: selected ? HorrorColors.boneWhite : HorrorColors.ashGrey,
          ),
        ),
      ),
    );
  }
}
