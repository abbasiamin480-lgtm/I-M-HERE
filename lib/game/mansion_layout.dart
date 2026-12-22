import 'dart:math';
import 'dart:ui';

import '../models/map_objects.dart';

class MansionRoomZone {
  const MansionRoomZone({
    required this.name,
    required this.bounds,
    required this.floorColor,
    this.accentColor,
  });

  final String name;
  final Rect bounds;
  final Color floorColor;
  final Color? accentColor;
}

class MansionLayout {
  MansionLayout._();

  static const double width = 2000.0;
  static const double height = 1400.0;
  static const double wallThickness = 24.0;
  static const double playerRadius = 20.0;

  static const double survivorWalkSpeed = 220.0;
  static const double hunterWalkSpeed = survivorWalkSpeed * 1.1; // 242.0
  static const double sprintMultiplier = 1.45; // 319.0 (faster than Monster)
  static const double lungeSpeed = 560.0;
  static const double lungeDuration = 0.32;
  static const double lungeCooldown = 8.0;
  static const double bloodSenseDuration = 3.0;
  static const double bloodSenseCooldown = 18.0;
  static const double sprintNoiseRange = 640.0;
  static const double catchDistance = 48.0;

  static const double cageFirstDuration = 25.0;
  static const double cageRepeatDuration = 15.0;
  static const double rescueDuration = 2.5;
  static const double rescueRange = 84.0;
  static const double rescueInterruptRange = 88.0;
  static const double rescueBoostDuration = 1.5;
  static const double rescueBoostMultiplier = 1.35;

  static const double fuseRepairDuration = 3.5;
  static const double fuseInteractRange = 86.0;
  static const double closetInteractRange = 86.0;
  static const double doorInteractRange = 110.0;
  static const double doorSmashDuration = 1.5;
  static const double doorRecloseCooldown = 4.0;
  static const double proximityHeartbeatRange = 360.0;

  static const double maxStamina = 100.0;
  static const double staminaDrainPerSecond = 28.0;
  static const double staminaRegenWalkPerSecond = 16.0;
  static const double staminaRegenIdlePerSecond = 24.0;
  static const double staminaExhaustedThreshold = 15.0;

  static const List<MansionRoomZone> rooms = [
    MansionRoomZone(
      name: 'LIBRARY',
      bounds: Rect.fromLTWH(24, 24, 596, 596),
      floorColor: Color(0xFF17141A),
      accentColor: Color(0xFF33232D),
    ),
    MansionRoomZone(
      name: 'FOYER',
      bounds: Rect.fromLTWH(644, 24, 712, 596),
      floorColor: Color(0xFF1B171D),
      accentColor: Color(0xFF4A161A),
    ),
    MansionRoomZone(
      name: 'DINING HALL',
      bounds: Rect.fromLTWH(1380, 24, 596, 596),
      floorColor: Color(0xFF161820),
      accentColor: Color(0xFF312420),
    ),
    MansionRoomZone(
      name: 'CENTRAL HALLWAY',
      bounds: Rect.fromLTWH(24, 644, 1952, 136),
      floorColor: Color(0xFF12141C),
      accentColor: Color(0xFF2D1418),
    ),
    MansionRoomZone(
      name: 'KITCHEN',
      bounds: Rect.fromLTWH(24, 804, 696, 572),
      floorColor: Color(0xFF14191D),
      accentColor: Color(0xFF252D33),
    ),
    MansionRoomZone(
      name: 'LOWER GALLERY',
      bounds: Rect.fromLTWH(744, 804, 512, 572),
      floorColor: Color(0xFF14151E),
      accentColor: Color(0xFF2B222C),
    ),
    MansionRoomZone(
      name: 'BASEMENT STAIRS',
      bounds: Rect.fromLTWH(1280, 804, 696, 572),
      floorColor: Color(0xFF101116),
      accentColor: Color(0xFF3A1212),
    ),
  ];

