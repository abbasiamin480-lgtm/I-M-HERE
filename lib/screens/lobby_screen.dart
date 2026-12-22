import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import '../network/network_controller.dart';
import '../network/network_protocol.dart';
import '../widgets/creepy_background.dart';
import '../widgets/horror_widgets.dart';
import '../widgets/settings_modal.dart';

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({
    super.key,
    required this.controller,
  });

  final NetworkController controller;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  NetworkController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    FeedbackService.instance.startLobbyDrone();
  }

  @override
  void dispose() {
    FeedbackService.instance.stopLobbyDrone();
    super.dispose();
  }

  Future<void> _copyIp(BuildContext context, String ip) async {
    await Clipboard.setData(ClipboardData(text: ip));
    FeedbackService.instance.playClick();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: HorrorColors.darkSlate,
        content: Text(
          'Copied Host IP: $ip',
          style: const TextStyle(
            fontFamily: HorrorPalette.hudFont,
            color: HorrorColors.flashlightAmber,
          ),
        ),
      ),
    );
  }

  Future<void> _leaveLobby(BuildContext context) async {
    await controller.leaveSession();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _leaveLobby(context);
        }
      },
      child: Scaffold(
        body: CreepyBackground(
          intensity: 0.9,
          child: SafeArea(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final players = controller.players;
                final isHost = controller.isHost;
                final canStart = controller.canStartGame;

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      _buildHeader(context, isHost, players.length),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              flex: 6,
                              child: _buildPlayersPanel(players),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 5,
                              child: _buildHostInfoAndControls(
                                context,
                                isHost: isHost,
                                canStart: canStart,
                                playerCount: players.length,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isHost, int playerCount) {
    return Row(
      children: [
        HorrorButton(
          label: 'LEAVE',
          icon: Icons.exit_to_app,
          compact: true,
          primaryColor: HorrorColors.darkSlate,
          accentColor: HorrorColors.glowingEmber,
          onPressed: () => _leaveLobby(context),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Text(
            "I'm here  •  LOBBY",
            style: TextStyle(
              fontFamily: HorrorPalette.displayFont,
              fontSize: 30,
              letterSpacing: 2.0,
              color: HorrorColors.glowingEmber,
            ),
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
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: HorrorColors.darkSlate,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isHost
                  ? HorrorColors.glowingEmber
                  : HorrorColors.flashlightAmber,
            ),
          ),
          child: Text(
            isHost
                ? 'HOSTING  •  $playerCount/${NetworkProtocol.maxPlayers}'
                : 'CONNECTED  •  $playerCount/${NetworkProtocol.maxPlayers}',
            style: const TextStyle(
              fontFamily: HorrorPalette.hudFont,
              fontSize: 12,
              color: HorrorColors.boneWhite,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayersPanel(List<dynamic> players) {
    final typedPlayers = controller.players;
    return HorrorPanel(
      borderColor: HorrorColors.slateBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.groups,
                color: HorrorColors.flashlightAmber,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                'CONNECTED SURVIVORS (${typedPlayers.length}/${NetworkProtocol.maxPlayers})',
                style: const TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: HorrorColors.flashlightAmber,
                ),
              ),
            ],
          ),
          const Divider(color: HorrorColors.slateBorder, height: 14),
          Expanded(
            child: typedPlayers.isEmpty
                ? const Center(
                    child: Text(
                      'Syncing lobby roster...',
                      style: TextStyle(
                        fontFamily: HorrorPalette.hudFont,
                        color: HorrorColors.ashGrey,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: typedPlayers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final player = typedPlayers[index];
                      return PlayerRowCard(
                        player: player,
                        isLocalPlayer: player.id == controller.localPlayerId,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHostInfoAndControls(
    BuildContext context, {
    required bool isHost,
    required bool canStart,
    required int playerCount,
  }) {
    final hostIp = controller.hostIp;
    final allIps = controller.allHostIps;

    return HorrorPanel(
      borderColor: HorrorColors.bloodCrimson.withValues(alpha: 0.75),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.wifi,
                color: HorrorColors.flashlightAmber,
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'LOCAL ROOM ADDRESS',
                  style: TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: HorrorColors.flashlightAmber,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: HorrorColors.pitchBlack,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: HorrorColors.flashlightAmber.withValues(alpha: 0.75),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        hostIp,
                        style: const TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          color: HorrorColors.flashlightAmber,
                        ),
                      ),
                      Text(
                        'WS :${NetworkProtocol.webSocketPort}  |  UDP :${NetworkProtocol.udpDiscoveryPort}',
                        style: const TextStyle(
                          fontFamily: HorrorPalette.hudFont,
                          fontSize: 11,
                          color: HorrorColors.ashGrey,
                        ),
                      ),
                      if (isHost && allIps.length > 1)
                        Text(
                          'Alt IPs: ${allIps.skip(1).join(', ')}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: HorrorPalette.hudFont,
                            fontSize: 10,
                            color: HorrorColors.ashGrey,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy IP',
                  onPressed: () => _copyIp(context, hostIp),
                  icon: const Icon(
                    Icons.copy,
                    color: HorrorColors.flashlightAmber,
                  ),
                ),
                if (isHost)
                  IconButton(
                    tooltip: 'Refresh Local IP',
                    onPressed: () => controller.refreshHostIp(),
                    icon: const Icon(
                      Icons.refresh,
                      color: HorrorColors.boneWhite,
                    ),
                  ),
              ],
            ),
          ),
          const Spacer(),
          if (isHost) ...[
            Text(
              canStart
                  ? 'All systems ready. One player will become THE HUNTER.'
                  : 'Waiting for at least ${NetworkProtocol.minPlayersToStart} players ($playerCount/${NetworkProtocol.minPlayersToStart})...',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: HorrorPalette.hudFont,
                fontSize: 12,
                color: canStart
                    ? HorrorColors.flashlightAmber
                    : HorrorColors.ashGrey,
              ),
            ),
            const SizedBox(height: 10),
            HorrorButton(
              label: 'START GAME',
              icon: Icons.play_arrow,
              primaryColor: HorrorColors.bloodCrimson,
              accentColor: HorrorColors.glowingEmber,
              onPressed: canStart
                  ? () {
                      FeedbackService.instance.stopLobbyDrone();
                      FeedbackService.instance.playMonsterRoar();
                      FeedbackService.instance.vibrateWarning();
                      controller.startGame();
                    }
                  : null,
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: HorrorColors.pitchBlack.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: HorrorColors.slateBorder),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: HorrorColors.flashlightAmber,
                    ),
                  ),
                  SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'WAITING FOR HOST TO START...',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: HorrorPalette.hudFont,
                        fontSize: 13,
                        color: HorrorColors.flashlightAmber,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
