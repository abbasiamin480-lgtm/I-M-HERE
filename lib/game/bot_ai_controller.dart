import 'dart:math';
import 'dart:ui' show Offset, Rect;

import '../models/map_objects.dart';
import '../models/player_info.dart';
import '../network/network_protocol.dart';
import 'mansion_layout.dart';
import 'mansion_pathfinder.dart';
import 'mansion_simulation.dart';

enum BotDifficulty {
  easy,
  normal,
  nightmare,
}

enum BotRolePreference {
  random,
  survivor,
  monster,
}

class _BotMemory {
  List<Offset> path = const [];
  Offset? targetGoal;
  double pathRefreshTimer = 0.0;
  double decisionTimer = 0.0;
  double roamSpreadTimer = 0.0;
  double closetHideTimer = 0.0;
  double closetCheckCooldown = 2.0;
  double monsterInvestigateTimer = 0.0;
  Offset? monsterLastSeenTarget;
  int patrolIndex = 0;
  double cageGuardTimer = 0.0;
  double antiCampCooldown = 0.0;
}

/// Smart AI controller for Offline vs Bots using Grid A* Pathfinding.
class BotAiController {
  BotAiController({
    required this.difficulty,
    Random? random,
  }) : _random = random ?? Random();

  final BotDifficulty difficulty;
  final Random _random;
  final Map<String, _BotMemory> _memory = {};

  static const List<Offset> _patrolPoints = [
    Offset(280, 280), // Library
    Offset(1000, 180), // Foyer North
    Offset(1680, 320), // Dining Hall
    Offset(1000, 710), // Central Hallway
    Offset(300, 1100), // Kitchen
    Offset(1000, 1080), // Lower Gallery
    Offset(1700, 1120), // Basement Stairs
  ];

  double get _decisionInterval {
    switch (difficulty) {
      case BotDifficulty.easy:
        return 0.42;
      case BotDifficulty.normal:
        return 0.18;
      case BotDifficulty.nightmare:
        return 0.08;
    }
  }

  double get _monsterSightRange {
    switch (difficulty) {
      case BotDifficulty.easy:
        return 320.0;
      case BotDifficulty.normal:
        return 450.0;
      case BotDifficulty.nightmare:
        return 600.0;
    }
  }

  double get _monsterHearingFactor {
    switch (difficulty) {
      case BotDifficulty.easy:
        return 0.65;
      case BotDifficulty.normal:
        return 0.9;
      case BotDifficulty.nightmare:
        return 1.15;
    }
  }

  double get _survivorDangerRange {
    switch (difficulty) {
      case BotDifficulty.easy:
        return 260.0;
      case BotDifficulty.normal:
        return 360.0;
      case BotDifficulty.nightmare:
        return 460.0;
    }
  }

  void reset() => _memory.clear();

  void updateBots(
    MansionSimulation sim,
    Set<String> botIds,
    double dt,
  ) {
    if (!sim.inGame || sim.gamePhase == NetworkProtocol.phaseEnded) return;
    if (sim.gamePhase == NetworkProtocol.phaseFreeze) return;

    final closedDoorRects = [
      for (final d in sim.slamDoors)
        if (d.isClosed) d.rect,
    ];

    PlayerInfo? monster;
    for (final p in sim.players.values) {
      if (p.isHunter && p.isAlive) {
        monster = p;
        break;
      }
    }

    var botIndex = 0;
    for (final botId in botIds) {
      final bot = sim.players[botId];
      if (bot == null || !bot.isAlive || bot.isCaged) continue;

      final mem = _memory.putIfAbsent(botId, () {
        final m = _BotMemory();
        m.patrolIndex = botIndex % _patrolPoints.length;
        m.decisionTimer = (botIndex % 3) * 0.04;
        return m;
      });
      botIndex++;

      mem.pathRefreshTimer = max(0.0, mem.pathRefreshTimer - dt);
      mem.decisionTimer = max(0.0, mem.decisionTimer - dt);
      mem.closetCheckCooldown = max(0.0, mem.closetCheckCooldown - dt);
      mem.antiCampCooldown = max(0.0, mem.antiCampCooldown - dt);

      if (bot.isHunter) {
        if (sim.gamePhase == NetworkProtocol.phaseHunt) {
          _updateMonsterBot(sim, bot, mem, closedDoorRects, dt);
        }
      } else {
        _updateSurvivorBot(
          sim,
          bot,
          botIndex,
          mem,
          monster,
          closedDoorRects,
          dt,
        );
      }
    }
  }