  /// Thick structural walls with 140-160px doorways separating all rooms.
  static const List<Rect> structuralWalls = [
    // Outer mansion perimeter
    Rect.fromLTWH(0, 0, width, wallThickness),
    Rect.fromLTWH(0, height - wallThickness, width, wallThickness),
    Rect.fromLTWH(0, 0, wallThickness, height),
    Rect.fromLTWH(width - wallThickness, 0, wallThickness, height),

    // Library <-> Foyer divider (doorway y = 240..380)
    Rect.fromLTWH(620, 24, 24, 216),
    Rect.fromLTWH(620, 380, 24, 240),

    // Foyer <-> Dining Hall divider (doorway y = 240..380)
    Rect.fromLTWH(1356, 24, 24, 216),
    Rect.fromLTWH(1356, 380, 24, 240),

    // Top row <-> Central Hallway (doorways at x=250..410, 920..1080, 1590..1750)
    Rect.fromLTWH(24, 620, 226, 24),
    Rect.fromLTWH(410, 620, 510, 24),
    Rect.fromLTWH(1080, 620, 510, 24),
    Rect.fromLTWH(1750, 620, 226, 24),

    // Central Hallway <-> Bottom row (doorways at x=260..420, 920..1080, 1590..1750)
    Rect.fromLTWH(24, 780, 236, 24),
    Rect.fromLTWH(420, 780, 500, 24),
    Rect.fromLTWH(1080, 780, 510, 24),
    Rect.fromLTWH(1750, 780, 226, 24),

    // Kitchen <-> Lower Gallery divider (doorway y = 1020..1160)
    Rect.fromLTWH(720, 804, 24, 216),
    Rect.fromLTWH(720, 1160, 24, 216),

    // Lower Gallery <-> Basement Stairs divider (doorway y = 1020..1160)
    Rect.fromLTWH(1256, 804, 24, 216),
    Rect.fromLTWH(1256, 1160, 24, 216),
  ];

  /// Solid interior props / furniture that block movement & flashlight cones.
  static const List<Rect> interiorProps = [
    // Library bookshelves
    Rect.fromLTWH(160, 145, 220, 48),
    Rect.fromLTWH(160, 425, 220, 48),
    // Foyer grand table
    Rect.fromLTWH(930, 260, 140, 110),
    // Dining Hall long table
    Rect.fromLTWH(1560, 225, 240, 96),
    // Kitchen island
    Rect.fromLTWH(250, 1025, 220, 84),
    // Basement stairwell railing wall
    Rect.fromLTWH(1520, 1015, 240, 24),
  ];

  static final List<Rect> allSolidWalls = [
    ...structuralWalls,
    ...interiorProps,
  ];

  static const Rect basementStairwellRect = Rect.fromLTWH(1520, 1060, 240, 150);

  /// All players initially spawn in the Foyer during Phase 1 (ROAM).
  static const List<Offset> foyerSpawnPoints = [
    Offset(740, 120),
    Offset(1000, 110),
    Offset(1260, 120),
    Offset(740, 315),
    Offset(1260, 315),
    Offset(760, 505),
    Offset(1000, 505),
    Offset(1240, 505),
  ];

  static String roomNameAt(double x, double y) {
    final pos = Offset(x, y);
    for (final room in rooms) {
      if (room.bounds.contains(pos)) {
        return room.name;
      }
    }
    return 'CORRIDOR';
  }

  static List<FuseBoxState> createInitialFuseBoxes() => [
        const FuseBoxState(id: 'fuse_library', roomName: 'LIBRARY', x: 96, y: 295),
        const FuseBoxState(
          id: 'fuse_dining',
          roomName: 'DINING HALL',
          x: 1900,
          y: 295,
        ),
        const FuseBoxState(id: 'fuse_kitchen', roomName: 'KITCHEN', x: 96, y: 1120),
        const FuseBoxState(
          id: 'fuse_basement',
          roomName: 'BASEMENT STAIRS',
          x: 1900,
          y: 1180,
        ),
      ];

  static List<ClosetState> createInitialClosets() => [
        const ClosetState(id: 'closet_library', roomName: 'LIBRARY', x: 545, y: 92),
        const ClosetState(id: 'closet_foyer', roomName: 'FOYER', x: 1290, y: 550),
        const ClosetState(
          id: 'closet_dining',
          roomName: 'DINING HALL',
          x: 1455,
          y: 92,
        ),
        const ClosetState(id: 'closet_kitchen', roomName: 'KITCHEN', x: 645, y: 1300),
      ];

