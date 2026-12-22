import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/theme/horror_theme.dart';
import '../game/bot_ai_controller.dart';
import '../game/mansion_layout.dart';
import '../game/mansion_simulation.dart';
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

  static const List<String> _botNames = [
    'Evelyn',
    'Marcus',
    'Clara',
    'Julian',
    'Hector',
  ];

  bool _disposed = false;

  void _notifySafe() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  late final HostServer _hostServer;
  late final GameClient _gameClient;

  // Offline vs Bots state
  bool _isOfflineMode = false;
  bool _isOfflinePaused = false;
  MansionSimulation? _offlineSim;
  BotAiController? _botAi;
  Timer? _offlineLoopTimer;
  String _offlineHumanId = 'local_human';
  final Set<String> _offlineBotIds = {};
  int _offlineBotCount = 4;
  BotDifficulty _offlineDifficulty = BotDifficulty.normal;
  BotRolePreference _offlineRolePreference = BotRolePreference.random;

  VoidCallback? onNavigateToLobby;
  VoidCallback? onNavigateToGame;
  VoidCallback? onReturnedToLobby;
  VoidCallback? onDisconnectedFromMatch;

  SessionStatus _status = SessionStatus.idle;
  bool _isHost = false;
  String _localPlayerName = 'Survivor 1';
  int _localColorValue = HorrorPalette.characterColors.first.colorValue;
  String? _errorMessage;

  @visibleForTesting
  MansionSimulation? get offlineSimForTest => _offlineSim;

  @visibleForTesting
  void notifyListenersForTest() => _notifySafe();

  SessionStatus get status => _status;
  bool get isHost => _isHost;
  bool get isOfflineMode => _isOfflineMode;
  bool get isOfflinePaused => _isOfflinePaused;
  int get offlineBotCount => _offlineBotCount;
  BotDifficulty get offlineDifficulty => _offlineDifficulty;
  BotRolePreference get offlineRolePreference => _offlineRolePreference;
  String get localPlayerName => _localPlayerName;
  int get localColorValue => _localColorValue;
  String? get errorMessage => _errorMessage;

  String get localPlayerId {
    if (_isOfflineMode) return _offlineHumanId;
    return _isHost ? _hostServer.hostPlayerId : _gameClient.playerId;
  }

  String get hostIp => _isOfflineMode
      ? 'OFFLINE'
      : (_isHost ? _hostServer.primaryIp : _gameClient.connectedHostIp);

  int get hostPort =>
      _isHost ? _hostServer.boundPort : NetworkProtocol.webSocketPort;

  List<String> get allHostIps =>
      _isHost ? _hostServer.allIps : [_gameClient.connectedHostIp];

  List<DiscoveredRoom> get discoveredRooms => _gameClient.rooms;

  List<PlayerInfo> get players {
    if (_isOfflineMode) return _offlineSim?.playerList ?? const [];
    return _isHost ? _hostServer.players : _gameClient.players;
  }

  List<FuseBoxState> get fuseBoxes {
    if (_isOfflineMode) return _offlineSim?.fuseBoxes ?? const [];
    return _isHost ? _hostServer.fuseBoxes : _gameClient.fuseBoxes;
  }

  List<ClosetState> get closets {
    if (_isOfflineMode) return _offlineSim?.closets ?? const [];
    return _isHost ? _hostServer.closets : _gameClient.closets;
  }

  List<SlamDoorState> get slamDoors {
    if (_isOfflineMode) return _offlineSim?.slamDoors ?? const [];
    return _isHost ? _hostServer.slamDoors : _gameClient.slamDoors;
  }

  int get repairedFuseCount =>
      fuseBoxes.where((b) => b.isRepaired).length;

  bool get canStartGame =>
      _isHost && players.length >= NetworkProtocol.minPlayersToStart;

  double get remainingSeconds {
    if (_isOfflineMode) {
      return _offlineSim?.remainingSeconds ??
          NetworkProtocol.roamDurationSeconds;
    }
    return _isHost
        ? _hostServer.remainingSeconds
        : _gameClient.remainingSeconds;
  }

  String get gamePhase {
    if (_isOfflineMode) {
      return _offlineSim?.gamePhase ?? NetworkProtocol.phaseLobby;
    }
    return _isHost ? _hostServer.gamePhase : _gameClient.gamePhase;
  }

  String get winner {
    if (_isOfflineMode) return _offlineSim?.winner ?? '';
    return _isHost ? _hostServer.winner : _gameClient.winner;
  }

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

  Future<void> startOfflineBotMatch({
    required String playerName,
    required int colorValue,
    required int botCount,
    required BotDifficulty difficulty,
    required BotRolePreference rolePreference,
    bool navigate = true,
    double? roamSeconds,
    double? freezeSeconds,
    double? revealSeconds,
    double? huntSeconds,
  }) async {
    await leaveSession();
    updateProfile(name: playerName, colorValue: colorValue);

    _isOfflineMode = true;
    _isOfflinePaused = false;
    _isHost = true;
    _offlineBotCount = botCount.clamp(3, 5);
    _offlineDifficulty = difficulty;
    _offlineRolePreference = rolePreference;
    _spectatedPlayerId = null;

    final sim = MansionSimulation();
    _offlineSim = sim;
    _botAi = BotAiController(difficulty: difficulty);
    _offlineHumanId = 'local_human';
    _offlineBotIds.clear();

    sim.players[_offlineHumanId] = PlayerInfo(
      id: _offlineHumanId,
      name: _localPlayerName,
      colorValue: _localColorValue,
      isHost: true,
    );
    sim.inputs[_offlineHumanId] = PlayerInputState();

    final botPalette = HorrorPalette.characterColors
        .where((c) => c.colorValue != _localColorValue)
        .toList();
    for (var i = 0; i < _offlineBotCount; i++) {
      final botId = 'bot_${i + 1}';
      _offlineBotIds.add(botId);
      final color = botPalette[i % botPalette.length].colorValue;
      sim.players[botId] = PlayerInfo(
        id: botId,
        name: '${_botNames[i % _botNames.length]} [BOT]',
        colorValue: color,
        isHost: false,
      );
      sim.inputs[botId] = PlayerInputState();
    }

    String? forcedMonsterId;
    Set<String>? excludedMonsterIds;
    if (rolePreference == BotRolePreference.monster) {
      forcedMonsterId = _offlineHumanId;
    } else if (rolePreference == BotRolePreference.survivor) {
      excludedMonsterIds = {_offlineHumanId};
    }

    sim.startMatch(
      roamSeconds: roamSeconds,
      freezeSeconds: freezeSeconds,
      revealSeconds: revealSeconds,
      huntSeconds: huntSeconds,
      forcedMonsterId: forcedMonsterId,
      excludedMonsterIds: excludedMonsterIds,
    );

    _status = SessionStatus.inGame;
    _offlineLoopTimer?.cancel();
    _offlineLoopTimer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _tickOfflineMatch(0.05),
    );

    if (navigate) {
      onNavigateToGame?.call();
    }
    _notifySafe();
  }

  Future<void> playAgainOffline() async {
    await startOfflineBotMatch(
      playerName: _localPlayerName,
      colorValue: _localColorValue,
      botCount: _offlineBotCount,
      difficulty: _offlineDifficulty,
      rolePreference: _offlineRolePreference,
      navigate: false,
    );
  }

  void setOfflinePaused(bool paused) {
    if (!_isOfflineMode) return;
    _isOfflinePaused = paused;
    _notifySafe();
  }

  void _tickOfflineMatch(double dt) {
    final sim = _offlineSim;
    if (!_isOfflineMode ||
        sim == null ||
        !sim.inGame ||
        _isOfflinePaused ||
        sim.gamePhase == NetworkProtocol.phaseEnded) {
      return;
    }
    _botAi?.updateBots(sim, _offlineBotIds, dt);
    sim.tick(dt);
    if (sim.gamePhase == NetworkProtocol.phaseEnded) {
      _offlineLoopTimer?.cancel();
    }
    _notifySafe();
  }

  Future<bool> hostGame({
    required String playerName,
    required int colorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    await _stopOfflineMode();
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
    if (_isHost && !_isOfflineMode) {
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
    await _stopOfflineMode();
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
    if (!_isHost || _isOfflineMode) return false;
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
    if (_isOfflineMode) {
      if (_isOfflinePaused) return;
      _offlineSim?.updateInput(
        _offlineHumanId,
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
      return;
    }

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
    if (_isOfflineMode) {
      playAgainOffline();
      return;
    }
    if (_isHost) {
      _hostServer.returnToLobby();
    }
  }

  Future<void> _stopOfflineMode() async {
    _offlineLoopTimer?.cancel();
    _offlineLoopTimer = null;
    _isOfflineMode = false;
    _isOfflinePaused = false;
    _offlineSim = null;
    _botAi = null;
    _offlineBotIds.clear();
  }

  Future<void> leaveSession() async {
    await _stopOfflineMode();
    if (_isHost) {
      await _hostServer.stop();
    } else {
      await _gameClient.disconnect(silent: true);
    }
    await _gameClient.stopDiscovery();
    _isHost = false;
    _status = SessionStatus.idle;
    _errorMessage = null;
    _notifySafe();
  }

  @override
  void dispose() {
    _disposed = true;
    _offlineLoopTimer?.cancel();
    _hostServer.stop();
    _gameClient.stopDiscovery();
    _gameClient.disconnect(silent: true);
    super.dispose();
  }
}
