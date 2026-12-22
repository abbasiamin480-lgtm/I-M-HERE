import 'package:flutter/foundation.dart';

import '../core/theme/horror_theme.dart';
import '../game/mansion_layout.dart';
import '../models/discovered_room.dart';
import '../models/map_objects.dart';
import '../models/player_info.dart';
import 'game_client.dart';
import 'host_server.dart';
import 'network_protocol.dart';

enum SessionStatus {
  idle,
  hosting,
  connecting,
  inLobby,
  inGame,
}

class NetworkController extends ChangeNotifier {
  NetworkController() {
    _hostServer = HostServer(
      onStateChanged: _notifySafe,
      onGameStarted: () {
        if (_disposed) return;
        _status = SessionStatus.inGame;
        onNavigateToGame?.call();
        _notifySafe();
      },
      onReturnedToLobby: () {
        if (_disposed) return;
        _status = SessionStatus.inLobby;
        onReturnedToLobby?.call();
        _notifySafe();
      },
    );

    _gameClient = GameClient(
      onRoomsChanged: _notifySafe,
      onConnectedToLobby: () {
        if (_disposed) return;
        _status = SessionStatus.inLobby;
        _errorMessage = null;
        onNavigateToLobby?.call();
        _notifySafe();
      },
      onStateChanged: _notifySafe,
      onGameStarted: () {
        if (_disposed) return;
        _status = SessionStatus.inGame;
        onNavigateToGame?.call();
        _notifySafe();
      },
      onReturnedToLobby: () {
        if (_disposed) return;
        _status = SessionStatus.inLobby;
        onReturnedToLobby?.call();
        _notifySafe();
      },
      onError: (msg) {
        if (_disposed) return;
        _status = SessionStatus.idle;
        _errorMessage = msg;
        _notifySafe();
      },
      onDisconnected: () {
        if (_disposed) return;
        _status = SessionStatus.idle;
        _errorMessage = 'Disconnected from host.';
        onDisconnectedFromMatch?.call();
        _notifySafe();
      },
    );
  }

  bool _disposed = false;

  void _notifySafe() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  late final HostServer _hostServer;
  late final GameClient _gameClient;

  VoidCallback? onNavigateToLobby;
  VoidCallback? onNavigateToGame;
  VoidCallback? onReturnedToLobby;
  VoidCallback? onDisconnectedFromMatch;

  SessionStatus _status = SessionStatus.idle;
  bool _isHost = false;
  String _localPlayerName = 'Survivor 1';
  int _localColorValue = HorrorPalette.characterColors.first.colorValue;
  String? _errorMessage;

  SessionStatus get status => _status;
  bool get isHost => _isHost;
  String get localPlayerName => _localPlayerName;
  int get localColorValue => _localColorValue;
  String? get errorMessage => _errorMessage;

  String get localPlayerId =>
      _isHost ? _hostServer.hostPlayerId : _gameClient.playerId;

  String get hostIp =>
      _isHost ? _hostServer.primaryIp : _gameClient.connectedHostIp;

  int get hostPort =>
      _isHost ? _hostServer.boundPort : NetworkProtocol.webSocketPort;

  List<String> get allHostIps =>
      _isHost ? _hostServer.allIps : [_gameClient.connectedHostIp];

  List<DiscoveredRoom> get discoveredRooms => _gameClient.rooms;

  List<PlayerInfo> get players =>
      _isHost ? _hostServer.players : _gameClient.players;

  List<FuseBoxState> get fuseBoxes =>
      _isHost ? _hostServer.fuseBoxes : _gameClient.fuseBoxes;

  List<ClosetState> get closets =>
      _isHost ? _hostServer.closets : _gameClient.closets;

  List<SlamDoorState> get slamDoors =>
      _isHost ? _hostServer.slamDoors : _gameClient.slamDoors;

  int get repairedFuseCount =>
      fuseBoxes.where((b) => b.isRepaired).length;

  bool get canStartGame =>
      _isHost && players.length >= NetworkProtocol.minPlayersToStart;

  double get remainingSeconds =>
      _isHost ? _hostServer.remainingSeconds : _gameClient.remainingSeconds;

  String get gamePhase =>
      _isHost ? _hostServer.gamePhase : _gameClient.gamePhase;

