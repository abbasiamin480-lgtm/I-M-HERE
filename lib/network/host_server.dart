import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../game/mansion_layout.dart';
import '../models/map_objects.dart';
import '../models/player_info.dart';
import 'local_ip_helper.dart';
import 'network_protocol.dart';

class PlayerInputState {
  PlayerInputState({
    this.dx = 0,
    this.dy = 0,
    this.angle = 0,
    this.flashlightOn = true,
    this.isSprinting = false,
    this.isRescuing = false,
    this.isRepairing = false,
    this.interactTriggered = false,
    this.lungeTriggered = false,
    this.bloodSenseTriggered = false,
  });

  double dx;
  double dy;
  double angle;
  bool flashlightOn;
  bool isSprinting;
  bool isRescuing;
  bool isRepairing;
  bool interactTriggered;
  bool lungeTriggered;
  bool bloodSenseTriggered;
}

class HostServer {
  HostServer({
    required this.onStateChanged,
    required this.onGameStarted,
    required this.onReturnedToLobby,
  });

  final VoidCallback onStateChanged;
  final VoidCallback onGameStarted;
  final VoidCallback onReturnedToLobby;

  final _random = Random();
  int _idCounter = 0;

  String _nextPlayerId() {
    _idCounter += 1;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final salt = _random.nextInt(0xFFFFFF).toRadixString(36);
    return 'p_${_idCounter}_${stamp}_$salt';
  }

  HttpServer? _httpServer;
  RawDatagramSocket? _udpSocket;
  Timer? _broadcastTimer;
  Timer? _gameLoopTimer;

  final Map<String, PlayerInfo> _players = {};
  final Map<String, WebSocket> _sockets = {};
  final Map<String, PlayerInputState> _inputs = {};
  final Set<String> _exhaustedPlayers = {};
  final Map<String, double> _lungeTimers = {};
  final Map<String, double> _bloodSenseTimers = {};
  final Map<String, double> _speedBoostTimers = {};
  final Map<String, double> _cageGraceTimers = {};

  List<FuseBoxState> _fuseBoxes = MansionLayout.createInitialFuseBoxes();
  List<ClosetState> _closets = MansionLayout.createInitialClosets();
  List<SlamDoorState> _slamDoors = MansionLayout.createInitialSlamDoors();

  double _roamDuration = NetworkProtocol.roamDurationSeconds;
  double _freezeDuration = NetworkProtocol.freezeDurationSeconds;
  double _revealDuration = NetworkProtocol.revealDurationSeconds;
  double _huntDuration = NetworkProtocol.huntDurationSeconds;
  double _cageFirstDuration = MansionLayout.cageFirstDuration;
  double _cageRepeatDuration = MansionLayout.cageRepeatDuration;
  double _rescueDuration = MansionLayout.rescueDuration;
  double _fuseRepairDuration = MansionLayout.fuseRepairDuration;
  double _doorSmashDuration = MansionLayout.doorSmashDuration;

  LocalNetworkInfo _networkInfo = const LocalNetworkInfo(
    primaryIp: '127.0.0.1',
    allIps: ['127.0.0.1'],
    broadcastTargets: [],
  );

  String _hostPlayerId = '';
  int _boundPort = NetworkProtocol.webSocketPort;
  bool _inGame = false;
  bool _isStopping = false;
  double _remainingSeconds = NetworkProtocol.roamDurationSeconds;
  String _gamePhase = NetworkProtocol.phaseLobby;
  String _winner = '';

  List<PlayerInfo> get players => _players.values.toList(growable: false);
  List<FuseBoxState> get fuseBoxes => List.unmodifiable(_fuseBoxes);
  List<ClosetState> get closets => List.unmodifiable(_closets);
  List<SlamDoorState> get slamDoors => List.unmodifiable(_slamDoors);
  String get hostPlayerId => _hostPlayerId;
  String get primaryIp => _networkInfo.primaryIp;
  List<String> get allIps => _networkInfo.allIps;
  int get boundPort => _boundPort;
  bool get inGame => _inGame;
  double get remainingSeconds => _remainingSeconds;
  String get gamePhase => _gamePhase;
  String get winner => _winner;

  Future<void> start({
    required String hostName,
    required int hostColorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    await stop();
    _isStopping = false;

    _networkInfo = await LocalIpHelper.inspectLocalInterfaces();
    _hostPlayerId = _nextPlayerId();
    _players.clear();
    _sockets.clear();
    _inputs.clear();
    _inGame = false;
    _gamePhase = 'lobby';
    _winner = '';

    _players[_hostPlayerId] = PlayerInfo(
      id: _hostPlayerId,
      name: hostName.trim().isEmpty ? 'Host' : hostName.trim(),
      colorValue: hostColorValue,
      isHost: true,
    );
    _inputs[_hostPlayerId] = PlayerInputState();

    _httpServer = await HttpServer.bind(
      InternetAddress.anyIPv4,
      port,
      shared: true,
    );
    _boundPort = _httpServer!.port;
    _httpServer!.listen(_handleHttpRequest);

    _udpSocket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
      reuseAddress: true,
    );
    _udpSocket!.broadcastEnabled = true;

    _sendDiscoveryBroadcast();
    _broadcastTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _sendDiscoveryBroadcast(),
    );

