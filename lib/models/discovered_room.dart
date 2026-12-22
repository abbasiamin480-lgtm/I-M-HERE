class DiscoveredRoom {
  const DiscoveredRoom({
    required this.roomName,
    required this.hostName,
    required this.hostIp,
    required this.port,
    required this.playerCount,
    required this.maxPlayers,
    required this.lastSeen,
  });

  final String roomName;
  final String hostName;
  final String hostIp;
  final int port;
  final int playerCount;
  final int maxPlayers;
  final DateTime lastSeen;

  Map<String, dynamic> toJson() {
    return {
      'roomName': roomName,
      'hostName': hostName,
      'hostIp': hostIp,
      'port': port,
      'playerCount': playerCount,
      'maxPlayers': maxPlayers,
    };
  }

  factory DiscoveredRoom.fromJson(
    Map<String, dynamic> json, {
    required String fallbackIp,
  }) {
    final ip = (json['hostIp'] as String?)?.trim();
    return DiscoveredRoom(
      roomName: json['roomName'] as String? ?? 'Dark Manor',
      hostName: json['hostName'] as String? ?? 'Host',
      hostIp: (ip != null && ip.isNotEmpty) ? ip : fallbackIp,
      port: json['port'] as int? ?? 8080,
      playerCount: json['playerCount'] as int? ?? 1,
      maxPlayers: json['maxPlayers'] as int? ?? 8,
      lastSeen: DateTime.now(),
    );
  }
}
