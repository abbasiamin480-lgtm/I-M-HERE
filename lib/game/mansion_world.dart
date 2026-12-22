import 'dart:math';

import 'package:flame/components.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/horror_theme.dart';
import '../models/player_info.dart';
import '../network/network_controller.dart';
import 'mansion_layout.dart';

class MansionWorld extends World {
  MansionWorld({required this.controller});

  final NetworkController controller;
  String? loadError;

  final Map<String, PlayerActor> _actors = {};
  FogOfWarComponent? _fogComponent;
  _MonsterRipplesComponent? _ripplesComponent;
  _CageAlertIndicatorsComponent? _cageIndicatorsComponent;

  PlayerActor? get localActor => _actors[controller.localPlayerId];

  PlayerActor? get cameraActor {
    final targetId = controller.cameraTargetPlayer?.id;
    if (targetId != null && _actors.containsKey(targetId)) {
      return _actors[targetId];
    }
    return localActor;
  }

  Iterable<PlayerActor> get actors => _actors.values;
  FogOfWarComponent? get fogComponent => _fogComponent;

  @override
  Future<void> onLoad() async {
    try {
      await super.onLoad();

      await add(_MansionFloorComponent());
      await add(_MansionWallsComponent());
      await add(_MansionInteractablesComponent(controller: controller));

      _fogComponent = FogOfWarComponent(worldRef: this);
      await add(_fogComponent!);

      _ripplesComponent = _MonsterRipplesComponent(worldRef: this);
      await add(_ripplesComponent!);

      _cageIndicatorsComponent = _CageAlertIndicatorsComponent(worldRef: this);
      await add(_cageIndicatorsComponent!);

      syncPlayers(controller.players);
    } catch (e, st) {
      loadError = 'MansionWorld.onLoad failed: $e';
      debugPrint('[MansionWorld] onLoad error: $e\n$st');
    }
  }

  void syncPlayers(List<PlayerInfo> players) {
    final activeIds = players.map((p) => p.id).toSet();
    for (final id in _actors.keys.toList()) {
      if (!activeIds.contains(id)) {
        _actors.remove(id)?.removeFromParent();
      }
    }

    for (final player in players) {
      final existing = _actors[player.id];
      if (existing == null) {
        final actor = PlayerActor(
          player: player,
          isLocal: player.id == controller.localPlayerId,
        );
        _actors[player.id] = actor;
        add(actor);
      } else {
        existing.applyNetworkSnapshot(player);
      }
    }
  }
}

class _MansionFloorComponent extends Component {
  @override
  int get priority => 0;

