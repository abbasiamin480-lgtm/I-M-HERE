class PlayerInfo {
  const PlayerInfo({
    required this.id,
    required this.name,
    required this.colorValue,
    this.isHost = false,
    this.isHunter = false,
    this.isAlive = true,
    this.isCaged = false,
    this.isHiding = false,
    this.hidingClosetId,
    this.cageTimer = 0.0,
    this.rescueCount = 0,
    this.rescueProgress = 0.0,
    this.hasSpeedBoost = false,
    this.flashlightOn = true,
    this.isSprinting = false,
    this.isLunging = false,
    this.bloodSenseActive = false,
    this.stamina = 100.0,
    this.lungeCooldown = 0.0,
    this.bloodSenseCooldown = 0.0,
    this.x = 0.0,
    this.y = 0.0,
    this.vx = 0.0,
    this.vy = 0.0,
    this.angle = 0.0,
  });

  final String id;
  final String name;
  final int colorValue;
  final bool isHost;
  final bool isHunter;
  final bool isAlive;
  final bool isCaged;
  final bool isHiding;
  final String? hidingClosetId;
  final double cageTimer;
  final int rescueCount;
  final double rescueProgress;
  final bool hasSpeedBoost;
  final bool flashlightOn;
  final bool isSprinting;
  final bool isLunging;
  final bool bloodSenseActive;
  final double stamina;
  final double lungeCooldown;
  final double bloodSenseCooldown;
  final double x;
  final double y;
  final double vx;
  final double vy;
  final double angle;

  PlayerInfo copyWith({
    String? id,
    String? name,
    int? colorValue,
    bool? isHost,
    bool? isHunter,
    bool? isAlive,
    bool? isCaged,
    bool? isHiding,
    String? hidingClosetId,
    bool clearHidingCloset = false,
    double? cageTimer,
    int? rescueCount,
    double? rescueProgress,
    bool? hasSpeedBoost,
    bool? flashlightOn,
    bool? isSprinting,
    bool? isLunging,
    bool? bloodSenseActive,
    double? stamina,
    double? lungeCooldown,
    double? bloodSenseCooldown,
    double? x,
    double? y,
    double? vx,
    double? vy,
    double? angle,
  }) {
    return PlayerInfo(
      id: id ?? this.id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      isHost: isHost ?? this.isHost,
      isHunter: isHunter ?? this.isHunter,
      isAlive: isAlive ?? this.isAlive,
      isCaged: isCaged ?? this.isCaged,
      isHiding: isHiding ?? this.isHiding,
      hidingClosetId: clearHidingCloset
          ? null
          : (hidingClosetId ?? this.hidingClosetId),
      cageTimer: cageTimer ?? this.cageTimer,
      rescueCount: rescueCount ?? this.rescueCount,
      rescueProgress: rescueProgress ?? this.rescueProgress,
      hasSpeedBoost: hasSpeedBoost ?? this.hasSpeedBoost,
      flashlightOn: flashlightOn ?? this.flashlightOn,
      isSprinting: isSprinting ?? this.isSprinting,
      isLunging: isLunging ?? this.isLunging,
      bloodSenseActive: bloodSenseActive ?? this.bloodSenseActive,
      stamina: stamina ?? this.stamina,
      lungeCooldown: lungeCooldown ?? this.lungeCooldown,
      bloodSenseCooldown: bloodSenseCooldown ?? this.bloodSenseCooldown,
      x: x ?? this.x,
      y: y ?? this.y,
      vx: vx ?? this.vx,
      vy: vy ?? this.vy,
      angle: angle ?? this.angle,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'colorValue': colorValue,
      'isHost': isHost,
      'isHunter': isHunter,
      'isAlive': isAlive,
      'isCaged': isCaged,
      'isHiding': isHiding,
      'hidingClosetId': hidingClosetId,
      'cageTimer': cageTimer,
      'rescueCount': rescueCount,
      'rescueProgress': rescueProgress,
      'hasSpeedBoost': hasSpeedBoost,
      'flashlightOn': flashlightOn,
      'isSprinting': isSprinting,
      'isLunging': isLunging,
      'bloodSenseActive': bloodSenseActive,
      'stamina': stamina,
      'lungeCooldown': lungeCooldown,
      'bloodSenseCooldown': bloodSenseCooldown,
      'x': x,
      'y': y,
      'vx': vx,
      'vy': vy,
      'angle': angle,
    };
  }

  factory PlayerInfo.fromJson(Map<String, dynamic> json) {
    return PlayerInfo(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Survivor',
      colorValue: json['colorValue'] as int? ?? 0xFFFFD580,
      isHost: json['isHost'] as bool? ?? false,
      isHunter: json['isHunter'] as bool? ?? false,
      isAlive: json['isAlive'] as bool? ?? true,
      isCaged: json['isCaged'] as bool? ?? false,
      isHiding: json['isHiding'] as bool? ?? false,
      hidingClosetId: json['hidingClosetId'] as String?,
      cageTimer: (json['cageTimer'] as num?)?.toDouble() ?? 0.0,
      rescueCount: json['rescueCount'] as int? ?? 0,
      rescueProgress: (json['rescueProgress'] as num?)?.toDouble() ?? 0.0,
      hasSpeedBoost: json['hasSpeedBoost'] as bool? ?? false,
      flashlightOn: json['flashlightOn'] as bool? ?? true,
      isSprinting: json['isSprinting'] as bool? ?? false,
      isLunging: json['isLunging'] as bool? ?? false,
      bloodSenseActive: json['bloodSenseActive'] as bool? ?? false,
      stamina: (json['stamina'] as num?)?.toDouble() ?? 100.0,
      lungeCooldown: (json['lungeCooldown'] as num?)?.toDouble() ?? 0.0,
      bloodSenseCooldown:
          (json['bloodSenseCooldown'] as num?)?.toDouble() ?? 0.0,
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      vx: (json['vx'] as num?)?.toDouble() ?? 0.0,
      vy: (json['vy'] as num?)?.toDouble() ?? 0.0,
      angle: (json['angle'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
