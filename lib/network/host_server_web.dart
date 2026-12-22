import 'package:flutter/foundation.dart';

import '../models/map_objects.dart';
import '../models/player_info.dart';
import 'network_protocol.dart';

class HostServer {
  HostServer({
    required this.onStateChanged,
    required this.onGameStarted,
    required this.onReturnedToLobby,
  });

  final VoidCallback onStateChanged;
  final VoidCallback onGameStarted;
  final VoidCallback onReturnedToLobby;

  List<PlayerInfo> get players => const [];
  List<FuseBoxState> get fuseBoxes => const [];
  List<ClosetState> get closets => const [];
  List<SlamDoorState> get slamDoors => const [];
  String get hostPlayerId => '';
  String get primaryIp => '127.0.0.1';
  List<String> get allIps => const ['127.0.0.1'];
  int get boundPort => NetworkProtocol.webSocketPort;
  bool get inGame => false;
  double get remainingSeconds => NetworkProtocol.roamDurationSeconds;
  String get gamePhase => NetworkProtocol.phaseLobby;
  String get winner => '';

  Future<void> start({
    required String hostName,
    required int hostColorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    throw UnsupportedError(
      'LAN Hosting requires Android or Desktop. Use Offline vs Bots on Web.',
    );
  }

  Future<void> refreshNetworkAddresses() async {}

  void updateHostInput({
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

  bool startGame({
    double? roamSeconds,
    double? freezeSeconds,
    double? revealSeconds,
    double? huntSeconds,
    double? cageFirstSeconds,
    double? cageRepeatSeconds,
    double? rescueDurationSeconds,
    double? fuseRepairSeconds,
    double? doorSmashSeconds,
  }) =>
      false;

  @visibleForTesting
  void setPlayerPositionForTest(String playerId, double x, double y) {}

  void returnToLobby() {}

  Future<void> stop() async {}
}
