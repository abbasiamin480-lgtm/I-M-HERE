import 'package:material_ui/material_ui.dart';

import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import '../network/network_controller.dart';
import '../widgets/creepy_background.dart';
import '../widgets/horror_widgets.dart';
import 'join_screen.dart';
import 'lobby_screen.dart';
import '../widgets/settings_modal.dart';

class TitleScreen extends StatefulWidget {
  const TitleScreen({
    super.key,
    required this.controller,
  });

  final NetworkController controller;

  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends State<TitleScreen>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _nameController;
  late final AnimationController _pulseController;
  late int _selectedColorValue;
  bool _isHosting = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.controller.localPlayerName,
    );
    _selectedColorValue = widget.controller.localColorValue;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _onHostPressed() async {
    if (_isHosting) return;
    setState(() => _isHosting = true);

    final ok = await widget.controller.hostGame(
      playerName: _nameController.text,
      colorValue: _selectedColorValue,
    );

    if (!mounted) return;
    setState(() => _isHosting = false);

    if (ok) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/lobby'),
          builder: (_) => LobbyScreen(controller: widget.controller),
        ),
      );
    }
  }

  void _onJoinPressed() {
    widget.controller.updateProfile(
      name: _nameController.text,
      colorValue: _selectedColorValue,
    );
    widget.controller.clearError();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => JoinScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: CreepyBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final error = widget.controller.errorMessage;
              return LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 28,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 6,
                            child: _buildTitleAndSetupColumn(),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 5,
                            child: _buildActionsColumn(error),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTitleAndSetupColumn() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (Navigator.of(context).canPop())
              HorrorButton(
                label: 'BACK',
                icon: Icons.arrow_back,
                compact: true,
                primaryColor: HorrorColors.darkSlate,
                accentColor: HorrorColors.slateBorder,
                onPressed: () => Navigator.of(context).pop(),
              )
            else
              const SizedBox.shrink(),
            IconButton(
              tooltip: 'Settings',
              onPressed: () => showAudioSettingsModal(context),
              icon: const Icon(
                Icons.settings,
                color: HorrorColors.flashlightAmber,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AnimatedBuilder(
          animation: _pulseController,
          builder: (context, _) {
            final glow = 8.0 + 10.0 * _pulseController.value;
            return Text(
              "I'm here",
              style: TextStyle(
                fontFamily: HorrorPalette.displayFont,
                fontSize: 48,
                height: 1.0,
                letterSpacing: 2.5,
                color: HorrorColors.glowingEmber,
                shadows: [
                  Shadow(
                    color: HorrorColors.bloodCrimson,
                    blurRadius: glow,
                  ),
                  const Shadow(
                    color: Colors.black,
                    offset: Offset(3, 3),
                    blurRadius: 6,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        const Text(
          'OFFLINE WI-FI / HOTSPOT SURVIVAL HORROR',
          style: TextStyle(
            fontFamily: HorrorPalette.hudFont,
            fontSize: 12,
            letterSpacing: 1.6,
            color: HorrorColors.flashlightAmber,
          ),
        ),
        const SizedBox(height: 14),
        HorrorPanel(
          borderColor: HorrorColors.slateBorder,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SURVIVOR CALLSIGN',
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
                  fontSize: 16,
                  color: HorrorColors.boneWhite,
                ),
                decoration: InputDecoration(
                  hintText: 'Enter your name...',
                  counterText: '',
                  prefixIcon: Padding(
                    padding: const EdgeInsets.all(10),
                    child: PlayerAvatarBadge(
                      colorValue: _selectedColorValue,
                      size: 24,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'FLASHLIGHT / SOUL COLOR',
                style: TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 12,
                  color: HorrorColors.flashlightAmber,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: HorrorPalette.characterColors.map((option) {
                  final selected = option.colorValue == _selectedColorValue;
                  return GestureDetector(
                    onTap: () {
                      FeedbackService.instance.playClick();
                      FeedbackService.instance.vibrateShort();
                      setState(() => _selectedColorValue = option.colorValue);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? option.color.withValues(alpha: 0.24)
                            : HorrorColors.pitchBlack.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(20),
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
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: option.color,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            option.name,
                            style: TextStyle(
                              fontFamily: HorrorPalette.hudFont,
                              fontSize: 12,
                              color: selected
                                  ? HorrorColors.boneWhite
                                  : HorrorColors.ashGrey,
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
      ],
    );
  }

  Widget _buildActionsColumn(String? error) {
    return HorrorPanel(
      borderColor: HorrorColors.bloodCrimson.withValues(alpha: 0.7),
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: const [
              Icon(
                Icons.wifi_tethering,
                color: HorrorColors.flashlightAmber,
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '100% OFFLINE LOCAL MULTIPLAYER',
                  style: TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 12,
                    color: HorrorColors.flashlightAmber,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Connect phones to the same Wi-Fi or turn on a Mobile Hotspot. No internet required.',
            style: TextStyle(
              fontFamily: HorrorPalette.hudFont,
              fontSize: 12,
              color: HorrorColors.ashGrey,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          HorrorButton(
            label: 'HOST GAME',
            icon: Icons.sensors,
            primaryColor: HorrorColors.bloodCrimson,
            accentColor: HorrorColors.glowingEmber,
            isLoading: _isHosting,
            onPressed: _onHostPressed,
          ),
          const SizedBox(height: 12),
          HorrorButton(
            label: 'JOIN GAME',
            icon: Icons.radar,
            primaryColor: HorrorColors.darkSlate,
            accentColor: HorrorColors.flashlightAmber,
            textColor: HorrorColors.flashlightAmber,
            onPressed: _onJoinPressed,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: HorrorColors.bloodCrimson.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: HorrorColors.glowingEmber),
              ),
              child: Text(
                error,
                style: const TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 12,
                  color: HorrorColors.boneWhite,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
