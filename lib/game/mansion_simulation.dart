import 'dart:math';
import 'dart:ui' show Rect;

import '../models/map_objects.dart';
import '../models/player_info.dart';
import '../network/network_protocol.dart';
import 'mansion_layout.dart';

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

/// Shared authoritative simulation for both Local Multiplayer (`HostServer`)
/// and Offline vs Bots (`OfflineBotMatch`).
class MansionSimulation {
  MansionSimulation({Random? random}) : _random = random ?? Random();

  final Random _random;

  final Map<String, PlayerInfo> players = {};
  final Map<String, PlayerInputState> inputs = {};
  final Set<String> _exhaustedPlayers = {};
  final Map<String, double> _lungeTimers = {};
  final Map<String, double> _bloodSenseTimers = {};
  final Map<String, double> _speedBoostTimers = {};
  final Map<String, double> _cageGraceTimers = {};

  List<FuseBoxState> fuseBoxes = MansionLayout.createInitialFuseBoxes();
  List<ClosetState> closets = MansionLayout.createInitialClosets();
  List<SlamDoorState> slamDoors = MansionLayout.createInitialSlamDoors();

  double _roamDuration = NetworkProtocol.roamDurationSeconds;
  double _freezeDuration = NetworkProtocol.freezeDurationSeconds;
  double _revealDuration = NetworkProtocol.revealDurationSeconds;
  double _huntDuration = NetworkProtocol.huntDurationSeconds;
  double _cageFirstDuration = MansionLayout.cageFirstDuration;
  double _cageRepeatDuration = MansionLayout.cageRepeatDuration;
  double _rescueDuration = MansionLayout.rescueDuration;
  double _fuseRepairDuration = MansionLayout.fuseRepairDuration;
  double _doorSmashDuration = MansionLayout.doorSmashDuration;

  bool inGame = false;
  double remainingSeconds = NetworkProtocol.roamDurationSeconds;
  String gamePhase = NetworkProtocol.phaseLobby;
  String winner = '';
  String? _forcedMonsterId;
  Set<String> _excludedMonsterIds = {};

  List<PlayerInfo> get playerList => players.values.toList(growable: false);

  void startMatch({
    double? roamSeconds,
    double? freezeSeconds,
    double? revealSeconds,
    double? huntSeconds,
    double? cageFirstSeconds,
    double? cageRepeatSeconds,
    double? rescueDurationSeconds,
    double? fuseRepairSeconds,
    double? doorSmashSeconds,
    String? forcedMonsterId,
    Set<String>? excludedMonsterIds,
  }) {
    _roamDuration = roamSeconds ?? NetworkProtocol.roamDurationSeconds;
    _freezeDuration = freezeSeconds ?? NetworkProtocol.freezeDurationSeconds;
    _revealDuration = revealSeconds ?? NetworkProtocol.revealDurationSeconds;
    _huntDuration = huntSeconds ?? NetworkProtocol.huntDurationSeconds;
    _cageFirstDuration = cageFirstSeconds ?? MansionLayout.cageFirstDuration;
    _cageRepeatDuration = cageRepeatSeconds ?? MansionLayout.cageRepeatDuration;
    _rescueDuration = rescueDurationSeconds ?? MansionLayout.rescueDuration;
    _fuseRepairDuration = fuseRepairSeconds ?? MansionLayout.fuseRepairDuration;
    _doorSmashDuration = doorSmashSeconds ?? MansionLayout.doorSmashDuration;
    _forcedMonsterId = forcedMonsterId;
    _excludedMonsterIds = excludedMonsterIds ?? {};

    final ids = players.keys.toList();
    _exhaustedPlayers.clear();
    _lungeTimers.clear();
    _bloodSenseTimers.clear();
    _speedBoostTimers.clear();
    _cageGraceTimers.clear();

    fuseBoxes = MansionLayout.createInitialFuseBoxes();
    closets = MansionLayout.createInitialClosets();
    slamDoors = MansionLayout.createInitialSlamDoors();

    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      final spawn = MansionLayout
          .foyerSpawnPoints[i % MansionLayout.foyerSpawnPoints.length];
      final current = players[id]!;
      players[id] = current.copyWith(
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
      inputs[id] = PlayerInputState();
    }

    inGame = true;
    remainingSeconds = _roamDuration;
    gamePhase = NetworkProtocol.phaseRoam;
    winner = '';
  }

