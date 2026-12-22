import 'dart:ui';

class FuseBoxState {
  const FuseBoxState({
    required this.id,
    required this.roomName,
    required this.x,
    required this.y,
    this.progress = 0.0,
    this.isRepaired = false,
  });

  final String id;
  final String roomName;
  final double x;
  final double y;
  final double progress;
  final bool isRepaired;

  FuseBoxState copyWith({
    double? progress,
    bool? isRepaired,
  }) {
    return FuseBoxState(
      id: id,
      roomName: roomName,
      x: x,
      y: y,
      progress: progress ?? this.progress,
      isRepaired: isRepaired ?? this.isRepaired,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'roomName': roomName,
      'x': x,
      'y': y,
      'progress': progress,
      'isRepaired': isRepaired,
    };
  }

  factory FuseBoxState.fromJson(Map<String, dynamic> json) {
    return FuseBoxState(
      id: json['id'] as String? ?? '',
      roomName: json['roomName'] as String? ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      isRepaired: json['isRepaired'] as bool? ?? false,
    );
  }
}

class ClosetState {
  const ClosetState({
    required this.id,
    required this.roomName,
    required this.x,
    required this.y,
    this.occupantId,
  });

  final String id;
  final String roomName;
  final double x;
  final double y;
  final String? occupantId;

  bool get isOccupied => occupantId != null && occupantId!.isNotEmpty;

  ClosetState copyWith({
    String? occupantId,
    bool clearOccupant = false,
  }) {
    return ClosetState(
      id: id,
      roomName: roomName,
      x: x,
      y: y,
      occupantId: clearOccupant ? null : (occupantId ?? this.occupantId),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'roomName': roomName,
      'x': x,
      'y': y,
      'occupantId': occupantId,
    };
  }

  factory ClosetState.fromJson(Map<String, dynamic> json) {
    return ClosetState(
      id: json['id'] as String? ?? '',
      roomName: json['roomName'] as String? ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      occupantId: json['occupantId'] as String?,
    );
  }
}

class SlamDoorState {
  const SlamDoorState({
    required this.id,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.isClosed = false,
    this.smashProgress = 0.0,
    this.recloseCooldown = 0.0,
  });

  final String id;
  final double x;
  final double y;
  final double width;
  final double height;
  final bool isClosed;
  final double smashProgress;
  final double recloseCooldown;

  Rect get rect => Rect.fromLTWH(x, y, width, height);
  Offset get center => Offset(x + width / 2, y + height / 2);

  SlamDoorState copyWith({
    bool? isClosed,
    double? smashProgress,
    double? recloseCooldown,
  }) {
    return SlamDoorState(
      id: id,
      x: x,
      y: y,
      width: width,
      height: height,
      isClosed: isClosed ?? this.isClosed,
      smashProgress: smashProgress ?? this.smashProgress,
      recloseCooldown: recloseCooldown ?? this.recloseCooldown,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'isClosed': isClosed,
      'smashProgress': smashProgress,
      'recloseCooldown': recloseCooldown,
    };
  }

  factory SlamDoorState.fromJson(Map<String, dynamic> json) {
    return SlamDoorState(
      id: json['id'] as String? ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      width: (json['width'] as num?)?.toDouble() ?? 160.0,
      height: (json['height'] as num?)?.toDouble() ?? 24.0,
      isClosed: json['isClosed'] as bool? ?? false,
      smashProgress: (json['smashProgress'] as num?)?.toDouble() ?? 0.0,
      recloseCooldown: (json['recloseCooldown'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
