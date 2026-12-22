import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

  RawDatagramSocket? _discoverySocket;
  Timer? _pruneTimer;
  WebSocket? _socket;

  final Map<String, DiscoveredRoom> _rooms = {};
  List<PlayerInfo> _players = [];
  List<FuseBoxState> _fuseBoxes = [];
  List<ClosetState> _closets = [];
  List<SlamDoorState> _slamDoors = [];
  String _playerId = '';
  String _connectedHostIp = '';
  double _remainingSeconds = NetworkProtocol.roamDurationSeconds;
  String _gamePhase = NetworkProtocol.phaseLobby;
  String _winner = '';

  List<DiscoveredRoom> get rooms =>
      _rooms.values.toList(growable: false)
        ..sort((a, b) => a.hostName.compareTo(b.hostName));
  List<PlayerInfo> get players => _players;
  List<FuseBoxState> get fuseBoxes => _fuseBoxes;
  List<ClosetState> get closets => _closets;
  List<SlamDoorState> get slamDoors => _slamDoors;
  String get playerId => _playerId;
  String get connectedHostIp => _connectedHostIp;
  double get remainingSeconds => _remainingSeconds;
  String get gamePhase => _gamePhase;
  String get winner => _winner;
  bool get isConnected => _socket != null;

  Future<void> startDiscovery() async {
    await stopDiscovery();
    _rooms.clear();
    onRoomsChanged();

    try {
      _discoverySocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        NetworkProtocol.udpDiscoveryPort,
        reuseAddress: true,
      );
      _discoverySocket!.broadcastEnabled = true;

      _discoverySocket!.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = _discoverySocket?.receive();
        if (datagram == null) return;
        _handleDiscoveryPacket(datagram);
      });

      _pruneTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        final now = DateTime.now();
        final before = _rooms.length;
        _rooms.removeWhere(
          (_, room) => now.difference(room.lastSeen).inSeconds > 4,
        );
        if (_rooms.length != before) {
          onRoomsChanged();
        }
      });
    } catch (e) {
      debugPrint('UDP discovery bind failed: $e');
    }
  }

  void _handleDiscoveryPacket(Datagram datagram) {
    try {
      final raw = utf8.decode(datagram.data);
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['magic'] != NetworkProtocol.discoveryMagic) return;

      final room = DiscoveredRoom.fromJson(
        map,
        fallbackIp: datagram.address.address,
      );
      _rooms[room.hostIp] = room;
      onRoomsChanged();
    } catch (_) {
      // Ignore malformed UDP packets on the network.
    }
  }

  Future<void> stopDiscovery() async {
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _discoverySocket?.close();
    _discoverySocket = null;
  }

  Future<void> connect({
    required String hostIp,
    required String playerName,
    required int colorValue,
    int port = NetworkProtocol.webSocketPort,
  }) async {
    await disconnect(silent: true);

    final cleanIp = hostIp.trim();
    _connectedHostIp = cleanIp;

    try {
      final ws = await WebSocket.connect('ws://$cleanIp:$port/ws')
          .timeout(const Duration(seconds: 5));
      _socket = ws;

      ws.listen(
        (dynamic raw) {
          if (raw is! String) return;
          _handleServerMessage(raw);
        },
        onDone: () {
          if (_socket != null) {
            _socket = null;
            onDisconnected();
          }
        },
        onError: (Object error) {
          _socket = null;
          onError('Connection lost: $error');
        },
        cancelOnError: true,
      );

      ws.add(
        jsonEncode({
          'type': NetworkProtocol.typeJoinRequest,
          'name': playerName.trim().isEmpty ? 'Survivor' : playerName.trim(),
          'colorValue': colorValue,
        }),
      );
    } catch (e) {
      _socket = null;
      onError('Could not connect to $cleanIp:$port ($e)');
    }
  }

  void _handleServerMessage(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final type = map['type'] as String? ?? '';

      switch (type) {
        case NetworkProtocol.typeJoinAccepted:
          _playerId = map['playerId'] as String? ?? '';
          _connectedHostIp = (map['hostIp'] as String?) ?? _connectedHostIp;
          _players = _parsePlayers(map['players']);
          _gamePhase = 'lobby';
          onConnectedToLobby();
          onStateChanged();
          break;

        case NetworkProtocol.typeJoinRejected:
          final reason = map['reason'] as String? ?? 'Join rejected by host.';
          disconnect(silent: true);
          onError(reason);
          break;

        case NetworkProtocol.typeLobbyState:
          _players = _parsePlayers(map['players']);
          _connectedHostIp = (map['hostIp'] as String?) ?? _connectedHostIp;
          onStateChanged();
          break;

        case NetworkProtocol.typeStartGame:
          _players = _parsePlayers(map['players']);
          _parseMapObjects(map);
          _remainingSeconds =
              (map['remainingSeconds'] as num?)?.toDouble() ??
                  NetworkProtocol.roamDurationSeconds;
          _gamePhase = map['phase'] as String? ?? NetworkProtocol.phaseRoam;
          _winner = '';
          onGameStarted();
          onStateChanged();
          break;

        case NetworkProtocol.typeGameState:
          _players = _parsePlayers(map['players']);
          _parseMapObjects(map);
          _remainingSeconds =
              (map['remainingSeconds'] as num?)?.toDouble() ??
                  _remainingSeconds;
          _gamePhase = map['phase'] as String? ?? _gamePhase;
          _winner = map['winner'] as String? ?? '';
          onStateChanged();
          break;

        case NetworkProtocol.typeReturnToLobby:
          _players = _parsePlayers(map['players']);
          _gamePhase = 'lobby';
          _winner = '';
          onReturnedToLobby();
          onStateChanged();
          break;
      }
    } catch (e) {
      debugPrint('Client parse error: $e');
    }
  }

  void _parseMapObjects(Map<String, dynamic> map) {
    final rawBoxes = map['fuseBoxes'];
    if (rawBoxes is List) {
      _fuseBoxes = rawBoxes
          .whereType<Map<String, dynamic>>()
          .map(FuseBoxState.fromJson)
          .toList(growable: false);
    }
    final rawClosets = map['closets'];
    if (rawClosets is List) {
      _closets = rawClosets
          .whereType<Map<String, dynamic>>()
          .map(ClosetState.fromJson)
          .toList(growable: false);
    }
    final rawDoors = map['slamDoors'];
    if (rawDoors is List) {
      _slamDoors = rawDoors
          .whereType<Map<String, dynamic>>()
          .map(SlamDoorState.fromJson)
          .toList(growable: false);
    }
  }

  List<PlayerInfo> _parsePlayers(dynamic rawList) {
    if (rawList is! List) return _players;
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(PlayerInfo.fromJson)
        .toList(growable: false);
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
  }) {
    final ws = _socket;
    if (ws == null || _playerId.isEmpty) return;

    try {
      ws.add(
        jsonEncode({
          'type': NetworkProtocol.typePlayerInput,
          'playerId': _playerId,
          'dx': dx,
          'dy': dy,
          'angle': angle,
          'flashlightOn': flashlightOn,
          'isSprinting': isSprinting,
          'isRescuing': isRescuing,
          'isRepairing': isRepairing,
          'interactTriggered': interactTriggered,
          'lungeTriggered': lungeTriggered,
          'bloodSenseTriggered': bloodSenseTriggered,
        }),
      );
    } catch (_) {}
  }

  Future<void> disconnect({bool silent = false}) async {
    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _players = [];
    _playerId = '';
    if (!silent) {
      onStateChanged();
    }
  }
}