  void _updateSurvivorBot(
    MansionSimulation sim,
    PlayerInfo bot,
    int botIndex,
    _BotMemory mem,
    PlayerInfo? monster,
    List<Rect> closedDoorRects,
    double dt,
  ) {
    final pos = Offset(bot.x, bot.y);

    // 1. If currently hiding in a closet: wait until Monster leaves or time expires.
    if (bot.isHiding) {
      mem.closetHideTimer += dt;
      final monsterNear = monster != null &&
          (Offset(monster.x, monster.y) - pos).distance < 270.0;
      if (!monsterNear && mem.closetHideTimer > 2.2 ||
          mem.closetHideTimer > 6.5) {
        mem.closetHideTimer = 0.0;
        sim.updateInput(
          bot.id,
          dx: 0,
          dy: 0,
          angle: bot.angle,
          flashlightOn: true,
          isSprinting: false,
          interactTriggered: true,
        );
      } else {
        sim.updateInput(
          bot.id,
          dx: 0,
          dy: 0,
          angle: bot.angle,
          flashlightOn: false,
          isSprinting: false,
        );
      }
      return;
    }

    // 2. Phase 1 (ROAM) or Phase 3 (REVEAL): spread out across the mansion.
    if (sim.gamePhase == NetworkProtocol.phaseRoam ||
        sim.gamePhase == NetworkProtocol.phaseReveal) {
      if (mem.targetGoal == null || mem.roamSpreadTimer <= 0.0) {
        final targetPoint = _patrolPoints[
            (botIndex * 2 + _random.nextInt(2)) % _patrolPoints.length];
        mem.targetGoal = targetPoint;
        mem.roamSpreadTimer = 5.0;
      }
      mem.roamSpreadTimer -= dt;

      var shouldSprint = false;
      if (sim.gamePhase == NetworkProtocol.phaseReveal && monster != null) {
        final distM = (Offset(monster.x, monster.y) - pos).distance;
        if (distM < 340.0) {
          mem.targetGoal = _furthestSafePoint(pos, Offset(monster.x, monster.y));
          shouldSprint = bot.stamina > 25.0;
        }
      }

      _steerAlongPath(
        sim,
        bot,
        mem,
        mem.targetGoal!,
        closedDoorRects,
        avoidClosedDoors: true,
        sprint: shouldSprint,
      );
      return;
    }

    // 3. Phase 4 (HUNT)
    final monsterPos =
        monster != null ? Offset(monster.x, monster.y) : const Offset(-9999, -9999);
    final monsterDist = monster != null ? (monsterPos - pos).distance : 9999.0;
    final monsterVisible = monster != null &&
        monsterDist <= _survivorDangerRange &&
        _hasLineOfSight(pos, monsterPos, closedDoorRects);

    // 3a. Flee if Monster is close or visible
    if (monster != null &&
        (monsterDist <= _survivorDangerRange * 0.72 || monsterVisible)) {
      // Consider hiding in a nearby empty closet if Monster is not right on top of us
      if (monsterDist > 165.0 &&
          monsterDist < 340.0 &&
          difficulty != BotDifficulty.easy &&
          _random.nextDouble() < 0.08) {
        final closet = _nearestEmptyCloset(sim, pos, maxDist: 80.0);
        if (closet != null) {
          mem.closetHideTimer = 0.0;
          sim.updateInput(
            bot.id,
            dx: 0,
            dy: 0,
            angle: bot.angle,
            flashlightOn: false,
            isSprinting: false,
            interactTriggered: true,
          );
          return;
        }
      }

      // Slam open doorway behind us if chasing closely
      if (monsterDist > 90.0 && monsterDist < 240.0) {
        final door = _nearestClosableDoor(sim, pos, maxDist: 95.0);
        if (door != null &&
            (pos - monsterPos).distance < (door.center - monsterPos).distance) {
          sim.updateInput(
            bot.id,
            dx: 0,
            dy: 0,
            angle: bot.angle,
            flashlightOn: true,
            isSprinting: true,
            interactTriggered: true,
          );
          return;
        }
      }

      if (mem.decisionTimer <= 0.0 || mem.targetGoal == null) {
        mem.decisionTimer = _decisionInterval;
        mem.targetGoal = _furthestSafePoint(pos, monsterPos);
      }
      final wantSprint = bot.stamina > 18.0 && monsterDist < _survivorDangerRange;
      _steerAlongPath(
        sim,
        bot,
        mem,
        mem.targetGoal!,
        closedDoorRects,
        avoidClosedDoors: true,
        sprint: wantSprint,
      );
      return;
    }

    // 3b. Rescue trapped teammates from Cursed Cages
    final cagedTeammates = sim.players.values
        .where((p) => !p.isHunter && p.isAlive && p.isCaged && p.id != bot.id)
        .toList();
    if (cagedTeammates.isNotEmpty) {
      cagedTeammates.sort(
        (a, b) => (Offset(a.x, a.y) - pos)
            .distanceSquared
            .compareTo((Offset(b.x, b.y) - pos).distanceSquared),
      );
      final targetCaged = cagedTeammates.first;
      final cagedPos = Offset(targetCaged.x, targetCaged.y);
      final distToCaged = (cagedPos - pos).distance;

      // Don't suicide if Monster is standing directly inside interrupt range
      final monsterCamping = monster != null &&
          (monsterPos - cagedPos).distance <
              MansionLayout.rescueInterruptRange + 45.0;

      if (!monsterCamping) {
        if (distToCaged <= MansionLayout.rescueRange - 8.0) {
          final lookAngle = atan2(cagedPos.dy - pos.dy, cagedPos.dx - pos.dx);
          sim.updateInput(
            bot.id,
            dx: 0,
            dy: 0,
            angle: lookAngle,
            flashlightOn: true,
            isSprinting: false,
            isRescuing: true,
          );
          return;
        }

        _steerAlongPath(
          sim,
          bot,
          mem,
          cagedPos,
          closedDoorRects,
          avoidClosedDoors: true,
          sprint: bot.stamina > 35.0 && targetCaged.cageTimer < 14.0,
        );
        return;
      }
    }

    // 3c. Locate and repair unrepaired Fuse Boxes
    final unrepaired = sim.fuseBoxes.where((b) => !b.isRepaired).toList();
    if (unrepaired.isNotEmpty) {
      unrepaired.sort(
        (a, b) => (Offset(a.x, a.y) - pos)
            .distanceSquared
            .compareTo((Offset(b.x, b.y) - pos).distanceSquared),
      );
      // Slight spread so bots don't all pile on box #0 on Normal/Nightmare
      final pickIdx = (difficulty != BotDifficulty.easy && unrepaired.length > 1)
          ? (botIndex % (unrepaired.length < 2 ? unrepaired.length : 2))
          : 0;
      final chosenBox =
          (Offset(unrepaired.first.x, unrepaired.first.y) - pos).distance < 280.0
              ? unrepaired.first
              : unrepaired[pickIdx];
      final boxPos = Offset(chosenBox.x, chosenBox.y);
      final distToBox = (boxPos - pos).distance;

      if (distToBox <= MansionLayout.fuseInteractRange - 12.0) {
        final lookAngle = atan2(boxPos.dy - pos.dy, boxPos.dx - pos.dx);
        sim.updateInput(
          bot.id,
          dx: 0,
          dy: 0,
          angle: lookAngle,
          flashlightOn: true,
          isSprinting: false,
          isRepairing: true,
        );
        return;
      }

      _steerAlongPath(
        sim,
        bot,
        mem,
        boxPos,
        closedDoorRects,
        avoidClosedDoors: true,
        sprint: false,
      );
      return;
    }

    // Fallback patrol
    final fallback = _patrolPoints[botIndex % _patrolPoints.length];
    _steerAlongPath(
      sim,
      bot,
      mem,
      fallback,
      closedDoorRects,
      avoidClosedDoors: true,
      sprint: false,
    );
  }