  @override
  void render(Canvas canvas) {
    const outer = Rect.fromLTWH(0, 0, MansionLayout.width, MansionLayout.height);
    canvas.drawRect(outer, Paint()..color = const Color(0xFF0A0B0F));

    for (final room in MansionLayout.rooms) {
      canvas.drawRect(room.bounds, Paint()..color = room.floorColor);

      final plankPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..strokeWidth = 1.1;

      if (room.name == 'KITCHEN') {
        for (double x = room.bounds.left; x <= room.bounds.right; x += 48) {
          canvas.drawLine(
            Offset(x, room.bounds.top),
            Offset(x, room.bounds.bottom),
            plankPaint,
          );
        }
        for (double y = room.bounds.top; y <= room.bounds.bottom; y += 48) {
          canvas.drawLine(
            Offset(room.bounds.left, y),
            Offset(room.bounds.right, y),
            plankPaint,
          );
        }
      } else {
        for (double y = room.bounds.top; y <= room.bounds.bottom; y += 34) {
          canvas.drawLine(
            Offset(room.bounds.left, y),
            Offset(room.bounds.right, y),
            plankPaint,
          );
        }
      }

      if (room.accentColor != null) {
        final rug = room.bounds.deflate(72);
        if (rug.width > 60 && rug.height > 60) {
          canvas.drawRect(
            rug,
            Paint()..color = room.accentColor!.withValues(alpha: 0.48),
          );
          canvas.drawRect(
            rug,
            Paint()
              ..color = HorrorColors.flashlightAmber.withValues(alpha: 0.16)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      }

      final labelPainter = TextPainter(
        text: TextSpan(
          text: room.name,
          style: TextStyle(
            fontFamily: HorrorPalette.hudFont,
            fontSize: 22,
            letterSpacing: 3.0,
            color: HorrorColors.boneWhite.withValues(alpha: 0.26),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      labelPainter.paint(
        canvas,
        Offset(
          room.bounds.center.dx - labelPainter.width / 2,
          room.bounds.top + 28,
        ),
      );
    }

    const stairRect = MansionLayout.basementStairwellRect;
    canvas.drawRect(stairRect, Paint()..color = const Color(0xFF060609));
    for (var i = 0; i < 8; i++) {
      final stepX = stairRect.left + i * (stairRect.width / 8);
      final shade = 0.22 - i * 0.025;
      canvas.drawRect(
        Rect.fromLTWH(
          stepX,
          stairRect.top,
          stairRect.width / 8 - 2,
          stairRect.height,
        ),
        Paint()..color = HorrorColors.ashGrey.withValues(alpha: max(0.03, shade)),
      );
    }
    canvas.drawRect(
      stairRect,
      Paint()
        ..color = HorrorColors.bloodCrimson.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }
}

class _MansionWallsComponent extends Component {
  @override
  int get priority => 3;

  @override
  void render(Canvas canvas) {
    final wallFill = Paint()..color = const Color(0xFF5C627D);
    final wallTrim = Paint()
      ..color = const Color(0xFF8E95B8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;

    for (final wall in MansionLayout.structuralWalls) {
      canvas.drawRect(wall, wallFill);
      canvas.drawRect(wall, wallTrim);
    }

    final propFill = Paint()..color = const Color(0xFF3E2B2A);
    final propTrim = Paint()
      ..color = const Color(0xFF8D6557)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    for (final prop in MansionLayout.interiorProps) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(prop, const Radius.circular(4)),
        propFill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(prop, const Radius.circular(4)),
        propTrim,
      );
    }
  }
}

class _MansionInteractablesComponent extends Component {
  _MansionInteractablesComponent({required this.controller});

  final NetworkController controller;
  double _elapsed = 0.0;

  @override
  int get priority => 4;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
  }

  @override
  void render(Canvas canvas) {
    // 1. Slam Doors
    for (final door in controller.slamDoors) {
      if (door.isClosed) {
        canvas.drawRect(
          door.rect,
          Paint()..color = const Color(0xFF3A1F18),
        );
        canvas.drawRect(
          door.rect,
          Paint()
            ..color = HorrorColors.glowingEmber.withValues(alpha: 0.75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
        if (door.smashProgress > 0.0) {
          canvas.drawRect(
            Rect.fromLTWH(
              door.rect.left,
              door.rect.top - 10,
              door.rect.width * door.smashProgress.clamp(0.0, 1.0),
              5,
            ),
            Paint()..color = HorrorColors.glowingEmber,
          );
        }
      } else {
        // Open doorway threshold markers
        final markerPaint = Paint()
          ..color = HorrorColors.flashlightAmber.withValues(alpha: 0.35)
          ..strokeWidth = 2;
        canvas.drawRect(
          Rect.fromLTWH(door.rect.left, door.rect.top, 12, door.rect.height),
          markerPaint,
        );
        canvas.drawRect(
          Rect.fromLTWH(
            door.rect.right - 12,
            door.rect.top,
            12,
            door.rect.height,
          ),
          markerPaint,
        );
      }
    }

    // 2. Hiding Closets
    for (final closet in controller.closets) {
      final rect = Rect.fromCenter(
        center: Offset(closet.x, closet.y),
        width: 48,
        height: 38,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = const Color(0xFF4D352B),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()
          ..color = const Color(0xFFA0745A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
      // Wooden wardrobe door split & slats
      canvas.drawLine(
        Offset(closet.x, rect.top + 3),
        Offset(closet.x, rect.bottom - 3),
        Paint()
          ..color = const Color(0xFF120C0A)
          ..strokeWidth = 2.0,
      );
    }

    // 3. Fuse Boxes
    final pulse = 0.5 + 0.5 * sin(_elapsed * 5.0);
    for (final box in controller.fuseBoxes) {
      final rect = Rect.fromCenter(
        center: Offset(box.x, box.y),
        width: 34,
        height: 42,
      );
      final statusColor = box.isRepaired
          ? const Color(0xFF7ED957)
          : HorrorColors.flashlightAmber;

      canvas.drawCircle(
        Offset(box.x, box.y),
        28 + pulse * 4,
        Paint()
          ..color = statusColor.withValues(
            alpha: box.isRepaired ? 0.18 : 0.14 + 0.1 * pulse,
          ),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = const Color(0xFF1D2330),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()
          ..color = statusColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );

      // Indicator LED
      canvas.drawCircle(
        Offset(box.x, box.y - 8),
        5,
        Paint()
          ..color = box.isRepaired
              ? const Color(0xFF7ED957)
              : HorrorColors.glowingEmber,
      );

      // Saved repair progress bar
      if (!box.isRepaired && box.progress > 0.0) {
        canvas.drawRect(
          Rect.fromLTWH(box.x - 18, box.y + 26, 36, 5),
          Paint()..color = HorrorColors.pitchBlack,
        );
        canvas.drawRect(
          Rect.fromLTWH(
            box.x - 18,
            box.y + 26,
            36 * box.progress.clamp(0.0, 1.0),
            5,
          ),
          Paint()..color = HorrorColors.flashlightAmber,
        );
      }
    }
  }
}

class PlayerActor extends PositionComponent {
  PlayerActor({
    required this.player,
    required this.isLocal,
  })  : _targetPos = Vector2(player.x, player.y),
        _targetVel = Vector2(player.vx, player.vy),
        _targetAngle = player.angle,
        _renderAngle = player.angle,
        super(
          position: Vector2(player.x, player.y),
          anchor: Anchor.center,
        );

  PlayerInfo player;
  final bool isLocal;

  final Vector2 _targetPos;
  final Vector2 _targetVel;
  double _targetAngle;
  double _renderAngle;
  double _animTime = 0.0;

  double get renderAngle => _renderAngle;

  @override
  int get priority => 6;

  void applyNetworkSnapshot(PlayerInfo updated) {
    player = updated;
    _targetPos.setValues(updated.x, updated.y);
    _targetVel.setValues(updated.vx, updated.vy);
    _targetAngle = updated.angle;

    if (position.distanceTo(_targetPos) > 180.0) {
      position.setFrom(_targetPos);
      _renderAngle = _targetAngle;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _animTime += dt;

    final predictedTarget = _targetPos + _targetVel * 0.025;
    final posAlpha = (dt * 16.0).clamp(0.0, 1.0);
    position.lerp(predictedTarget, posAlpha);

    final angleAlpha = (dt * 18.0).clamp(0.0, 1.0);
    _renderAngle = _lerpAngle(_renderAngle, _targetAngle, angleAlpha);
  }

  double _lerpAngle(double a, double b, double t) {
    var diff = (b - a) % (2 * pi);
    if (diff > pi) diff -= 2 * pi;
    if (diff < -pi) diff += 2 * pi;
    return a + diff * t;
  }

  @override
  void render(Canvas canvas) {
    if (!player.isAlive) {
      final crossPaint = Paint()
        ..color = HorrorColors.bloodCrimson.withValues(alpha: 0.7)
        ..strokeWidth = 3.2;
      canvas.drawLine(const Offset(-11, -11), const Offset(11, 11), crossPaint);
      canvas.drawLine(const Offset(11, -11), const Offset(-11, 11), crossPaint);
      return;
    }

    if (player.isHiding) {
      return;
    }

    if (player.isHunter) {
      _renderMonster(canvas);
    } else {
      _renderSurvivor(canvas);
    }
  }

  void _renderMonster(Canvas canvas) {
    const monsterRadius = 28.0;
    final pulse = 0.5 + 0.5 * sin(_animTime * 6.0);
    final auraRadius =
        monsterRadius + (player.isLunging ? 20.0 : 12.0) + pulse * 5.0;

    canvas.drawCircle(
      Offset.zero,
      auraRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            HorrorColors.glowingEmber.withValues(
              alpha: player.isLunging ? 0.55 : 0.34,
            ),
            HorrorColors.bloodCrimson.withValues(alpha: 0.16),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: Offset.zero, radius: auraRadius),
        ),
    );

    final shadowPath = Path();
    const spikeCount = 10;
    for (var i = 0; i < spikeCount * 2; i++) {
      final theta = (i / (spikeCount * 2)) * 2 * pi + _animTime * 1.4;
      final r = i.isEven
          ? monsterRadius + 6.0 + 3.5 * sin(_animTime * 8 + i)
          : monsterRadius - 3.5;
      final px = cos(theta) * r;
      final py = sin(theta) * r;
      if (i == 0) {
        shadowPath.moveTo(px, py);
      } else {
        shadowPath.lineTo(px, py);
      }
    }
    shadowPath.close();

    canvas.drawPath(shadowPath, Paint()..color = const Color(0xFF0A0408));
    canvas.drawPath(
      shadowPath,
      Paint()
        ..color = HorrorColors.bloodCrimson.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final forward = Offset(cos(_renderAngle), sin(_renderAngle));
    final side = Offset(-forward.dy, forward.dx);
    final leftEye = forward * 12.0 + side * 7.5;
    final rightEye = forward * 12.0 - side * 7.5;

    final eyeGlow = Paint()
      ..color = HorrorColors.glowingEmber.withValues(alpha: 0.55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(leftEye, 6.0, eyeGlow);
    canvas.drawCircle(rightEye, 6.0, eyeGlow);

    final eyeCore = Paint()..color = const Color(0xFFFF6E66);
    canvas.drawCircle(leftEye, 3.6, eyeCore);
    canvas.drawCircle(rightEye, 3.6, eyeCore);

    _drawNameplate(
      canvas,
      text: '${player.name} [MONSTER]',
      color: HorrorColors.glowingEmber,
      yOffset: -monsterRadius - 22,
    );
  }

  void _renderSurvivor(Canvas canvas) {
    final baseColor = Color(player.colorValue);

    if (player.hasSpeedBoost) {
      canvas.drawCircle(
        Offset.zero,
        MansionLayout.playerRadius + 11,
        Paint()..color = HorrorColors.flashlightAmber.withValues(alpha: 0.28),
      );
    }

    canvas.drawCircle(
      Offset.zero,
      MansionLayout.playerRadius + (player.isSprinting ? 7 : 4),
      Paint()
        ..color = baseColor.withValues(alpha: player.isSprinting ? 0.34 : 0.22),
    );

    canvas.drawCircle(
      Offset.zero,
      MansionLayout.playerRadius,
      Paint()..color = baseColor,
    );
    canvas.drawCircle(
      Offset.zero,
      MansionLayout.playerRadius,
      Paint()
        ..color = HorrorColors.pitchBlack
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    canvas.drawCircle(
      Offset(cos(_renderAngle) * 12, sin(_renderAngle) * 12),
      4.8,
      Paint()..color = HorrorColors.pitchBlack,
    );

    if (player.isCaged) {
      _renderCursedCage(canvas);
      _drawNameplate(
        canvas,
        text: '${player.name} [${player.cageTimer.ceil()}s]',
        color: HorrorColors.glowingEmber,
        yOffset: -48,
      );
    } else {
      _drawNameplate(
        canvas,
        text: player.name,
        color: HorrorColors.boneWhite,
        yOffset: -MansionLayout.playerRadius - 18,
      );
    }
  }

  void _renderCursedCage(Canvas canvas) {
    final pulse = 0.5 + 0.5 * sin(_animTime * 7.0);
    const cageRadius = 33.0;

    canvas.drawCircle(
      Offset.zero,
      cageRadius + 6,
      Paint()
        ..color =
            HorrorColors.bloodCrimson.withValues(alpha: 0.25 + 0.15 * pulse),
    );
    canvas.drawCircle(
      Offset.zero,
      cageRadius,
      Paint()
        ..color = HorrorColors.glowingEmber.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    final cageRect = Rect.fromCircle(center: Offset.zero, radius: 26);
    final barPaint = Paint()
      ..color = HorrorColors.glowingEmber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8;
    canvas.drawRect(cageRect, barPaint);
    for (var x = -14.0; x <= 14.0; x += 14.0) {
      canvas.drawLine(
        Offset(x, cageRect.top),
        Offset(x, cageRect.bottom),
        barPaint,
      );
    }

    if (player.rescueProgress > 0.0) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: cageRadius + 8),
        -pi / 2,
        2 * pi * player.rescueProgress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = HorrorColors.flashlightAmber
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _drawNameplate(
    Canvas canvas, {
    required String text,
    required Color color,
    required double yOffset,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: HorrorPalette.hudFont,
          fontSize: 12,
          color: color,
          backgroundColor: HorrorColors.pitchBlack.withValues(alpha: 0.65),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(canvas, Offset(-textPainter.width / 2, yOffset));
  }
}

class FogOfWarComponent extends Component {
  FogOfWarComponent({required this.worldRef});

  final MansionWorld worldRef;

  static const double _darkExtent = 3000.0;
  static const double _personalGlowRadius = 78.0;
  static const double _closetPeepholeRadius = 54.0;
  static const double _flashlightRange = 270.0;
  static const double _hunterFlashlightRange = 255.0;
  static const double _flashlightHalfAngle = 0.34;
  static const double _hunterFlashlightHalfAngle = 0.38;

  @override
  int get priority => 1000;

  @override
  void render(Canvas canvas) {
    final actor = worldRef.cameraActor;
    if (actor == null || !actor.isMounted) return;

    final origin = Offset(actor.position.x, actor.position.y);
    final angle = actor.renderAngle;
    final isHiding = actor.player.isHiding;
    final flashlightOn =
        actor.player.flashlightOn && actor.player.isAlive && !isHiding;
    final isHunter = actor.player.isHunter;
    final activeRange = isHunter ? _hunterFlashlightRange : _flashlightRange;
    final activeHalfAngle =
        isHunter ? _hunterFlashlightHalfAngle : _flashlightHalfAngle;

    final closedDoorRects = [
      for (final d in worldRef.controller.slamDoors)
        if (d.isClosed) d.rect,
    ];

    final glowRadius = isHiding ? _closetPeepholeRadius : _personalGlowRadius;
    final nearbyForGlow = MansionLayout.wallsNear(
      origin,
      glowRadius,
      extraClosedDoors: closedDoorRects,
    );
    final glowPoly = _buildRadialVisibilityPath(
      origin: origin,
      radius: glowRadius,
      steps: 40,
      walls: nearbyForGlow,
    );

    Path? conePoly;
    if (flashlightOn) {
      final nearbyForCone = MansionLayout.wallsNear(
        origin,
        activeRange,
        extraClosedDoors: closedDoorRects,
      );
      conePoly = _buildConeVisibilityPath(
        origin: origin,
        angle: angle,
        halfAngle: activeHalfAngle,
        range: activeRange,
        steps: 46,
        walls: nearbyForCone,
      );
    }

    final lightCutoutPath = conePoly != null
        ? Path.combine(PathOperation.union, glowPoly, conePoly)
        : glowPoly;

    // 1. Warm subtle beam tint inside the flashlight cone (BlendMode.srcOver).
    if (conePoly != null) {
      final tintColor =
          isHunter ? HorrorColors.glowingEmber : HorrorColors.flashlightAmber;
      canvas.drawPath(
        conePoly,
        Paint()
          ..blendMode = BlendMode.srcOver
          ..shader = RadialGradient(
            colors: [
              tintColor.withValues(alpha: isHunter ? 0.16 : 0.14),
              tintColor.withValues(alpha: 0.03),
              Colors.transparent,
            ],
            stops: const [0.0, 0.65, 1.0],
          ).createShader(
            Rect.fromCircle(center: origin, radius: activeRange),
          ),
      );
    }

    // 2. Soft edge vignette inside the illuminated area (transparent center -> black edge)
    //    so the center around player/cone is 100% clear on all Android GPUs.
    if (conePoly == null) {
      canvas.drawPath(
        glowPoly,
        Paint()
          ..blendMode = BlendMode.srcOver
          ..shader = RadialGradient(
            colors: [
              Colors.transparent,
              Color(isHiding ? 0x88000000 : 0x55000000),
              const Color(0xFF000000),
            ],
            stops: const [0.0, 0.50, 1.0],
          ).createShader(
            Rect.fromCircle(center: origin, radius: glowRadius),
          ),
      );
    } else {
      canvas.drawPath(
        conePoly,
        Paint()
          ..blendMode = BlendMode.srcOver
          ..shader = RadialGradient(
            colors: const [
              Colors.transparent,
              Color(0x1E000000),
              Color(0x99000000),
              Color(0xFF000000),
            ],
            stops: const [0.0, 0.52, 0.85, 1.0],
          ).createShader(
            Rect.fromCircle(center: origin, radius: activeRange),
          ),
      );

      final rearGlowOnly =
          Path.combine(PathOperation.difference, glowPoly, conePoly);
      canvas.drawPath(
        rearGlowOnly,
        Paint()
          ..blendMode = BlendMode.srcOver
          ..shader = RadialGradient(
            colors: const [
              Colors.transparent,
              Color(0x55000000),
              Color(0xFF000000),
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(
            Rect.fromCircle(center: origin, radius: glowRadius),
          ),
      );
    }

    // 3. Solid 100% opaque #000000 darkness in world space outside lightCutoutPath
    //    via PathOperation.difference (zero saveLayer, zero BlendMode.dstOut).
    final fullDarkRect = Rect.fromLTWH(
      origin.dx - _darkExtent,
      origin.dy - _darkExtent,
      _darkExtent * 2,
      _darkExtent * 2,
    );
    final fullRectPath = Path()..addRect(fullDarkRect);
    final darknessPath = Path.combine(
      PathOperation.difference,
      fullRectPath,
      lightCutoutPath,
    );

    canvas.drawPath(
      darknessPath,
      Paint()
        ..color = const Color(0xFF000000)
        ..style = PaintingStyle.fill
        ..blendMode = BlendMode.srcOver,
    );
  }

  Path _buildRadialVisibilityPath({
    required Offset origin,
    required double radius,
    required int steps,
    required List<Rect> walls,
  }) {
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * 2 * pi;
      final hit = MansionLayout.castRay(origin, theta, radius, walls);
      if (i == 0) {
        path.moveTo(hit.dx, hit.dy);
      } else {
        path.lineTo(hit.dx, hit.dy);
      }
    }
    path.close();
    return path;
  }

  Path _buildConeVisibilityPath({
    required Offset origin,
    required double angle,
    required double halfAngle,
    required double range,
    required int steps,
    required List<Rect> walls,
  }) {
    final path = Path()..moveTo(origin.dx, origin.dy);
    final start = angle - halfAngle;
    final sweep = halfAngle * 2;
    for (var i = 0; i <= steps; i++) {
      final theta = start + (i / steps) * sweep;
      final hit = MansionLayout.castRay(origin, theta, range, walls);
      path.lineTo(hit.dx, hit.dy);
    }
    path.close();
    return path;
  }
}

class _MonsterRipplesComponent extends Component {
  _MonsterRipplesComponent({required this.worldRef});

  final MansionWorld worldRef;
  double _elapsed = 0.0;

  @override
  int get priority => 1010;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
  }

  @override
  void render(Canvas canvas) {
    final monsterActor = worldRef.localActor;
    if (monsterActor == null ||
        !monsterActor.player.isHunter ||
        !monsterActor.player.isAlive) {
      return;
    }

    final bloodSense = monsterActor.player.bloodSenseActive;
    final monsterPos = monsterActor.position;

    for (final actor in worldRef.actors) {
      final p = actor.player;
      if (p.isHunter || !p.isAlive || p.isCaged || p.isHiding) continue;

      final speedSq = p.vx * p.vx + p.vy * p.vy;
      final isMoving = speedSq > 120.0;
      final dist = monsterPos.distanceTo(actor.position);

      final showByBloodSense = bloodSense && (isMoving || p.isSprinting);
      final showBySprintNoise =
          p.isSprinting && dist <= MansionLayout.sprintNoiseRange;

      if (!showByBloodSense && !showBySprintNoise) continue;

      final maxRadius = showByBloodSense ? 84.0 : 56.0;
      final ringCount = showByBloodSense ? 3 : 2;
      final baseColor = showByBloodSense
          ? HorrorColors.glowingEmber
          : HorrorColors.bloodCrimson;

      for (var i = 0; i < ringCount; i++) {
        final phase = (_elapsed * 1.4 + i / ringCount) % 1.0;
        final radius = 14.0 + phase * maxRadius;
        final alpha = (1.0 - phase) * (showByBloodSense ? 0.85 : 0.55);

        canvas.drawCircle(
          Offset(actor.position.x, actor.position.y),
          radius,
          Paint()
            ..color = baseColor.withValues(alpha: alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = showByBloodSense ? 3.0 : 2.0,
        );
      }

      if (dist > 210.0) {
        final dirAngle = atan2(
          actor.position.y - monsterPos.y,
          actor.position.x - monsterPos.x,
        );
        const indicatorDist = 175.0;
        final arcRect = Rect.fromCircle(
          center: Offset(monsterPos.x, monsterPos.y),
          radius: indicatorDist,
        );
        final pulseAlpha = 0.45 + 0.4 * sin(_elapsed * 7.0);
        canvas.drawArc(
          arcRect,
          dirAngle - 0.14,
          0.28,
          false,
          Paint()
            ..color = HorrorColors.glowingEmber.withValues(
              alpha: showByBloodSense ? pulseAlpha : pulseAlpha * 0.65,
            )
            ..style = PaintingStyle.stroke
            ..strokeWidth = showByBloodSense ? 5.0 : 3.2
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }
}

class _CageAlertIndicatorsComponent extends Component {
  _CageAlertIndicatorsComponent({required this.worldRef});

  final MansionWorld worldRef;
  double _elapsed = 0.0;

  @override
  int get priority => 1020;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
  }

  @override
  void render(Canvas canvas) {
    final viewer = worldRef.cameraActor;
    if (viewer == null || viewer.player.isHunter || !viewer.player.isAlive) {
      return;
    }

    final pulse = 0.55 + 0.45 * sin(_elapsed * 7.5);
    final viewerPos = viewer.position;

    for (final actor in worldRef.actors) {
      final p = actor.player;
      if (p.id == viewer.player.id || p.isHunter || !p.isAlive || !p.isCaged) {
        continue;
      }

      final delta = actor.position - viewerPos;
      final dist = delta.length;
      final angle = atan2(delta.y, delta.x);

      canvas.drawCircle(
        Offset(actor.position.x, actor.position.y),
        38 + pulse * 10,
        Paint()
          ..color = HorrorColors.glowingEmber.withValues(alpha: 0.45 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );

      final markerDist = min(dist, 165.0);
      if (dist > 60.0) {
        final markerCenter = Offset(
          viewerPos.x + cos(angle) * markerDist,
          viewerPos.y + sin(angle) * markerDist,
        );

        _drawSkullBeacon(canvas, markerCenter, angle, pulse);
      }
    }
  }

  void _drawSkullBeacon(
    Canvas canvas,
    Offset center,
    double angle,
    double pulse,
  ) {
    canvas.drawCircle(
      center,
      16,
      Paint()
        ..color = HorrorColors.bloodCrimson.withValues(alpha: 0.65 * pulse),
    );
    canvas.drawCircle(
      center,
      16,
      Paint()
        ..color = HorrorColors.glowingEmber.withValues(alpha: pulse)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final tip = Offset(
      center.dx + cos(angle) * 23,
      center.dy + sin(angle) * 23,
    );
    final left = Offset(
      center.dx + cos(angle - 0.35) * 16,
      center.dy + sin(angle - 0.35) * 16,
    );
    final right = Offset(
      center.dx + cos(angle + 0.35) * 16,
      center.dy + sin(angle + 0.35) * 16,
    );
    final arrow = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    canvas.drawPath(arrow, Paint()..color = HorrorColors.glowingEmber);

    final skullPaint = Paint()..color = HorrorColors.boneWhite;
    canvas.drawCircle(Offset(center.dx, center.dy - 1.5), 6.2, skullPaint);
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 4.5),
        width: 7.0,
        height: 4.5,
      ),
      skullPaint,
    );
    final eyePaint = Paint()..color = HorrorColors.bloodCrimson;
    canvas.drawCircle(Offset(center.dx - 2.2, center.dy - 1.5), 1.6, eyePaint);
    canvas.drawCircle(Offset(center.dx + 2.2, center.dy - 1.5), 1.6, eyePaint);
  }
}