    onStateChanged();
  }

  Future<void> refreshNetworkAddresses() async {
    _networkInfo = await LocalIpHelper.inspectLocalInterfaces();
    onStateChanged();
  }

  void _sendDiscoveryBroadcast() {
    final socket = _udpSocket;
    if (socket == null || _inGame) return;

    final hostPlayer = _players[_hostPlayerId];
    final payload = jsonEncode({
      'magic': NetworkProtocol.discoveryMagic,
      'roomName': "${hostPlayer?.name ?? 'Host'}'s Hunt",
      'hostName': hostPlayer?.name ?? 'Host',
      'hostIp': _networkInfo.primaryIp,
      'port': _boundPort,
      'playerCount': _players.length,
      'maxPlayers': NetworkProtocol.maxPlayers,
    });
    final bytes = utf8.encode(payload);

    for (final target in _networkInfo.broadcastTargets) {
      try {
        socket.send(bytes, target, NetworkProtocol.udpDiscoveryPort);
      } catch (_) {
        // Ignore unreachable broadcast interfaces.
      }
    }
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    if (WebSocketTransformer.isUpgradeRequest(request)) {
      final ws = await WebSocketTransformer.upgrade(request);
      _attachClientSocket(ws);
    } else {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.text
        ..write('Lights Out: The Hunt LAN Server')
        ..close();
    }
  }

  void _attachClientSocket(WebSocket ws) {
    String? assignedPlayerId;

    ws.listen(
      (dynamic raw) {
        if (raw is! String) return;
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          final type = map['type'] as String? ?? '';

          if (type == NetworkProtocol.typeJoinRequest) {
            assignedPlayerId = _handleJoinRequest(ws, map);
          } else if (type == NetworkProtocol.typePlayerInput &&
              assignedPlayerId != null) {
            _handlePlayerInput(assignedPlayerId!, map);
          }
        } catch (e) {
          debugPrint('Host message parse error: $e');
        }
      },
      onDone: () => _handleClientDisconnect(assignedPlayerId, ws),
      onError: (_) => _handleClientDisconnect(assignedPlayerId, ws),
      cancelOnError: true,
    );
  }

  String? _handleJoinRequest(WebSocket ws, Map<String, dynamic> map) {
    if (_inGame) {
      _sendToSocket(ws, {
        'type': NetworkProtocol.typeJoinRejected,
        'reason': 'Match already in progress.',
      });
      ws.close();
      return null;
    }

    if (_players.length >= NetworkProtocol.maxPlayers) {
      _sendToSocket(ws, {
        'type': NetworkProtocol.typeJoinRejected,
        'reason': 'Room is full (${NetworkProtocol.maxPlayers} players max).',
      });
      ws.close();
      return null;
    }

    final rawName = (map['name'] as String? ?? '').trim();
    final safeName = rawName.isEmpty ? 'Survivor' : rawName;
    final colorValue = (map['colorValue'] as int?) ?? 0xFFFFD580;

    var playerId = (map['playerId'] as String?)?.trim() ?? '';
    if (playerId.isEmpty || _players.containsKey(playerId)) {
      playerId = _nextPlayerId();
    }

    final player = PlayerInfo(
      id: playerId,
      name: safeName,
      colorValue: colorValue,
      isHost: false,
    );

    _players[playerId] = player;
    _sockets[playerId] = ws;
    _inputs[playerId] = PlayerInputState();

    _sendToSocket(ws, {
      'type': NetworkProtocol.typeJoinAccepted,
      'playerId': playerId,
      'hostIp': _networkInfo.primaryIp,
      'players': _serializedPlayers(),
    });

    _broadcastLobbyState();
    onStateChanged();
    return playerId;
  }

  void _handleClientDisconnect(String? playerId, WebSocket ws) {
    if (_isStopping) return;
    if (playerId != null) {
      _players.remove(playerId);
      _sockets.remove(playerId);
      _inputs.remove(playerId);
      if (_inGame) {
        _evaluateMatchOutcome();
        _broadcastGameState();
      } else {
        _broadcastLobbyState();
      }
      onStateChanged();
    }
    try {
      ws.close();
    } catch (_) {}
  }

  void _handlePlayerInput(String playerId, Map<String, dynamic> map) {
    final input = _inputs[playerId];
    if (input == null) return;
    input
      ..dx = ((map['dx'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0)
      ..dy = ((map['dy'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0)
      ..angle = (map['angle'] as num?)?.toDouble() ?? input.angle
      ..flashlightOn =
          (map['flashlightOn'] as bool?) ?? input.flashlightOn
      ..isSprinting = (map['isSprinting'] as bool?) ?? false
      ..isRescuing = (map['isRescuing'] as bool?) ?? false
      ..isRepairing = (map['isRepairing'] as bool?) ?? false;
    if (map['interactTriggered'] == true) {
      input.interactTriggered = true;
    }
    if (map['lungeTriggered'] == true) {
      input.lungeTriggered = true;
    }
    if (map['bloodSenseTriggered'] == true) {
      input.bloodSenseTriggered = true;
    }
  }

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
  }) {
    final input = _inputs[_hostPlayerId];
    if (input == null) return;
    input
      ..dx = dx.clamp(-1.0, 1.0)
      ..dy = dy.clamp(-1.0, 1.0)
      ..angle = angle
      ..flashlightOn = flashlightOn
      ..isSprinting = isSprinting
      ..isRescuing = isRescuing
      ..isRepairing = isRepairing;
    if (interactTriggered) {
      input.interactTriggered = true;
    }
    if (lungeTriggered) {
      input.lungeTriggered = true;
    }
    if (bloodSenseTriggered) {
      input.bloodSenseTriggered = true;
    }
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
    if (_players.length < NetworkProtocol.minPlayersToStart) {
      return false;
    }

    _roamDuration = roamSeconds ?? NetworkProtocol.roamDurationSeconds;
    _freezeDuration = freezeSeconds ?? NetworkProtocol.freezeDurationSeconds;
    _revealDuration = revealSeconds ?? NetworkProtocol.revealDurationSeconds;
    _huntDuration = huntSeconds ?? NetworkProtocol.huntDurationSeconds;
    _cageFirstDuration = cageFirstSeconds ?? MansionLayout.cageFirstDuration;
    _cageRepeatDuration = cageRepeatSeconds ?? MansionLayout.cageRepeatDuration;
    _rescueDuration = rescueDurationSeconds ?? MansionLayout.rescueDuration;
    _fuseRepairDuration = fuseRepairSeconds ?? MansionLayout.fuseRepairDuration;
    _doorSmashDuration = doorSmashSeconds ?? MansionLayout.doorSmashDuration;

    final ids = _players.keys.toList();
    _exhaustedPlayers.clear();
    _lungeTimers.clear();
    _bloodSenseTimers.clear();
    _speedBoostTimers.clear();
    _cageGraceTimers.clear();

    _fuseBoxes = MansionLayout.createInitialFuseBoxes();
    _closets = MansionLayout.createInitialClosets();
    _slamDoors = MansionLayout.createInitialSlamDoors();

    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      final spawn = MansionLayout
          .foyerSpawnPoints[i % MansionLayout.foyerSpawnPoints.length];
      final current = _players[id]!;
      _players[id] = current.copyWith(
        isHunter: false,
        isAlive: true,
        isCaged: false,
        isHiding: false,
        clearHidingCloset: true,
        cageTimer: 0.0,
        rescueCount: 0,
        rescueProgress: 0.0,
        hasSpeedBoost: false,
        flashlightOn: true,
        isSprinting: false,
        isLunging: false,
        bloodSenseActive: false,
        stamina: MansionLayout.maxStamina,
        lungeCooldown: 0.0,
        bloodSenseCooldown: 0.0,
        x: spawn.dx,
        y: spawn.dy,
        vx: 0,
        vy: 0,
        angle: 0,
      );
      _inputs[id] = PlayerInputState();
    }

    _inGame = true;
    _remainingSeconds = _roamDuration;
    _gamePhase = NetworkProtocol.phaseRoam;
    _winner = '';

    _broadcast({
      'type': NetworkProtocol.typeStartGame,
      'players': _serializedPlayers(),
      'fuseBoxes': _fuseBoxes.map((b) => b.toJson()).toList(growable: false),
      'closets': _closets.map((c) => c.toJson()).toList(growable: false),
      'slamDoors': _slamDoors.map((d) => d.toJson()).toList(growable: false),
      'remainingSeconds': _remainingSeconds,
      'phase': _gamePhase,
    });

    _gameLoopTimer?.cancel();
    _gameLoopTimer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _tickGame(0.05),
    );

    onGameStarted();
    onStateChanged();
    return true;
  }

  @visibleForTesting
  void setPlayerPositionForTest(String playerId, double x, double y) {
    final p = _players[playerId];
    if (p == null) return;
    _players[playerId] = p.copyWith(x: x, y: y);
  }

  void _tickGame(double dt) {
    if (!_inGame || _gamePhase == NetworkProtocol.phaseEnded) return;

    _remainingSeconds = max(0.0, _remainingSeconds - dt);

    if (_gamePhase == NetworkProtocol.phaseRoam && _remainingSeconds <= 0) {
      _gamePhase = NetworkProtocol.phaseFreeze;
      _remainingSeconds = _freezeDuration;
    } else if (_gamePhase == NetworkProtocol.phaseFreeze &&
        _remainingSeconds <= 0) {
      _assignRandomMonster();
      _gamePhase = NetworkProtocol.phaseReveal;
      _remainingSeconds = _revealDuration;
    } else if (_gamePhase == NetworkProtocol.phaseReveal &&
        _remainingSeconds <= 0) {
      _gamePhase = NetworkProtocol.phaseHunt;
      _remainingSeconds = _huntDuration;
    }

    for (final entry in _players.entries.toList()) {
      final id = entry.key;
      final player = entry.value;
      if (!player.isAlive) continue;

      final input = _inputs[id];
      if (input == null) continue;

      if (player.isCaged) {
        final nextCageTimer = max(0.0, player.cageTimer - dt);
        if (nextCageTimer <= 0.0) {
          // Permanent death when cage timer hits 0
          _players[id] = player.copyWith(
            isAlive: false,
            isCaged: false,
            cageTimer: 0.0,
            rescueProgress: 0.0,
            flashlightOn: false,
            isSprinting: false,
            hasSpeedBoost: false,
            vx: 0,
            vy: 0,
          );
        } else {
          _players[id] = player.copyWith(
            cageTimer: nextCageTimer,
            vx: 0,
            vy: 0,
            isSprinting: false,
            hasSpeedBoost: false,
          );
        }
        continue;
      }

      final isLockedByPhase = _gamePhase == NetworkProtocol.phaseFreeze ||
          (_gamePhase == NetworkProtocol.phaseReveal && player.isHunter);

      if (isLockedByPhase) {
        input
          ..lungeTriggered = false
          ..bloodSenseTriggered = false
          ..interactTriggered = false
          ..isRescuing = false
          ..isRepairing = false;
        _players[id] = player.copyWith(
          vx: 0,
          vy: 0,
          isSprinting: false,
          isLunging: false,
          flashlightOn: input.flashlightOn,
        );
        continue;
      }

      if (input.interactTriggered) {
        input.interactTriggered = false;
        _handleInteractAction(id);
      }

      final latestPlayer = _players[id]!;
      if (!latestPlayer.isAlive || latestPlayer.isCaged) continue;

      if (latestPlayer.isHiding) {
        _players[id] = latestPlayer.copyWith(
          vx: 0,
          vy: 0,
          isSprinting: false,
          flashlightOn: false,
        );
        continue;
      }

      if (latestPlayer.isHunter) {
        _tickMonsterPlayer(id, latestPlayer, input, dt);
      } else {
        _tickSurvivorPlayer(id, latestPlayer, input, dt);
      }
    }

    _tickSlamDoors(dt);
    if (_gamePhase == NetworkProtocol.phaseHunt) {
      _tickFuseBoxes(dt);
      _tickRescues(dt);
      _checkHunterTags();
    }
    _evaluateMatchOutcome();
    _broadcastGameState();
    onStateChanged();
  }

  List<Rect> _closedDoorRects() {
    return [
      for (final d in _slamDoors)
        if (d.isClosed) d.rect,
    ];
  }

  void _handleInteractAction(String playerId) {
    final player = _players[playerId];
    if (player == null || !player.isAlive || player.isCaged) return;

    if (player.isHunter) {
      // Monster "CHECK" nearby closet to pull out hiding Survivor
      if (_gamePhase != NetworkProtocol.phaseHunt) return;
      for (var i = 0; i < _closets.length; i++) {
        final closet = _closets[i];
        final dx = player.x - closet.x;
        final dy = player.y - closet.y;
        if (dx * dx + dy * dy <=
            MansionLayout.closetInteractRange *
                MansionLayout.closetInteractRange) {
          if (closet.isOccupied) {
            final occupantId = closet.occupantId!;
            _closets[i] = closet.copyWith(clearOccupant: true);
            final victim = _players[occupantId];
            if (victim != null && victim.isAlive) {
              final cageTime = victim.rescueCount == 0
                  ? _cageFirstDuration
                  : _cageRepeatDuration;
              _players[occupantId] = victim.copyWith(
                isHiding: false,
                clearHidingCloset: true,
                isCaged: true,
                cageTimer: cageTime,
                rescueProgress: 0.0,
                isSprinting: false,
                hasSpeedBoost: false,
                vx: 0,
                vy: 0,
              );
            }
          }
          return;
        }
      }
      return;
    }

    // Survivor already hiding -> step out of closet
    if (player.isHiding) {
      for (var i = 0; i < _closets.length; i++) {
        final closet = _closets[i];
        if (closet.id == player.hidingClosetId ||
            closet.occupantId == playerId) {
          _closets[i] = closet.copyWith(clearOccupant: true);
          break;
        }
      }
      _players[playerId] = player.copyWith(
        isHiding: false,
        clearHidingCloset: true,
        flashlightOn: true,
      );
      return;
    }

    // Survivor near empty closet -> "HIDE" inside
    for (var i = 0; i < _closets.length; i++) {
      final closet = _closets[i];
      if (closet.isOccupied) continue;
      final dx = player.x - closet.x;
      final dy = player.y - closet.y;
      if (dx * dx + dy * dy <=
          MansionLayout.closetInteractRange *
              MansionLayout.closetInteractRange) {
        _closets[i] = closet.copyWith(occupantId: playerId);
        _players[playerId] = player.copyWith(
          x: closet.x,
          y: closet.y,
          vx: 0,
          vy: 0,
          isHiding: true,
          hidingClosetId: closet.id,
          isSprinting: false,
          flashlightOn: false,
        );
        return;
      }
    }

    // Survivor near Slam Door -> close/open behind them
    for (var i = 0; i < _slamDoors.length; i++) {
      final door = _slamDoors[i];
      final dx = player.x - door.center.dx;
      final dy = player.y - door.center.dy;
      if (dx * dx + dy * dy <=
          MansionLayout.doorInteractRange *
              MansionLayout.doorInteractRange) {
        if (!door.isClosed && door.recloseCooldown > 0.0) {
          return;
        }
        final nextClosed = !door.isClosed;
        _slamDoors[i] = door.copyWith(
          isClosed: nextClosed,
          smashProgress: 0.0,
        );
        if (nextClosed) {
          // Nudge any players standing inside the doorway out cleanly
          for (final entry in _players.entries.toList()) {
            final p = entry.value;
            if (!p.isAlive || p.isHiding) continue;
            final nudged = MansionLayout.resolveCollisions(
              p.x,
              p.y,
              extraClosedDoors: [door.rect],
            );
            if (nudged.dx != p.x || nudged.dy != p.y) {
              _players[entry.key] = p.copyWith(x: nudged.dx, y: nudged.dy);
            }
          }
        }
        return;
      }
    }
  }

  void _tickSlamDoors(double dt) {
    PlayerInfo? monster;
    for (final p in _players.values) {
      if (p.isHunter && p.isAlive) {
        monster = p;
        break;
      }
    }

    for (var i = 0; i < _slamDoors.length; i++) {
      final door = _slamDoors[i];
      final nextCooldown = max(0.0, door.recloseCooldown - dt);

      if (!door.isClosed) {
        if (nextCooldown != door.recloseCooldown || door.smashProgress != 0.0) {
          _slamDoors[i] = door.copyWith(
            recloseCooldown: nextCooldown,
            smashProgress: 0.0,
          );
        }
        continue;
      }

      // Monster automatically smashes through closed Slam Doors (1.5s delay)
      var monsterSmashing = false;
      if (monster != null && _gamePhase == NetworkProtocol.phaseHunt) {
        final cx = monster.x.clamp(door.rect.left, door.rect.right);
        final cy = monster.y.clamp(door.rect.top, door.rect.bottom);
        final dx = monster.x - cx;
        final dy = monster.y - cy;
        if (dx * dx + dy * dy <= 52.0 * 52.0) {
          monsterSmashing = true;
        }
      }

      if (monsterSmashing) {
        final nextSmash = min(
          1.0,
          door.smashProgress + dt / _doorSmashDuration,
        );
        if (nextSmash >= 1.0) {
          _slamDoors[i] = door.copyWith(
            isClosed: false,
            smashProgress: 0.0,
            recloseCooldown: MansionLayout.doorRecloseCooldown,
          );
        } else {
          _slamDoors[i] = door.copyWith(
            smashProgress: nextSmash,
            recloseCooldown: nextCooldown,
          );
        }
      } else if (door.smashProgress != 0.0 ||
          nextCooldown != door.recloseCooldown) {
        _slamDoors[i] = door.copyWith(
          smashProgress: 0.0,
          recloseCooldown: nextCooldown,
        );
      }
    }
  }

  void _tickFuseBoxes(double dt) {
    for (var i = 0; i < _fuseBoxes.length; i++) {
      final box = _fuseBoxes[i];
      if (box.isRepaired) continue;

      var repairers = 0;
      for (final p in _players.values) {
        if (p.isHunter || !p.isAlive || p.isCaged || p.isHiding) continue;
        final input = _inputs[p.id];
        if (input == null || !input.isRepairing) continue;
        final dx = p.x - box.x;
        final dy = p.y - box.y;
        if (dx * dx + dy * dy <=
            MansionLayout.fuseInteractRange *
                MansionLayout.fuseInteractRange) {
          repairers++;
        }
      }

      if (repairers > 0) {
        // Progress is saved if interrupted; multiple repairers slightly faster.
        final nextProgress = min(
          1.0,
          box.progress + (dt / _fuseRepairDuration) * min(2, repairers),
        );
        _fuseBoxes[i] = box.copyWith(
          progress: nextProgress,
          isRepaired: nextProgress >= 1.0,
        );
      }
    }
  }

  void _assignRandomMonster() {
    final aliveIds = _players.values
        .where((p) => p.isAlive)
        .map((p) => p.id)
        .toList();
    if (aliveIds.isEmpty) return;

    final monsterId = aliveIds[_random.nextInt(aliveIds.length)];
    for (final id in _players.keys.toList()) {
      final current = _players[id]!;
      final isMonster = id == monsterId;
      _players[id] = current.copyWith(
        isHunter: isMonster,
        isSprinting: false,
        isLunging: false,
        bloodSenseActive: false,
        lungeCooldown: 0.0,
        bloodSenseCooldown: 0.0,
        vx: 0,
        vy: 0,
      );
    }
  }

  void _tickMonsterPlayer(
    String id,
    PlayerInfo player,
    PlayerInputState input,
    double dt,
  ) {
    var lungeCd = max(0.0, player.lungeCooldown - dt);
    var bloodCd = max(0.0, player.bloodSenseCooldown - dt);
    var lungeActiveTime = max(0.0, (_lungeTimers[id] ?? 0.0) - dt);
    var bloodActiveTime = max(0.0, (_bloodSenseTimers[id] ?? 0.0) - dt);

    if (_gamePhase == NetworkProtocol.phaseHunt) {
      if (input.lungeTriggered && lungeCd <= 0.0) {
        lungeActiveTime = MansionLayout.lungeDuration;
        lungeCd = MansionLayout.lungeCooldown;
      }
      if (input.bloodSenseTriggered && bloodCd <= 0.0) {
        bloodActiveTime = MansionLayout.bloodSenseDuration;
        bloodCd = MansionLayout.bloodSenseCooldown;
      }
    }
    input
      ..lungeTriggered = false
      ..bloodSenseTriggered = false;

    _lungeTimers[id] = lungeActiveTime;
    _bloodSenseTimers[id] = bloodActiveTime;

    final isLunging = lungeActiveTime > 0.0;
    final bloodSenseActive = bloodActiveTime > 0.0;

    double vx;
    double vy;
    if (isLunging) {
      vx = cos(input.angle) * MansionLayout.lungeSpeed;
      vy = sin(input.angle) * MansionLayout.lungeSpeed;
    } else {
      var dirX = input.dx;
      var dirY = input.dy;
      final mag = sqrt(dirX * dirX + dirY * dirY);
      if (mag > 1.0) {
        dirX /= mag;
        dirY /= mag;
      }
      vx = dirX * MansionLayout.hunterWalkSpeed;
      vy = dirY * MansionLayout.hunterWalkSpeed;
    }

    final resolved = MansionLayout.resolveCollisions(
      player.x + vx * dt,
      player.y + vy * dt,
      extraClosedDoors: _closedDoorRects(),
    );

    final actualVx = dt > 0 ? (resolved.dx - player.x) / dt : 0.0;
    final actualVy = dt > 0 ? (resolved.dy - player.y) / dt : 0.0;

    _players[id] = player.copyWith(
      x: resolved.dx,
      y: resolved.dy,
      vx: actualVx,
      vy: actualVy,
      angle: input.angle,
      flashlightOn: input.flashlightOn,
      isSprinting: false,
      isLunging: isLunging,
      bloodSenseActive: bloodSenseActive,
      lungeCooldown: lungeCd,
      bloodSenseCooldown: bloodCd,
    );
  }

  void _tickSurvivorPlayer(
    String id,
    PlayerInfo player,
    PlayerInputState input,
    double dt,
  ) {
    input
      ..lungeTriggered = false
      ..bloodSenseTriggered = false;

    var dirX = input.dx;
    var dirY = input.dy;
    final mag = sqrt(dirX * dirX + dirY * dirY);
    if (mag > 1.0) {
      dirX /= mag;
      dirY /= mag;
    }
    final isMoving = mag > 0.05;

    var stamina = player.stamina;
    if (_exhaustedPlayers.contains(id) &&
        stamina >= MansionLayout.staminaExhaustedThreshold) {
      _exhaustedPlayers.remove(id);
    }

    final canSprint = !_exhaustedPlayers.contains(id) && stamina > 0.5;
    final sprinting = input.isSprinting && isMoving && canSprint;

    if (sprinting) {
      stamina = max(
        0.0,
        stamina - MansionLayout.staminaDrainPerSecond * dt,
      );
      if (stamina <= 0.0) {
        _exhaustedPlayers.add(id);
      }
    } else {
      final regenRate = isMoving
          ? MansionLayout.staminaRegenWalkPerSecond
          : MansionLayout.staminaRegenIdlePerSecond;
      stamina = min(MansionLayout.maxStamina, stamina + regenRate * dt);
    }

    final boostRemaining = max(0.0, (_speedBoostTimers[id] ?? 0.0) - dt);
    _speedBoostTimers[id] = boostRemaining;
    final hasBoost = boostRemaining > 0.0;

    final graceRemaining = max(0.0, (_cageGraceTimers[id] ?? 0.0) - dt);
    _cageGraceTimers[id] = graceRemaining;

    final baseSpeed = sprinting
        ? MansionLayout.survivorWalkSpeed * MansionLayout.sprintMultiplier
        : MansionLayout.survivorWalkSpeed;
    final speed =
        hasBoost ? baseSpeed * MansionLayout.rescueBoostMultiplier : baseSpeed;

    final vx = dirX * speed;
    final vy = dirY * speed;

    final resolved = MansionLayout.resolveCollisions(
      player.x + vx * dt,
      player.y + vy * dt,
      extraClosedDoors: _closedDoorRects(),
    );

    final actualVx = dt > 0 ? (resolved.dx - player.x) / dt : 0.0;
    final actualVy = dt > 0 ? (resolved.dy - player.y) / dt : 0.0;

    _players[id] = player.copyWith(
      x: resolved.dx,
      y: resolved.dy,
      vx: actualVx,
      vy: actualVy,
      angle: input.angle,
      flashlightOn: input.flashlightOn,
      isSprinting: sprinting,
      isLunging: false,
      bloodSenseActive: false,
      hasSpeedBoost: hasBoost,
      stamina: stamina,
    );
  }

  void _tickRescues(double dt) {
    PlayerInfo? monster;
    for (final p in _players.values) {
      if (p.isHunter && p.isAlive) {
        monster = p;
        break;
      }
    }

    for (final entry in _players.entries.toList()) {
      final cagedId = entry.key;
      final caged = entry.value;
      if (!caged.isAlive || !caged.isCaged) continue;

      // Check if Monster interrupts near the cage
      if (monster != null) {
        final mdx = caged.x - monster.x;
        final mdy = caged.y - monster.y;
        if (mdx * mdx + mdy * mdy <=
            MansionLayout.rescueInterruptRange *
                MansionLayout.rescueInterruptRange) {
          if (caged.rescueProgress != 0.0) {
            _players[cagedId] = caged.copyWith(rescueProgress: 0.0);
          }
          continue;
        }
      }

      // Find an active free Survivor holding Rescue within range
      String? rescuerId;
      for (final candidate in _players.values) {
        if (candidate.id == cagedId ||
            candidate.isHunter ||
            !candidate.isAlive ||
            candidate.isCaged) {
          continue;
        }
        final input = _inputs[candidate.id];
        if (input == null || !input.isRescuing) continue;

        final dx = candidate.x - caged.x;
        final dy = candidate.y - caged.y;
        if (dx * dx + dy * dy <=
            MansionLayout.rescueRange * MansionLayout.rescueRange) {
          // Ensure Monster isn't also interrupting the rescuer directly
          if (monster != null) {
            final rmdx = candidate.x - monster.x;
            final rmdy = candidate.y - monster.y;
            if (rmdx * rmdx + rmdy * rmdy <=
                MansionLayout.rescueInterruptRange *
                    MansionLayout.rescueInterruptRange) {
              continue;
            }
          }
          rescuerId = candidate.id;
          break;
        }
      }

      if (rescuerId == null) {
        if (caged.rescueProgress != 0.0) {
          _players[cagedId] = caged.copyWith(rescueProgress: 0.0);
        }
        continue;
      }

      final nextProgress = min(
        1.0,
        caged.rescueProgress + dt / _rescueDuration,
      );

      if (nextProgress >= 1.0) {
        _speedBoostTimers[cagedId] = MansionLayout.rescueBoostDuration;
        _speedBoostTimers[rescuerId] = MansionLayout.rescueBoostDuration;
        _cageGraceTimers[cagedId] = 0.8;

        _players[cagedId] = caged.copyWith(
          isCaged: false,
          cageTimer: 0.0,
          rescueProgress: 0.0,
          rescueCount: caged.rescueCount + 1,
          flashlightOn: true,
          hasSpeedBoost: true,
        );
        final rescuer = _players[rescuerId]!;
        _players[rescuerId] = rescuer.copyWith(hasSpeedBoost: true);
      } else {
        _players[cagedId] = caged.copyWith(rescueProgress: nextProgress);
      }
    }
  }

  void _checkHunterTags() {
    PlayerInfo? hunter;
    for (final p in _players.values) {
      if (p.isHunter && p.isAlive) {
        hunter = p;
        break;
      }
    }
    if (hunter == null) return;

    for (final entry in _players.entries.toList()) {
      final target = entry.value;
      if (target.isHunter ||
          !target.isAlive ||
          target.isCaged ||
          target.isHiding) {
        continue;
      }
      if ((_cageGraceTimers[entry.key] ?? 0.0) > 0.0) continue;

      final dx = target.x - hunter.x;
      final dy = target.y - hunter.y;
      if (dx * dx + dy * dy <=
          MansionLayout.catchDistance * MansionLayout.catchDistance) {
        final cageTime = target.rescueCount == 0
            ? _cageFirstDuration
            : _cageRepeatDuration;
        _speedBoostTimers.remove(entry.key);
        _players[entry.key] = target.copyWith(
          isCaged: true,
          cageTimer: cageTime,
          rescueProgress: 0.0,
          isSprinting: false,
          hasSpeedBoost: false,
          vx: 0,
          vy: 0,
        );
      }
    }
  }

  void _evaluateMatchOutcome() {
    if (_gamePhase == NetworkProtocol.phaseLobby ||
        _gamePhase == NetworkProtocol.phaseEnded) {
      return;
    }

    if (_gamePhase == NetworkProtocol.phaseHunt &&
        _fuseBoxes.every((b) => b.isRepaired)) {
      _gamePhase = NetworkProtocol.phaseEnded;
      _winner = 'SURVIVORS ESCAPED!';
      _gameLoopTimer?.cancel();
      return;
    }

    final freeSurvivors = _players.values
        .where((p) => !p.isHunter && p.isAlive && !p.isCaged)
        .length;

    if (_gamePhase == NetworkProtocol.phaseReveal ||
        _gamePhase == NetworkProtocol.phaseHunt) {
      final hasHunter = _players.values.any((p) => p.isHunter && p.isAlive);
      if (!hasHunter) {
        _gamePhase = NetworkProtocol.phaseEnded;
        _winner = 'SURVIVORS ESCAPED!';
        _gameLoopTimer?.cancel();
        return;
      }
      // Monster wins immediately if ALL survivors are dead or trapped in cages.
      if (freeSurvivors == 0) {
        _gamePhase = NetworkProtocol.phaseEnded;
        _winner = 'THE MONSTER FEASTED!';
        _gameLoopTimer?.cancel();
        return;
      }
    }

    if (_gamePhase == NetworkProtocol.phaseHunt && _remainingSeconds <= 0) {
      final anySurvivorAlive =
          _players.values.any((p) => !p.isHunter && p.isAlive);
      _gamePhase = NetworkProtocol.phaseEnded;
      _winner = anySurvivorAlive
          ? 'SURVIVORS ESCAPED!'
          : 'THE MONSTER FEASTED!';
      _gameLoopTimer?.cancel();
    }
  }

  void returnToLobby() {
    _gameLoopTimer?.cancel();
    _inGame = false;
    _gamePhase = NetworkProtocol.phaseLobby;
    _winner = '';
    _remainingSeconds = NetworkProtocol.roamDurationSeconds;
    _lungeTimers.clear();
    _bloodSenseTimers.clear();
    _speedBoostTimers.clear();
    _cageGraceTimers.clear();
    _exhaustedPlayers.clear();
    _fuseBoxes = MansionLayout.createInitialFuseBoxes();
    _closets = MansionLayout.createInitialClosets();
    _slamDoors = MansionLayout.createInitialSlamDoors();

    for (final entry in _players.entries.toList()) {
      _players[entry.key] = entry.value.copyWith(
        isHunter: false,
        isAlive: true,
        isCaged: false,
        isHiding: false,
        clearHidingCloset: true,
        cageTimer: 0.0,
        rescueCount: 0,
        rescueProgress: 0.0,
        hasSpeedBoost: false,
        flashlightOn: true,
        isSprinting: false,
        isLunging: false,
        bloodSenseActive: false,
        stamina: MansionLayout.maxStamina,
        lungeCooldown: 0.0,
        bloodSenseCooldown: 0.0,
        vx: 0,
        vy: 0,
      );
    }

    _broadcast({
      'type': NetworkProtocol.typeReturnToLobby,
      'players': _serializedPlayers(),
      'hostIp': _networkInfo.primaryIp,
    });

    onReturnedToLobby();
    onStateChanged();
  }

  void _broadcastLobbyState() {
    _broadcast({
      'type': NetworkProtocol.typeLobbyState,
      'players': _serializedPlayers(),
      'hostIp': _networkInfo.primaryIp,
      'gameStarted': _inGame,
    });
  }

  void _broadcastGameState() {
    _broadcast({
      'type': NetworkProtocol.typeGameState,
      'players': _serializedPlayers(),
      'fuseBoxes': _fuseBoxes.map((b) => b.toJson()).toList(growable: false),
      'closets': _closets.map((c) => c.toJson()).toList(growable: false),
      'slamDoors': _slamDoors.map((d) => d.toJson()).toList(growable: false),
      'remainingSeconds': _remainingSeconds,
      'phase': _gamePhase,
      'winner': _winner,
    });
  }

  List<Map<String, dynamic>> _serializedPlayers() {
    return _players.values.map((p) => p.toJson()).toList(growable: false);
  }

  void _broadcast(Map<String, dynamic> payload) {
    final encoded = jsonEncode(payload);
    for (final entry in _sockets.entries.toList()) {
      try {
        entry.value.add(encoded);
      } catch (_) {
        // Disconnect cleanup will handle closed sockets.
      }
    }
  }

  void _sendToSocket(WebSocket ws, Map<String, dynamic> payload) {
    try {
      ws.add(jsonEncode(payload));
    } catch (_) {}
  }

  Future<void> stop() async {
    _isStopping = true;
    _broadcastTimer?.cancel();
    _broadcastTimer = null;
    _gameLoopTimer?.cancel();
    _gameLoopTimer = null;

    for (final ws in _sockets.values.toList()) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _sockets.clear();
    _players.clear();
    _inputs.clear();

    _udpSocket?.close();
    _udpSocket = null;

    await _httpServer?.close(force: true);
    _httpServer = null;
    _inGame = false;
  }
}