  void _updateMonsterBot(
    MansionSimulation sim,
    PlayerInfo monster,
    _BotMemory mem,
    List<Rect> closedDoorRects,
    double dt,
  ) {
    final pos = Offset(monster.x, monster.y);
    mem.monsterInvestigateTimer = max(0.0, mem.monsterInvestigateTimer - dt);

    final freeSurvivors = sim.players.values
        .where((p) => !p.isHunter && p.isAlive && !p.isCaged && !p.isHiding)
        .toList();

    // 1. Check sight & hearing (and Blood Sense) on decision tick
    PlayerInfo? bestVisible;
    var bestVisibleDist = double.infinity;

    PlayerInfo? heardRunner;
    var bestHeardDist = double.infinity;

    for (final s in freeSurvivors) {
      final sPos = Offset(s.x, s.y);
      final dist = (sPos - pos).distance;

      final canSeeByBlood = monster.bloodSenseActive &&
          ((s.vx * s.vx + s.vy * s.vy) > 120.0 || s.isSprinting);
      final canSeeNormally = dist <= _monsterSightRange &&
          _hasLineOfSight(pos, sPos, closedDoorRects);

      if (canSeeNormally || canSeeByBlood) {
        if (dist < bestVisibleDist) {
          bestVisibleDist = dist;
          bestVisible = s;
        }
      }

      final noiseRange = MansionLayout.sprintNoiseRange * _monsterHearingFactor;
      if (s.isSprinting && dist <= noiseRange && dist < bestHeardDist) {
        bestHeardDist = dist;
        heardRunner = s;
      }
    }

    var triggerLunge = false;
    var triggerBloodSense = false;
    var triggerInteract = false;

    if (bestVisible != null) {
      final targetPos = Offset(bestVisible.x, bestVisible.y);
      mem.monsterLastSeenTarget = targetPos;
      mem.monsterInvestigateTimer = 3.5;

      // Use LUNGE during straight-ish chases
      if (monster.lungeCooldown <= 0.05 &&
          bestVisibleDist > 75.0 &&
          bestVisibleDist < 260.0 &&
          _hasLineOfSight(pos, targetPos, closedDoorRects)) {
        final lungeChance = difficulty == BotDifficulty.easy
            ? 0.25
            : (difficulty == BotDifficulty.normal ? 0.6 : 0.9);
        if (mem.decisionTimer <= 0.0 && _random.nextDouble() < lungeChance) {
          triggerLunge = true;
        }
      }

      _steerAlongPath(
        sim,
        monster,
        mem,
        targetPos,
        closedDoorRects,
        avoidClosedDoors: false,
        sprint: false,
        lungeTriggered: triggerLunge,
      );
      return;
    }

    // Heard sprint noise ripple
    if (heardRunner != null && mem.decisionTimer <= 0.0) {
      mem.monsterLastSeenTarget = Offset(heardRunner.x, heardRunner.y);
      mem.monsterInvestigateTimer = 4.0;
    }

    if (mem.decisionTimer <= 0.0) {
      mem.decisionTimer = _decisionInterval;

      // Trigger BLOOD SENSE on cooldown when searching for prey
      if (monster.bloodSenseCooldown <= 0.05 &&
          freeSurvivors.isNotEmpty &&
          (difficulty != BotDifficulty.easy || _random.nextDouble() < 0.35)) {
        triggerBloodSense = true;
      }

      // Check nearby closets occasionally (especially on Normal/Nightmare)
      if (mem.closetCheckCooldown <= 0.0) {
        for (final closet in sim.closets) {
          final distC = (Offset(closet.x, closet.y) - pos).distance;
          if (distC <= MansionLayout.closetInteractRange - 6.0) {
            final checkChance = difficulty == BotDifficulty.easy
                ? 0.25
                : (difficulty == BotDifficulty.normal ? 0.55 : 0.85);
            if (_random.nextDouble() < checkChance) {
              triggerInteract = true;
              mem.closetCheckCooldown = 5.0;
            }
            break;
          }
        }
      }
    }

    // Anti-camp: if Monster is hovering near a caged survivor too long, patrol away
    final nearCaged = sim.players.values.any(
      (p) =>
          !p.isHunter &&
          p.isAlive &&
          p.isCaged &&
          (Offset(p.x, p.y) - pos).distance < 190.0,
    );
    if (nearCaged) {
      mem.cageGuardTimer += dt;
      if (mem.cageGuardTimer > 2.2 && mem.antiCampCooldown <= 0.0) {
        mem.cageGuardTimer = 0.0;
        mem.antiCampCooldown = 6.0;
        mem.monsterLastSeenTarget = null;
        mem.patrolIndex = (mem.patrolIndex + 2) % _patrolPoints.length;
      }
    } else {
      mem.cageGuardTimer = 0.0;
    }

    // Choose patrol or investigation destination
    Offset goal;
    if (mem.monsterLastSeenTarget != null && mem.monsterInvestigateTimer > 0.0) {
      goal = mem.monsterLastSeenTarget!;
      if ((goal - pos).distance < 48.0) {
        mem.monsterLastSeenTarget = null;
        mem.monsterInvestigateTimer = 0.0;
      }
    } else {
      // Patrol between unrepaired fuse boxes, closets, and room hubs
      final patrolTargets = <Offset>[
        for (final b in sim.fuseBoxes)
          if (!b.isRepaired) Offset(b.x, b.y),
        ..._patrolPoints,
      ];
      goal = patrolTargets[mem.patrolIndex % patrolTargets.length];
      if ((goal - pos).distance < 65.0) {
        mem.patrolIndex = (mem.patrolIndex + 1) % patrolTargets.length;
        goal = patrolTargets[mem.patrolIndex % patrolTargets.length];
      }
    }

    _steerAlongPath(
      sim,
      monster,
      mem,
      goal,
      closedDoorRects,
      avoidClosedDoors: false,
      sprint: false,
      bloodSenseTriggered: triggerBloodSense,
      interactTriggered: triggerInteract,
    );
  }

