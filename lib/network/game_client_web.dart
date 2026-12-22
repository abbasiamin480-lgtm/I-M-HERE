import 'package:flutter/foundation.dart';

import '../models/discovered_room.dart';
import '../models/map_objects.dart';
import '../models/player_info.dart';
import 'network_protocol.dart';

class GameClient {
  GameClient({
    required this.onRoomsChanged,
    required this.onConnectedToLobby,
    required this.onStateChanged,
    required this.onGameStarted,
    required this.onReturnedToLobby,
    required this.onError,
    required this.onDisconnected,
  });

  final VoidCallback onRoomsChanged;
  final VoidCallback onConnectedToLobby;
  final VoidCallback onStateChanged;
  final VoidCallback onGameStarted;
  final VoidCallback onReturnedToLobby;
  final ValueChanged<String> onError;
  final VoidCallback onDisconnected;

  List<DiscoveredRoom> get rooms => const [];
  List<PlayerInfo> get players => const [];
  List<FuseBoxState> get fuseBoxes => const [];
  List<ClosetState> get closets => const [];
  List<SlamDoorState> get slamDoors => const [];
  String get playerId => '';
  String get connectedHostIp => '';
  double get remainingSeconds => NetworkProtocol.roamDurationSeconds;
  String get gamePhase => NetworkProtocol.phaseLobby;
  String get winner => '';
  bool get isConnected => false;

  Future<void> startDiscovery() async {}

  Future<void> stopDiscovery() async {}

  Future<void> connect({
    required String hostIp,
    required String playerName,
    required int colorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    onError(
      'LAN Joining requires Android or Desktop. Use Offline vs Bots on Web.',
    );
  }

  void sendInput({
    required double dx,
    required double dy,
    required double angle,
    required bool flashlightOn,
    required bool isSprinting,
    bool isRescuing = false,
    bool isRepairing = false,
    bool interactTriggered = false,
    bool lungeTriggered = false,
    bool bloodSenseTriggered = false,
  }) {}

  Future<void> disconnect({bool silent = false}) async {}
}