  void resetToLobby() {
    inGame = false;
    gamePhase = NetworkProtocol.phaseLobby;
    winner = '';
    remainingSeconds = NetworkProtocol.roamDurationSeconds;
    _lungeTimers.clear();
    _bloodSenseTimers.clear();
    _speedBoostTimers.clear();
    _cageGraceTimers.clear();
    _exhaustedPlayers.clear();
    fuseBoxes = MansionLayout.createInitialFuseBoxes();
    closets = MansionLayout.createInitialClosets();
    slamDoors = MansionLayout.createInitialSlamDoors();

    for (final entry in players.entries.toList()) {
      players[entry.key] = entry.value.copyWith(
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
  }

  void updateInput(
    String playerId, {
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
    final input = inputs[playerId];
    if (input == null) return;
    input
      ..dx = dx.clamp(-1.0, 1.0)
      ..dy = dy.clamp(-1.0, 1.0)
      ..angle = angle
      ..flashlightOn = flashlightOn
      ..isSprinting = isSprinting
      ..isRescuing = isRescuing
      ..isRepairing = isRepairing;
    if (interactTriggered) input.interactTriggered = true;
    if (lungeTriggered) input.lungeTriggered = true;
    if (bloodSenseTriggered) input.bloodSenseTriggered = true;
  }

  void tick(double dt) {
    if (!inGame || gamePhase == NetworkProtocol.phaseEnded) return;

    remainingSeconds = max(0.0, remainingSeconds - dt);

    if (gamePhase == NetworkProtocol.phaseRoam && remainingSeconds <= 1e-6) {
      gamePhase = NetworkProtocol.phaseFreeze;
      remainingSeconds = _freezeDuration;
    } else if (gamePhase == NetworkProtocol.phaseFreeze &&
        remainingSeconds <= 1e-6) {
      _assignMonster();
      gamePhase = NetworkProtocol.phaseReveal;
      remainingSeconds = _revealDuration;
    } else if (gamePhase == NetworkProtocol.phaseReveal &&
        remainingSeconds <= 1e-6) {
      gamePhase = NetworkProtocol.phaseHunt;
      remainingSeconds = _huntDuration;
    }

    for (final entry in players.entries.toList()) {
      final id = entry.key;
      final player = entry.value;
      if (!player.isAlive) continue;

      final input = inputs[id];
      if (input == null) continue;

      if (player.isCaged) {
        final nextCageTimer = max(0.0, player.cageTimer - dt);
        if (nextCageTimer <= 0.0) {
          players[id] = player.copyWith(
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
          players[id] = player.copyWith(
            cageTimer: nextCageTimer,
            vx: 0,
            vy: 0,
            isSprinting: false,
            hasSpeedBoost: false,
          );
        }
        continue;
      }

      final isLockedByPhase = gamePhase == NetworkProtocol.phaseFreeze ||
          (gamePhase == NetworkProtocol.phaseReveal && player.isHunter);

      if (isLockedByPhase) {
        input
          ..lungeTriggered = false
          ..bloodSenseTriggered = false
          ..interactTriggered = false
          ..isRescuing = false
          ..isRepairing = false;
        players[id] = player.copyWith(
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

      final latestPlayer = players[id]!;
      if (!latestPlayer.isAlive || latestPlayer.isCaged) continue;

      if (latestPlayer.isHiding) {
        players[id] = latestPlayer.copyWith(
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
    if (gamePhase == NetworkProtocol.phaseHunt) {
      _tickFuseBoxes(dt);
      _tickRescues(dt);
      _checkHunterTags();
    }
    evaluateMatchOutcome();
  }

  List<Rect> _closedDoorRects() {
    return [
      for (final d in slamDoors)
        if (d.isClosed) d.rect,
    ];
  }

  void _handleInteractAction(String playerId) {
    final player = players[playerId];
    if (player == null || !player.isAlive || player.isCaged) return;

    if (player.isHunter) {
      if (gamePhase != NetworkProtocol.phaseHunt) return;
      for (var i = 0; i < closets.length; i++) {
        final closet = closets[i];
        final dx = player.x - closet.x;
        final dy = player.y - closet.y;
        if (dx * dx + dy * dy <=
            MansionLayout.closetInteractRange *
                MansionLayout.closetInteractRange) {
          if (closet.isOccupied) {
            final occupantId = closet.occupantId!;
            closets[i] = closet.copyWith(clearOccupant: true);
            final victim = players[occupantId];
            if (victim != null && victim.isAlive) {
              final cageTime = victim.rescueCount == 0
                  ? _cageFirstDuration
                  : _cageRepeatDuration;
              players[occupantId] = victim.copyWith(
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

    if (player.isHiding) {
      for (var i = 0; i < closets.length; i++) {
        final closet = closets[i];
        if (closet.id == player.hidingClosetId ||
            closet.occupantId == playerId) {
          closets[i] = closet.copyWith(clearOccupant: true);
          break;
        }
      }
      players[playerId] = player.copyWith(
        isHiding: false,
        clearHidingCloset: true,
        flashlightOn: true,
      );
      return;
    }

    for (var i = 0; i < closets.length; i++) {
      final closet = closets[i];
      if (closet.isOccupied) continue;
      final dx = player.x - closet.x;
      final dy = player.y - closet.y;
      if (dx * dx + dy * dy <=
          MansionLayout.closetInteractRange *
              MansionLayout.closetInteractRange) {
        closets[i] = closet.copyWith(occupantId: playerId);
        players[playerId] = player.copyWith(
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

    for (var i = 0; i < slamDoors.length; i++) {
      final door = slamDoors[i];
      final dx = player.x - door.center.dx;
      final dy = player.y - door.center.dy;
      if (dx * dx + dy * dy <=
          MansionLayout.doorInteractRange *
              MansionLayout.doorInteractRange) {
        if (!door.isClosed && door.recloseCooldown > 0.0) {
          return;
        }
        final nextClosed = !door.isClosed;
        slamDoors[i] = door.copyWith(
          isClosed: nextClosed,
          smashProgress: 0.0,
        );
        if (nextClosed) {
          for (final entry in players.entries.toList()) {
            final p = entry.value;
            if (!p.isAlive || p.isHiding) continue;
            final nudged = MansionLayout.resolveCollisions(
              p.x,
              p.y,
              extraClosedDoors: [door.rect],
            );
            if (nudged.dx != p.x || nudged.dy != p.y) {
              players[entry.key] = p.copyWith(x: nudged.dx, y: nudged.dy);
            }
          }
        }
        return;
      }
    }
  }

  void _tickSlamDoors(double dt) {
    PlayerInfo? monster;
    for (final p in players.values) {
      if (p.isHunter && p.isAlive) {
        monster = p;
        break;
      }
    }

    for (var i = 0; i < slamDoors.length; i++) {
      final door = slamDoors[i];
      final nextCooldown = max(0.0, door.recloseCooldown - dt);

      if (!door.isClosed) {
        if (nextCooldown != door.recloseCooldown || door.smashProgress != 0.0) {
          slamDoors[i] = door.copyWith(
            recloseCooldown: nextCooldown,
            smashProgress: 0.0,
          );
        }
        continue;
      }

      var monsterSmashing = false;
      if (monster != null && gamePhase == NetworkProtocol.phaseHunt) {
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
          slamDoors[i] = door.copyWith(
            isClosed: false,
            smashProgress: 0.0,
            recloseCooldown: MansionLayout.doorRecloseCooldown,
          );
        } else {
          slamDoors[i] = door.copyWith(
            smashProgress: nextSmash,
            recloseCooldown: nextCooldown,
          );
        }
      } else if (door.smashProgress != 0.0 ||
          nextCooldown != door.recloseCooldown) {
        slamDoors[i] = door.copyWith(
          smashProgress: 0.0,
          recloseCooldown: nextCooldown,
        );
      }
    }
  }

  void _tickFuseBoxes(double dt) {
    for (var i = 0; i < fuseBoxes.length; i++) {
      final box = fuseBoxes[i];
      if (box.isRepaired) continue;

      var repairers = 0;
      for (final p in players.values) {
        if (p.isHunter || !p.isAlive || p.isCaged || p.isHiding) continue;
        final input = inputs[p.id];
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
        final nextProgress = min(
          1.0,
          box.progress + (dt / _fuseRepairDuration) * min(2, repairers),
        );
        fuseBoxes[i] = box.copyWith(
          progress: nextProgress,
          isRepaired: nextProgress >= 1.0,
        );
      }
    }
  }

  void _assignMonster() {
    final aliveIds = players.values
        .where((p) => p.isAlive)
        .map((p) => p.id)
        .toList();
    if (aliveIds.isEmpty) return;

    late final String monsterId;
    if (_forcedMonsterId != null && aliveIds.contains(_forcedMonsterId)) {
      monsterId = _forcedMonsterId!;
    } else {
      final eligible = aliveIds
          .where((id) => !_excludedMonsterIds.contains(id))
          .toList();
      final pool = eligible.isNotEmpty ? eligible : aliveIds;
      monsterId = pool[_random.nextInt(pool.length)];
    }

    for (final id in players.keys.toList()) {
      final current = players[id]!;
      final isMonster = id == monsterId;
      players[id] = current.copyWith(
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

    if (gamePhase == NetworkProtocol.phaseHunt) {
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

    players[id] = player.copyWith(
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

    players[id] = player.copyWith(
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
    for (final p in players.values) {
      if (p.isHunter && p.isAlive) {
        monster = p;
        break;
      }
    }

    for (final entry in players.entries.toList()) {
      final cagedId = entry.key;
      final caged = entry.value;
      if (!caged.isAlive || !caged.isCaged) continue;

      if (monster != null) {
        final mdx = caged.x - monster.x;
        final mdy = caged.y - monster.y;
        if (mdx * mdx + mdy * mdy <=
            MansionLayout.rescueInterruptRange *
                MansionLayout.rescueInterruptRange) {
          if (caged.rescueProgress != 0.0) {
            players[cagedId] = caged.copyWith(rescueProgress: 0.0);
          }
          continue;
        }
      }

      String? rescuerId;
      for (final candidate in players.values) {
        if (candidate.id == cagedId ||
            candidate.isHunter ||
            !candidate.isAlive ||
            candidate.isCaged) {
          continue;
        }
        final input = inputs[candidate.id];
        if (input == null || !input.isRescuing) continue;

        final dx = candidate.x - caged.x;
        final dy = candidate.y - caged.y;
        if (dx * dx + dy * dy <=
            MansionLayout.rescueRange * MansionLayout.rescueRange) {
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
          players[cagedId] = caged.copyWith(rescueProgress: 0.0);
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

        players[cagedId] = caged.copyWith(
          isCaged: false,
          cageTimer: 0.0,
          rescueProgress: 0.0,
          rescueCount: caged.rescueCount + 1,
          flashlightOn: true,
          hasSpeedBoost: true,
        );
        final rescuer = players[rescuerId]!;
        players[rescuerId] = rescuer.copyWith(hasSpeedBoost: true);
      } else {
        players[cagedId] = caged.copyWith(rescueProgress: nextProgress);
      }
    }
  }

  void _checkHunterTags() {
    PlayerInfo? hunter;
    for (final p in players.values) {
      if (p.isHunter && p.isAlive) {
        hunter = p;
        break;
      }
    }
    if (hunter == null) return;

    for (final entry in players.entries.toList()) {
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
        players[entry.key] = target.copyWith(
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

  void evaluateMatchOutcome() {
    if (gamePhase == NetworkProtocol.phaseLobby ||
        gamePhase == NetworkProtocol.phaseEnded) {
      return;
    }

    if (gamePhase == NetworkProtocol.phaseHunt &&
        fuseBoxes.every((b) => b.isRepaired)) {
      gamePhase = NetworkProtocol.phaseEnded;
      winner = 'SURVIVORS ESCAPED!';
      return;
    }

    final freeSurvivors = players.values
        .where((p) => !p.isHunter && p.isAlive && !p.isCaged)
        .length;

    if (gamePhase == NetworkProtocol.phaseReveal ||
        gamePhase == NetworkProtocol.phaseHunt) {
      final hasHunter = players.values.any((p) => p.isHunter && p.isAlive);
      if (!hasHunter) {
        gamePhase = NetworkProtocol.phaseEnded;
        winner = 'SURVIVORS ESCAPED!';
        return;
      }
      if (freeSurvivors == 0) {
        gamePhase = NetworkProtocol.phaseEnded;
        winner = 'THE MONSTER FEASTED!';
        return;
      }
    }

    if (gamePhase == NetworkProtocol.phaseHunt && remainingSeconds <= 0) {
      final anySurvivorAlive =
          players.values.any((p) => !p.isHunter && p.isAlive);
      gamePhase = NetworkProtocol.phaseEnded;
      winner = anySurvivorAlive
          ? 'SURVIVORS ESCAPED!'
          : 'THE MONSTER FEASTED!';
    }
  }
}
