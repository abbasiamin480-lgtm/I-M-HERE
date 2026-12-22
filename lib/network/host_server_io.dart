import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../game/mansion_simulation.dart';
import '../models/map_objects.dart';
import '../models/player_info.dart';
import 'local_ip_helper_io.dart';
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

  final _random = Random();
  final MansionSimulation _sim = MansionSimulation();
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

  final Map<String, WebSocket> _sockets = {};

  LocalNetworkInfo _networkInfo = const LocalNetworkInfo(
    primaryIp: '127.0.0.1',
    allIps: ['127.0.0.1'],
    broadcastTargets: [],
  );

  String _hostPlayerId = '';
  int _boundPort = NetworkProtocol.webSocketPort;
  bool _isStopping = false;

  List<PlayerInfo> get players => _sim.playerList;
  List<FuseBoxState> get fuseBoxes => List.unmodifiable(_sim.fuseBoxes);
  List<ClosetState> get closets => List.unmodifiable(_sim.closets);
  List<SlamDoorState> get slamDoors => List.unmodifiable(_sim.slamDoors);
  String get hostPlayerId => _hostPlayerId;
  String get primaryIp => _networkInfo.primaryIp;
  List<String> get allIps => _networkInfo.allIps;
  int get boundPort => _boundPort;
  bool get inGame => _sim.inGame;
  double get remainingSeconds => _sim.remainingSeconds;
  String get gamePhase => _sim.gamePhase;
  String get winner => _sim.winner;

  Future<void> start({
    required String hostName,
    required int hostColorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    await stop();
    _isStopping = false;

    _networkInfo = await LocalIpHelper.inspectLocalInterfaces();
    _hostPlayerId = _nextPlayerId();
    _sim.players.clear();
    _sockets.clear();
    _sim.inputs.clear();
    _sim.inGame = false;
    _sim.gamePhase = NetworkProtocol.phaseLobby;
    _sim.winner = '';

    _sim.players[_hostPlayerId] = PlayerInfo(
      id: _hostPlayerId,
      name: hostName.trim().isEmpty ? 'Host' : hostName.trim(),
      colorValue: hostColorValue,
      isHost: true,
    );
    _sim.inputs[_hostPlayerId] = PlayerInputState();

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
    if (socket == null || _sim.inGame) return;

    final hostPlayer = _sim.players[_hostPlayerId];
    final payload = jsonEncode({
      'magic': NetworkProtocol.discoveryMagic,
      'roomName': "${hostPlayer?.name ?? 'Host'}'s Hunt",
      'hostName': hostPlayer?.name ?? 'Host',
      'hostIp': _networkInfo.primaryIp,
      'port': _boundPort,
      'playerCount': _sim.players.length,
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
        ..write("I'm here LAN Server")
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
    if (_sim.inGame) {
      _sendToSocket(ws, {
        'type': NetworkProtocol.typeJoinRejected,
        'reason': 'Match already in progress.',
      });
      ws.close();
      return null;
    }

    if (_sim.players.length >= NetworkProtocol.maxPlayers) {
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
    if (playerId.isEmpty || _sim.players.containsKey(playerId)) {
      playerId = _nextPlayerId();
    }

    final player = PlayerInfo(
      id: playerId,
      name: safeName,
      colorValue: colorValue,
      isHost: false,
    );

    _sim.players[playerId] = player;
    _sockets[playerId] = ws;
    _sim.inputs[playerId] = PlayerInputState();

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
      _sim.players.remove(playerId);
      _sockets.remove(playerId);
      _sim.inputs.remove(playerId);
      if (_sim.inGame) {
        _sim.evaluateMatchOutcome();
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
    _sim.updateInput(
      playerId,
      dx: (map['dx'] as num?)?.toDouble() ?? 0,
      dy: (map['dy'] as num?)?.toDouble() ?? 0,
      angle: (map['angle'] as num?)?.toDouble() ?? 0,
      flashlightOn: (map['flashlightOn'] as bool?) ?? true,
      isSprinting: (map['isSprinting'] as bool?) ?? false,
      isRescuing: (map['isRescuing'] as bool?) ?? false,
      isRepairing: (map['isRepairing'] as bool?) ?? false,
      interactTriggered: map['interactTriggered'] == true,
      lungeTriggered: map['lungeTriggered'] == true,
      bloodSenseTriggered: map['bloodSenseTriggered'] == true,
    );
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
    _sim.updateInput(
      _hostPlayerId,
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
    if (_sim.players.length < NetworkProtocol.minPlayersToStart) {
      return false;
    }

    _sim.startMatch(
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

    _broadcast({
      'type': NetworkProtocol.typeStartGame,
      'players': _serializedPlayers(),
      'fuseBoxes':
          _sim.fuseBoxes.map((b) => b.toJson()).toList(growable: false),
      'closets': _sim.closets.map((c) => c.toJson()).toList(growable: false),
      'slamDoors':
          _sim.slamDoors.map((d) => d.toJson()).toList(growable: false),
      'remainingSeconds': _sim.remainingSeconds,
      'phase': _sim.gamePhase,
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
    final p = _sim.players[playerId];
    if (p == null) return;
    _sim.players[playerId] = p.copyWith(x: x, y: y);
  }

  void _tickGame(double dt) {
    if (!_sim.inGame || _sim.gamePhase == NetworkProtocol.phaseEnded) return;
    _sim.tick(dt);
    if (_sim.gamePhase == NetworkProtocol.phaseEnded) {
      _gameLoopTimer?.cancel();
    }
    _broadcastGameState();
    onStateChanged();
  }

  void returnToLobby() {
    _gameLoopTimer?.cancel();
    _sim.resetToLobby();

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
      'gameStarted': _sim.inGame,
    });
  }

  void _broadcastGameState() {
    _broadcast({
      'type': NetworkProtocol.typeGameState,
      'players': _serializedPlayers(),
      'fuseBoxes':
          _sim.fuseBoxes.map((b) => b.toJson()).toList(growable: false),
      'closets': _sim.closets.map((c) => c.toJson()).toList(growable: false),
      'slamDoors':
          _sim.slamDoors.map((d) => d.toJson()).toList(growable: false),
      'remainingSeconds': _sim.remainingSeconds,
      'phase': _sim.gamePhase,
      'winner': _sim.winner,
    });
  }

  List<Map<String, dynamic>> _serializedPlayers() {
    return _sim.players.values.map((p) => p.toJson()).toList(growable: false);
  }

  void _broadcast(Map<String, dynamic> payload) {
    final encoded = jsonEncode(payload);
    for (final entry in _sockets.entries.toList()) {
      try {
        entry.value.add(encoded);
      } catch (_) {}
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
    _sim.players.clear();
    _sim.inputs.clear();

    _udpSocket?.close();
    _udpSocket = null;

    await _httpServer?.close(force: true);
    _httpServer = null;
    _sim.inGame = false;
  }
}