  static List<SlamDoorState> createInitialSlamDoors() => [
        const SlamDoorState(
          id: 'door_library',
          x: 250,
          y: 620,
          width: 160,
          height: 24,
        ),
        const SlamDoorState(
          id: 'door_foyer',
          x: 920,
          y: 620,
          width: 160,
          height: 24,
        ),
        const SlamDoorState(
          id: 'door_kitchen',
          x: 260,
          y: 780,
          width: 160,
          height: 24,
        ),
        const SlamDoorState(
          id: 'door_basement',
          x: 1590,
          y: 780,
          width: 160,
          height: 24,
        ),
      ];

  /// Resolves circle-vs-AABB collisions against all solid mansion walls and
  /// any currently closed Slam Doors.
  static Offset resolveCollisions(
    double px,
    double py, {
    List<Rect> extraClosedDoors = const [],
  }) {
    var x = px.clamp(
      wallThickness + playerRadius,
      width - wallThickness - playerRadius,
    );
    var y = py.clamp(
      wallThickness + playerRadius,
      height - wallThickness - playerRadius,
    );

    final colliders = extraClosedDoors.isEmpty
        ? allSolidWalls
        : <Rect>[...allSolidWalls, ...extraClosedDoors];

    for (var pass = 0; pass < 2; pass++) {
      for (final rect in colliders) {
        final closestX = x.clamp(rect.left, rect.right);
        final closestY = y.clamp(rect.top, rect.bottom);
        final dx = x - closestX;
        final dy = y - closestY;
        final distSq = dx * dx + dy * dy;

        if (distSq < playerRadius * playerRadius) {
          final dist = sqrt(distSq);
          if (dist > 0.0001) {
            final push = playerRadius - dist;
            x += (dx / dist) * push;
            y += (dy / dist) * push;
          } else {
            // Center inside rect: push out along shallowest axis.
            final leftPen = (x - rect.left).abs();
            final rightPen = (rect.right - x).abs();
            final topPen = (y - rect.top).abs();
            final bottomPen = (rect.bottom - y).abs();
            final minPen = [leftPen, rightPen, topPen, bottomPen].reduce(min);
            if (minPen == leftPen) {
              x = rect.left - playerRadius;
            } else if (minPen == rightPen) {
              x = rect.right + playerRadius;
            } else if (minPen == topPen) {
              y = rect.top - playerRadius;
            } else {
              y = rect.bottom + playerRadius;
            }
          }
        }
      }
    }

    return Offset(x, y);
  }

  /// Casts a 2D ray from [origin] along [angle] up to [maxDist], returning
  /// the closest hit point against nearby solid walls.
  static Offset castRay(
    Offset origin,
    double angle,
    double maxDist,
    List<Rect> candidateWalls,
  ) {
    final dx = cos(angle);
    final dy = sin(angle);
    var closestT = maxDist;

    for (final rect in candidateWalls) {
      final hitT = _intersectRayRect(origin.dx, origin.dy, dx, dy, rect);
      if (hitT != null && hitT < closestT) {
        closestT = hitT;
      }
    }

    return Offset(origin.dx + dx * closestT, origin.dy + dy * closestT);
  }

  static List<Rect> wallsNear(
    Offset origin,
    double radius, {
    List<Rect> extraClosedDoors = const [],
  }) {
    final query = Rect.fromCircle(center: origin, radius: radius + 40);
    final result = allSolidWalls
        .where((rect) => rect.overlaps(query))
        .toList();
    for (final door in extraClosedDoors) {
      if (door.overlaps(query)) {
        result.add(door);
      }
    }
    return result;
  }

  static double? _intersectRayRect(
    double ox,
    double oy,
    double dx,
    double dy,
    Rect rect,
  ) {
    final invDx = dx.abs() < 1e-8 ? 1e8 : 1.0 / dx;
    final invDy = dy.abs() < 1e-8 ? 1e8 : 1.0 / dy;

    final t1 = (rect.left - ox) * invDx;
    final t2 = (rect.right - ox) * invDx;
    final t3 = (rect.top - oy) * invDy;
    final t4 = (rect.bottom - oy) * invDy;

    final tMin = max(min(t1, t2), min(t3, t4));
    final tMax = min(max(t1, t2), max(t3, t4));

    if (tMax < 0 || tMin > tMax) return null;
    final hit = tMin >= 0 ? tMin : tMax;
    return hit >= 0 ? hit : null;
  }
}