  void _steerAlongPath(
    MansionSimulation sim,
    PlayerInfo bot,
    _BotMemory mem,
    Offset goal,
    List<Rect> closedDoorRects, {
    required bool avoidClosedDoors,
    required bool sprint,
    bool lungeTriggered = false,
    bool bloodSenseTriggered = false,
    bool interactTriggered = false,
  }) {
    final pos = Offset(bot.x, bot.y);
    final goalMoved = mem.targetGoal == null ||
        (mem.targetGoal! - goal).distance > 60.0;

    if (mem.path.isEmpty || mem.pathRefreshTimer <= 0.0 || goalMoved) {
      mem.targetGoal = goal;
      mem.path = MansionPathfinder.instance.findPath(
        pos,
        goal,
        closedDoors: closedDoorRects,
        avoidClosedDoors: avoidClosedDoors,
      );
      mem.pathRefreshTimer = 0.35;
    }

    while (mem.path.length > 1 && (mem.path.first - pos).distance < 34.0) {
      mem.path.removeAt(0);
    }

    final nextPoint = mem.path.isNotEmpty ? mem.path.first : goal;
    final delta = nextPoint - pos;
    final dist = delta.distance;

    var dx = 0.0;
    var dy = 0.0;
    var angle = bot.angle;
    if (dist > 4.0) {
      dx = delta.dx / dist;
      dy = delta.dy / dist;
      angle = atan2(dy, dx);
    }

    sim.updateInput(
      bot.id,
      dx: dx,
      dy: dy,
      angle: angle,
      flashlightOn: true,
      isSprinting: sprint,
      lungeTriggered: lungeTriggered,
      bloodSenseTriggered: bloodSenseTriggered,
      interactTriggered: interactTriggered,
    );
  }