  String get winner => _isHost ? _hostServer.winner : _gameClient.winner;

  String? _spectatedPlayerId;

  PlayerInfo? get localPlayer {
    final id = localPlayerId;
    for (final p in players) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Anti-cheat: only living Survivors may ever be spectated (never the Monster).
  List<PlayerInfo> get spectatableSurvivors => players
      .where((p) => !p.isHunter && p.isAlive)
      .toList(growable: false);

  bool get isSpectating {
    final local = localPlayer;
    return local != null &&
        !local.isHunter &&
        !local.isAlive &&
        gamePhase != NetworkProtocol.phaseLobby &&
        gamePhase != NetworkProtocol.phaseEnded;
  }

  PlayerInfo? get spectatedPlayer {
    final targets = spectatableSurvivors;
    if (targets.isEmpty) return null;
    for (final t in targets) {
      if (t.id == _spectatedPlayerId) return t;
    }
    _spectatedPlayerId = targets.first.id;
    return targets.first;
  }

  /// Camera & Fog of War target: local player when alive, or strictly a living
  /// Survivor when spectating (prevents seeing Monster view or un-fogged map).
  PlayerInfo? get cameraTargetPlayer {
    final local = localPlayer;
    if (local == null) return null;
    if (!local.isAlive && !local.isHunter) {
      return spectatedPlayer;
    }
    return local;
  }

  void cycleSpectator(int delta) {
    final targets = spectatableSurvivors;
    if (targets.isEmpty) return;
    final currentIndex =
        targets.indexWhere((t) => t.id == _spectatedPlayerId);
    final baseIndex = currentIndex < 0 ? 0 : currentIndex;
    final nextIndex = (baseIndex + delta) % targets.length;
    _spectatedPlayerId =
        targets[nextIndex < 0 ? nextIndex + targets.length : nextIndex].id;
    _notifySafe();
  }

  List<PlayerInfo> get cagedTeammates => players
      .where((p) => !p.isHunter && p.isAlive && p.isCaged)
      .toList(growable: false);

  PlayerInfo? get nearbyCagedTeammate {
    final local = localPlayer;
    if (local == null || local.isHunter || !local.isAlive || local.isCaged) {
      return null;
    }
    PlayerInfo? closest;
    var bestDistSq = MansionLayout.rescueRange * MansionLayout.rescueRange;
    for (final caged in cagedTeammates) {
      if (caged.id == local.id) continue;
      final dx = caged.x - local.x;
      final dy = caged.y - local.y;
      final dSq = dx * dx + dy * dy;
      if (dSq <= bestDistSq) {
        bestDistSq = dSq;
        closest = caged;
      }
    }
    return closest;
  }

  FuseBoxState? get nearbyUnrepairedFuseBox {
    final local = localPlayer;
    if (local == null ||
        local.isHunter ||
        !local.isAlive ||
        local.isCaged ||
        local.isHiding) {
      return null;
    }
    FuseBoxState? closest;
    var bestDistSq =
        MansionLayout.fuseInteractRange * MansionLayout.fuseInteractRange;
    for (final box in fuseBoxes) {
      if (box.isRepaired) continue;
      final dx = box.x - local.x;
      final dy = box.y - local.y;
      final dSq = dx * dx + dy * dy;
      if (dSq <= bestDistSq) {
        bestDistSq = dSq;
        closest = box;
      }
    }
    return closest;
  }

  ClosetState? get nearbyCloset {
    final local = localPlayer;
    if (local == null || !local.isAlive || local.isCaged) return null;
    if (local.isHiding) {
      for (final c in closets) {
        if (c.id == local.hidingClosetId || c.occupantId == local.id) {
          return c;
        }
      }
    }
    ClosetState? closest;
    var bestDistSq =
        MansionLayout.closetInteractRange * MansionLayout.closetInteractRange;
    for (final c in closets) {
      if (!local.isHunter && c.isOccupied) continue;
      final dx = c.x - local.x;
      final dy = c.y - local.y;
      final dSq = dx * dx + dy * dy;
      if (dSq <= bestDistSq) {
        bestDistSq = dSq;
        closest = c;
      }
    }
    return closest;
  }

  SlamDoorState? get nearbySlamDoor {
    final local = localPlayer;
    if (local == null ||
        local.isHunter ||
        !local.isAlive ||
        local.isCaged ||
        local.isHiding) {
      return null;
    }
    SlamDoorState? closest;
    var bestDistSq =
        MansionLayout.doorInteractRange * MansionLayout.doorInteractRange;
    for (final door in slamDoors) {
      final dx = door.center.dx - local.x;
      final dy = door.center.dy - local.y;
      final dSq = dx * dx + dy * dy;
      if (dSq <= bestDistSq) {
        bestDistSq = dSq;
        closest = door;
      }
    }
    return closest;
  }

  void updateProfile({required String name, required int colorValue}) {
    _localPlayerName = name.trim().isEmpty ? 'Survivor' : name.trim();
    _localColorValue = colorValue;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  Future<bool> hostGame({
    required String playerName,
    required int colorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    updateProfile(name: playerName, colorValue: colorValue);
    _errorMessage = null;
    _isHost = true;

    try {
      await _gameClient.stopDiscovery();
      await _gameClient.disconnect(silent: true);
      await _hostServer.start(
        hostName: _localPlayerName,
        hostColorValue: _localColorValue,
        port: port,
      );
      _status = SessionStatus.inLobby;
      notifyListeners();
      return true;
    } catch (e) {
      _isHost = false;
      _status = SessionStatus.idle;
      _errorMessage = 'Failed to host game on port 8080: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshHostIp() async {
    if (_isHost) {
      await _hostServer.refreshNetworkAddresses();
    }
  }

  Future<void> startDiscovery() async {
    _errorMessage = null;
    await _gameClient.startDiscovery();
  }

  Future<void> stopDiscovery() async {
    await _gameClient.stopDiscovery();
  }

  Future<void> joinRoom({
    required String hostIp,
    required String playerName,
    required int colorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    updateProfile(name: playerName, colorValue: colorValue);
    _isHost = false;
    _errorMessage = null;
    _status = SessionStatus.connecting;
    notifyListeners();

    await _gameClient.connect(
      hostIp: hostIp,
      port: port,
      playerName: _localPlayerName,
      colorValue: _localColorValue,
    );
  }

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
  }) {
    if (!_isHost) return false;
    _spectatedPlayerId = null;
    return _hostServer.startGame(
      roamSeconds: roamSeconds,
      freezeSeconds: freezeSeconds,
      revealSeconds: revealSeconds,
      huntSeconds: huntSeconds,
      cageFirstSeconds: cageFirstSeconds,
      cageRepeatSeconds: cageRepeatSeconds,
      rescueDurationSeconds: rescueDurationSeconds,
      fuseRepairSeconds: fuseRepairSeconds,
      doorSmashSeconds: doorSmashSeconds,
    );
  }

  void sendPlayerInput({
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
  }) {
    if (_isHost) {
      _hostServer.updateHostInput(
        dx: dx,
        dy: dy,
        angle: angle,
        flashlightOn: flashlightOn,
        isSprinting: isSprinting,
        isRescuing: isRescuing,
        isRepairing: isRepairing,
        interactTriggered: interactTriggered,
        lungeTriggered: lungeTriggered,
        bloodSenseTriggered: bloodSenseTriggered,
      );
    } else {
      _gameClient.sendInput(
        dx: dx,
        dy: dy,
        angle: angle,
        flashlightOn: flashlightOn,
        isSprinting: isSprinting,
        isRescuing: isRescuing,
        isRepairing: isRepairing,
        interactTriggered: interactTriggered,
        lungeTriggered: lungeTriggered,
        bloodSenseTriggered: bloodSenseTriggered,
      );
    }
  }

  void returnToLobby() {
    if (_isHost) {
      _hostServer.returnToLobby();
    }
  }

  Future<void> leaveSession() async {
    if (_isHost) {
      await _hostServer.stop();
    } else {
      await _gameClient.disconnect(silent: true);
    }
    await _gameClient.stopDiscovery();
    _isHost = false;
    _status = SessionStatus.idle;
    _errorMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _hostServer.stop();
    _gameClient.stopDiscovery();
    _gameClient.disconnect(silent: true);
    super.dispose();
  }
}
