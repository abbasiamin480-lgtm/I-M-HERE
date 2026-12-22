import 'package:material_ui/material_ui.dart';

import '../core/theme/horror_theme.dart';
import '../models/discovered_room.dart';
import '../network/local_ip_helper.dart';
import '../network/network_controller.dart';
import '../widgets/creepy_background.dart';
import '../widgets/horror_widgets.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({
    super.key,
    required this.controller,
  });

  final NetworkController controller;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final TextEditingController _ipController = TextEditingController(
    text: '192.168.43.1',
  );
  String? _validationError;

  @override
  void initState() {
    super.initState();
    widget.controller.startDiscovery();
  }

  @override
  void dispose() {
    widget.controller.stopDiscovery();
    _ipController.dispose();
    super.dispose();
  }

  Future<void> _connectToIp(String ip) async {
    final trimmed = ip.trim();
    if (!LocalIpHelper.isValidIpv4(trimmed)) {
      setState(() {
        _validationError = 'Enter a valid IPv4 address (e.g. 192.168.43.1).';
      });
      return;
    }

    setState(() => _validationError = null);
    await widget.controller.joinRoom(
      hostIp: trimmed,
      playerName: widget.controller.localPlayerName,
      colorValue: widget.controller.localColorValue,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: CreepyBackground(
        intensity: 0.85,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final rooms = widget.controller.discoveredRooms;
              final isConnecting =
                  widget.controller.status == SessionStatus.connecting;
              final error = _validationError ?? widget.controller.errorMessage;

              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    _buildHeader(context),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            flex: 6,
                            child: _buildDiscoveredRoomsPanel(
                              rooms,
                              isConnecting,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 5,
                            child: _buildManualConnectPanel(
                              isConnecting,
                              error,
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
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        HorrorButton(
          label: 'BACK',
          icon: Icons.arrow_back,
          compact: true,
          primaryColor: HorrorColors.darkSlate,
          accentColor: HorrorColors.slateBorder,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Text(
            'SCANNING LOCAL SIGNALS',
            style: TextStyle(
              fontFamily: HorrorPalette.displayFont,
              fontSize: 30,
              letterSpacing: 2.0,
              color: HorrorColors.flashlightAmber,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: HorrorColors.darkSlate,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: HorrorColors.slateBorder),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.podcasts,
                color: HorrorColors.glowingEmber,
                size: 16,
              ),
              SizedBox(width: 6),
              Text(
                'UDP :45454',
                style: TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 12,
                  color: HorrorColors.boneWhite,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDiscoveredRoomsPanel(
    List<DiscoveredRoom> rooms,
    bool isConnecting,
  ) {
    return HorrorPanel(
      borderColor: HorrorColors.slateBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.radar,
                color: HorrorColors.flashlightAmber,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'AUTO-DISCOVERED ROOMS',
                  style: TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: HorrorColors.flashlightAmber,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => widget.controller.startDiscovery(),
                icon: const Icon(
                  Icons.refresh,
                  size: 16,
                  color: HorrorColors.boneWhite,
                ),
                label: const Text(
                  'RESCAN',
                  style: TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 12,
                    color: HorrorColors.boneWhite,
                  ),
                ),
              ),
            ],
          ),
          const Divider(color: HorrorColors.slateBorder, height: 14),
          Expanded(
            child: rooms.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: HorrorColors.flashlightAmber,
                          ),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Listening for nearby hosts on Wi-Fi / Hotspot...',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: HorrorPalette.hudFont,
                            fontSize: 13,
                            color: HorrorColors.ashGrey,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'If your Hotspot blocks UDP broadcast, use Manual IP Connect.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: HorrorPalette.hudFont,
                            fontSize: 11,
                            color: HorrorColors.ashGrey,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: rooms.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final room = rooms[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: isConnecting
                            ? null
                            : () => _connectToIp(room.hostIp),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color:
                                HorrorColors.pitchBlack.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: HorrorColors.flashlightAmber
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.meeting_room,
                                color: HorrorColors.glowingEmber,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      room.roomName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: HorrorPalette.hudFont,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: HorrorColors.boneWhite,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Host: ${room.hostName}  •  ${room.hostIp}:${room.port}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: HorrorPalette.hudFont,
                                        fontSize: 11,
                                        color: HorrorColors.ashGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: HorrorColors.bloodCrimson
                                      .withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: HorrorColors.glowingEmber,
                                  ),
                                ),
                                child: Text(
                                  '${room.playerCount}/${room.maxPlayers}',
                                  style: const TextStyle(
                                    fontFamily: HorrorPalette.hudFont,
                                    fontSize: 12,
                                    color: HorrorColors.boneWhite,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualConnectPanel(bool isConnecting, String? error) {
    return HorrorPanel(
      borderColor: HorrorColors.bloodCrimson.withValues(alpha: 0.7),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.lan,
                  color: HorrorColors.glowingEmber,
                  size: 18,
                ),
                SizedBox(width: 8),
                Text(
                  'MANUAL IP CONNECT',
                  style: TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: HorrorColors.flashlightAmber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Android Hotspot fallback: type the IPv4 shown on the Host Lobby screen (port 8080).',
              style: TextStyle(
                fontFamily: HorrorPalette.hudFont,
                fontSize: 12,
                color: HorrorColors.ashGrey,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ipController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(
                fontFamily: HorrorPalette.hudFont,
                fontSize: 16,
                color: HorrorColors.flashlightAmber,
              ),
              decoration: const InputDecoration(
                labelText: 'Host IPv4 Address',
                hintText: '192.168.43.1',
                prefixIcon: Icon(
                  Icons.router,
                  color: HorrorColors.flashlightAmber,
                ),
              ),
            ),
            const SizedBox(height: 14),
            HorrorButton(
              label: isConnecting ? 'CONNECTING...' : 'CONNECT TO IP',
              icon: Icons.login,
              isLoading: isConnecting,
              onPressed:
                  isConnecting ? null : () => _connectToIp(_ipController.text),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: HorrorColors.bloodCrimson.withValues(alpha: 0.28),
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
      ),
    );
  }
}