  Offset _furthestSafePoint(Offset botPos, Offset dangerPos) {
    Offset best = _patrolPoints.first;
    var bestScore = -double.infinity;
    for (final p in _patrolPoints) {
      final dDanger = (p - dangerPos).distance;
      final dBot = (p - botPos).distance;
      final score = dDanger - dBot * 0.25;
      if (score > bestScore) {
        bestScore = score;
        best = p;
      }
    }
    return best;
  }

  ClosetState? _nearestEmptyCloset(
    MansionSimulation sim,
    Offset pos, {
    required double maxDist,
  }) {
    ClosetState? best;
    var bestDistSq = maxDist * maxDist;
    for (final c in sim.closets) {
      if (c.isOccupied) continue;
      final dx = c.x - pos.dx;
      final dy = c.y - pos.dy;
      final dSq = dx * dx + dy * dy;
      if (dSq <= bestDistSq) {
        bestDistSq = dSq;
        best = c;
      }
    }
    return best;
  }

  SlamDoorState? _nearestClosableDoor(
    MansionSimulation sim,
    Offset pos, {
    required double maxDist,
  }) {
    SlamDoorState? best;
    var bestDistSq = maxDist * maxDist;
    for (final d in sim.slamDoors) {
      if (d.isClosed || d.recloseCooldown > 0.0) continue;
      final dx = d.center.dx - pos.dx;
      final dy = d.center.dy - pos.dy;
      final dSq = dx * dx + dy * dy;
      if (dSq <= bestDistSq) {
        bestDistSq = dSq;
        best = d;
      }
    }
    return best;
  }

  bool _hasLineOfSight(
    Offset from,
    Offset to,
    List<Rect> closedDoorRects,
  ) {
    final delta = to - from;
    final dist = delta.distance;
    if (dist < 1.0) return true;
    final angle = atan2(delta.dy, delta.dx);
    final walls = MansionLayout.wallsNear(
      from,
      dist,
      extraClosedDoors: closedDoorRects,
    );
    final hit = MansionLayout.castRay(from, angle, dist, walls);
    return (hit - from).distance >= dist - 8.0;
  }
}
