import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/services/feedback_service.dart';
import '../core/theme/horror_theme.dart';
import '../game/lights_out_game.dart';
import '../game/mansion_layout.dart';
import '../models/map_objects.dart';
import '../models/player_info.dart';
import '../network/network_controller.dart';
import '../network/network_protocol.dart';
import '../widgets/horror_widgets.dart';
import '../widgets/settings_modal.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.controller,
  });

  final NetworkController controller;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  late final LightsOutGame _game;
  late final Widget _gameCanvas;
  late final AnimationController _pulseController;
  final FocusNode _focusNode = FocusNode();

  double _joyDx = 0;
  double _joyDy = 0;
  double _angle = 0;
  bool _flashlightOn = true;
  bool _sprintHeld = false;
  bool _rescueHeld = false;
  bool _repairHeld = false;
  bool _interactQueued = false;
  bool _lungeQueued = false;
  bool _bloodSenseQueued = false;
  String _lastObservedPhase = '';
  bool _wasAlive = true;
  bool _wasCaged = false;
  bool _wasHiding = false;
  int _lastRepairedCount = 0;
  int _lastCagedCount = 0;
  int _lastClosedDoorCount = 0;
  bool _showYouDiedOverlay = false;
  bool _showPauseMenu = false;
  bool _showDebugHud = false;
  DateTime _lastHeartbeatAt = DateTime.fromMillisecondsSinceEpoch(0);

  Timer? _inputTimer;
  Timer? _proximityTimer;
  Timer? _youDiedTimer;
  final Set<LogicalKeyboardKey> _pressedKeys = {};

  @override
  void initState() {
    super.initState();
    _game = LightsOutGame(controller: widget.controller);
    _gameCanvas = Positioned.fill(
      key: const ValueKey('persistent_game_canvas'),
      child: GameWidget(
        game: _game,
        focusNode: _focusNode,
        autofocus: true,
      ),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..repeat(reverse: true);
    _lastObservedPhase = widget.controller.gamePhase;
    _wasAlive = widget.controller.localPlayer?.isAlive ?? true;
    _wasCaged = widget.controller.localPlayer?.isCaged ?? false;
    _wasHiding = widget.controller.localPlayer?.isHiding ?? false;
    _lastRepairedCount = widget.controller.repairedFuseCount;
    _lastCagedCount = widget.controller.cagedTeammates.length;
    _lastClosedDoorCount =
        widget.controller.slamDoors.where((d) => d.isClosed).length;
    widget.controller.addListener(_onNetworkStateChanged);
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);

    _inputTimer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _dispatchInput(),
    );
    _proximityTimer = Timer.periodic(
      const Duration(milliseconds: 220),
      (_) => _checkProximityHeartbeat(),
    );
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    widget.controller.removeListener(_onNetworkStateChanged);
    FeedbackService.instance.stopMonsterProximity();
    _inputTimer?.cancel();
    _proximityTimer?.cancel();
    _youDiedTimer?.cancel();
    _pulseController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _checkProximityHeartbeat() {
    if (widget.controller.gamePhase != NetworkProtocol.phaseHunt ||
        _showPauseMenu) {
      FeedbackService.instance.updateMonsterProximity(0.0);
      return;
    }
    final local = widget.controller.localPlayer;
    if (local == null || local.isHunter || !local.isAlive) {
      FeedbackService.instance.updateMonsterProximity(0.0);
      return;
    }

    PlayerInfo? monster;
    for (final p in widget.controller.players) {
      if (p.isHunter && p.isAlive) {
        monster = p;
        break;
      }
    }
    if (monster == null) {
      FeedbackService.instance.updateMonsterProximity(0.0);
      return;
    }

    final dx = monster.x - local.x;
    final dy = monster.y - local.y;
    final dist = sqrt(dx * dx + dy * dy);

    // Dynamic monster heavy breathing/growl scales smoothly up to 480px.
    const breathRange = 480.0;
    final breathCloseness = (1.0 - (dist / breathRange)).clamp(0.0, 1.0);
    FeedbackService.instance.updateMonsterProximity(breathCloseness);

    // Accelerating heartbeat when Monster is within heartbeat range (360px).
    if (dist <= MansionLayout.proximityHeartbeatRange) {
      final closeness =
          (1.0 - (dist / MansionLayout.proximityHeartbeatRange))
              .clamp(0.0, 1.0);
      final intervalMs = (950 - (610 * closeness)).round(); // 950ms -> 340ms
      final now = DateTime.now();
      if (now.difference(_lastHeartbeatAt).inMilliseconds >= intervalMs) {
        _lastHeartbeatAt = now;
        FeedbackService.instance.vibrateProximityPulse();
        FeedbackService.instance.playHeartbeat(intensity: closeness);
      }
    }
  }

  void _onNetworkStateChanged() {
    final phase = widget.controller.gamePhase;
    final local = widget.controller.localPlayer;
    final isAliveNow = local?.isAlive ?? true;
    final isCagedNow = local?.isCaged ?? false;
    final isHidingNow = local?.isHiding ?? false;
    final repairedNow = widget.controller.repairedFuseCount;
    final cagedCountNow = widget.controller.cagedTeammates.length;
    final closedDoorsNow =
        widget.controller.slamDoors.where((d) => d.isClosed).length;

    if (repairedNow > _lastRepairedCount) {
      FeedbackService.instance.playFuseSpark();
      FeedbackService.instance.vibrateShort();
    }
    _lastRepairedCount = repairedNow;

    if (closedDoorsNow != _lastClosedDoorCount) {
      FeedbackService.instance.playDoorSlam();
    }
    _lastClosedDoorCount = closedDoorsNow;

    if (isHidingNow != _wasHiding && isAliveNow && !isCagedNow) {
      FeedbackService.instance.playClosetCreak();
      if (isHidingNow) {
        _sprintHeld = false;
        _rescueHeld = false;
        _repairHeld = false;
        _joyDx = 0;
        _joyDy = 0;
      }
    }
    _wasHiding = isHidingNow;

    if (cagedCountNow > _lastCagedCount &&
        phase == NetworkProtocol.phaseHunt) {
      _game.triggerCameraShake(intensity: 17.0, duration: 0.48);
      FeedbackService.instance.playCatchSting();
    }
    _lastCagedCount = cagedCountNow;

    if (!_wasCaged && isCagedNow) {
      _game.triggerCameraShake(intensity: 19.0, duration: 0.52);
      FeedbackService.instance.playCatchSting();
      FeedbackService.instance.playCageAlarm();
      FeedbackService.instance.vibrateWarning();
      _sprintHeld = false;
      _repairHeld = false;
      _rescueHeld = false;
    }
    _wasCaged = isCagedNow;

    if (phase != _lastObservedPhase) {
      _lastObservedPhase = phase;
      if (phase == NetworkProtocol.phaseFreeze) {
        FeedbackService.instance.playDefeatSting();
        FeedbackService.instance.vibrateWarning();
        _sprintHeld = false;
        _rescueHeld = false;
        _repairHeld = false;
        _joyDx = 0;
        _joyDy = 0;
      } else if (phase == NetworkProtocol.phaseReveal) {
        // 5s Freeze ended & Monster transformed: horror sting + camera shake!
        _game.triggerCameraShake(intensity: 16.0, duration: 0.55);
        FeedbackService.instance.playFreezeSting();
        FeedbackService.instance.vibrateWarning();
        if (local?.isHunter ?? false) {
          _sprintHeld = false;
          _rescueHeld = false;
          _repairHeld = false;
          _joyDx = 0;
          _joyDy = 0;
        }
      } else if (phase == NetworkProtocol.phaseHunt) {
        _sprintHeld = false;
        _rescueHeld = false;
        _repairHeld = false;
        FeedbackService.instance.playMonsterRoar();
        FeedbackService.instance.vibrateShort();
      } else if (phase == NetworkProtocol.phaseEnded) {
        _sprintHeld = false;
        _rescueHeld = false;
        _repairHeld = false;
        _joyDx = 0;
        _joyDy = 0;
        FeedbackService.instance.stopMonsterProximity();
        if (widget.controller.winner.contains('SURVIVORS')) {
          FeedbackService.instance.playVictorySting();
        } else {
          FeedbackService.instance.playDefeatSting();
        }
      }

      if (phase == NetworkProtocol.phaseRoam) {
        _wasAlive = true;
        _wasCaged = false;
        _wasHiding = false;
        _lastCagedCount = 0;
        _lastClosedDoorCount = 0;
        _showYouDiedOverlay = false;
      }
    }

    if (_wasAlive &&
        !isAliveNow &&
        !(local?.isHunter ?? false) &&
        phase != NetworkProtocol.phaseEnded) {
      _wasAlive = false;
      _sprintHeld = false;
      _rescueHeld = false;
      _repairHeld = false;
      _game.triggerCameraShake(intensity: 20.0, duration: 0.55);
      FeedbackService.instance.playDefeatSting();
      FeedbackService.instance.vibrateWarning();
      if (mounted) {
        setState(() => _showYouDiedOverlay = true);
      }
      _youDiedTimer?.cancel();
      _youDiedTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() => _showYouDiedOverlay = false);
        }
      });
    } else if (isAliveNow) {
      _wasAlive = true;
    }
  }

  void _togglePauseMenu() {
    FeedbackService.instance.playClick();
    final nextPaused = !_showPauseMenu;
    setState(() => _showPauseMenu = nextPaused);
    if (widget.controller.isOfflineMode) {
      widget.controller.setOfflinePaused(nextPaused);
    }
  }

  Future<void> _leaveMatch() async {
    FeedbackService.instance.stopMonsterProximity();
    await widget.controller.leaveSession();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _dispatchInput() {
    if (_showPauseMenu) return;
    final phase = widget.controller.gamePhase;
    final local = widget.controller.localPlayer;
    final isDeadOrCaged =
        !(local?.isAlive ?? true) || (local?.isCaged ?? false);
    final isHiding = local?.isHiding ?? false;
    final controlsLocked = isDeadOrCaged ||
        isHiding ||
        phase == NetworkProtocol.phaseFreeze ||
        (phase == NetworkProtocol.phaseReveal && (local?.isHunter ?? false));

    var dx = controlsLocked ? 0.0 : _joyDx;
    var dy = controlsLocked ? 0.0 : _joyDy;

    if (!controlsLocked) {
      if (_pressedKeys.contains(LogicalKeyboardKey.keyW) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowUp)) {
        dy -= 1;
      }
      if (_pressedKeys.contains(LogicalKeyboardKey.keyS) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowDown)) {
        dy += 1;
      }
      if (_pressedKeys.contains(LogicalKeyboardKey.keyA) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) {
        dx -= 1;
      }
      if (_pressedKeys.contains(LogicalKeyboardKey.keyD) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowRight)) {
        dx += 1;
      }
    }

    final keySprint = !controlsLocked &&
        (_pressedKeys.contains(LogicalKeyboardKey.shiftLeft) ||
            _pressedKeys.contains(LogicalKeyboardKey.shiftRight));
    final keyRescue =
        !controlsLocked && _pressedKeys.contains(LogicalKeyboardKey.keyR);
    final keyRepair =
        !controlsLocked && _pressedKeys.contains(LogicalKeyboardKey.keyT);

    final mag = sqrt(dx * dx + dy * dy);
    if (mag > 1.0) {
      dx /= mag;
      dy /= mag;
    }
    if (mag > 0.08) {
      _angle = atan2(dy, dx);
    }

    final interact = _interactQueued;
    final lunge = _lungeQueued;
    final bloodSense = _bloodSenseQueued;
    _interactQueued = false;
    _lungeQueued = false;
    _bloodSenseQueued = false;

    widget.controller.sendPlayerInput(
      dx: dx,
      dy: dy,
      angle: _angle,
      flashlightOn: _flashlightOn,
      isSprinting: !controlsLocked && (_sprintHeld || keySprint),
      isRescuing: !controlsLocked && (_rescueHeld || keyRescue),
      isRepairing: !controlsLocked && (_repairHeld || keyRepair),
      interactTriggered: interact,
      lungeTriggered: lunge,
      bloodSenseTriggered: bloodSense,
    );
  }

  void _triggerInteract() {
    FeedbackService.instance.playClick();
    FeedbackService.instance.vibrateShort();
    _interactQueued = true;
    _dispatchInput();
  }

  void _triggerLunge() {
    FeedbackService.instance.playMonsterRoar();
    FeedbackService.instance.vibrateShort();
    _lungeQueued = true;
    _dispatchInput();
  }

  void _triggerBloodSense() {
    FeedbackService.instance.playHeartbeat();
    FeedbackService.instance.vibrateWarning();
    _bloodSenseQueued = true;
    _dispatchInput();
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    if (event is KeyDownEvent) {
      _pressedKeys.add(event.logicalKey);
      if (event.logicalKey == LogicalKeyboardKey.keyF) {
        setState(() => _flashlightOn = !_flashlightOn);
      } else if (event.logicalKey == LogicalKeyboardKey.keyG) {
        _triggerInteract();
      } else if (event.logicalKey == LogicalKeyboardKey.space) {
        _triggerLunge();
      } else if (event.logicalKey == LogicalKeyboardKey.keyE) {
        _triggerBloodSense();
      } else if (event.logicalKey == LogicalKeyboardKey.f3) {
        setState(() => _showDebugHud = !_showDebugHud);
      }
    } else if (event is KeyUpEvent) {
      _pressedKeys.remove(event.logicalKey);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: HorrorColors.pitchBlack,
        body: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _gameCanvas,
              Positioned.fill(
                key: const ValueKey('persistent_hud_layer'),
                child: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) {
                    final screenWidth = MediaQuery.sizeOf(context).width;
                    final local = widget.controller.localPlayer;
                    final cameraTarget = widget.controller.cameraTargetPlayer;
                    final phase = widget.controller.gamePhase;
                    final remaining = widget.controller.remainingSeconds;
                    final repairedFuses = widget.controller.repairedFuseCount;
                    final freeSurvivors = widget.controller.players
                        .where((p) => !p.isHunter && p.isAlive && !p.isCaged)
                        .length;
                    final aliveSurvivors = widget.controller.players
                        .where((p) => !p.isHunter && p.isAlive)
                        .length;
                    final winner = widget.controller.winner;
                    final isMonster = local?.isHunter ?? false;
                    final isCaged = local?.isCaged ?? false;
                    final isHiding = local?.isHiding ?? false;
                    final isSpectating = widget.controller.isSpectating;
                    final isFrozenOrStunned = isCaged ||
                        phase == NetworkProtocol.phaseFreeze ||
                        (phase == NetworkProtocol.phaseReveal && isMonster);
                    final controlsLocked =
                        isFrozenOrStunned || isHiding || isSpectating;
                    final cagedTeammates = widget.controller.cagedTeammates;
                    final nearbyCaged = widget.controller.nearbyCagedTeammate;
                    final nearbyFuse =
                        widget.controller.nearbyUnrepairedFuseBox;
                    final nearbyCloset = widget.controller.nearbyCloset;
                    final nearbyDoor = widget.controller.nearbySlamDoor;

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          key: const ValueKey('freeze_vignette_slot'),
                          child: phase == NetworkProtocol.phaseFreeze
                              ? IgnorePointer(
                                  child: AnimatedBuilder(
                                    animation: _pulseController,
                                    builder: (context, _) {
                                      final alpha =
                                          0.35 + 0.35 * _pulseController.value;
                                      return DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: RadialGradient(
                                            radius: 0.9,
                                            colors: [
                                              Colors.transparent,
                                              HorrorColors.bloodCrimson
                                                  .withValues(
                                                      alpha: alpha * 0.55),
                                              HorrorColors.glowingEmber
                                                  .withValues(alpha: alpha),
                                            ],
                                            stops: const [0.42, 0.78, 1.0],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        Positioned.fill(
                          key: const ValueKey('hud_safe_area_slot'),
                          child: SafeArea(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                // Top HUD
                                Positioned(
                                  key: const ValueKey('hud_top_bar'),
                                  top: 10,
                                  left: 14,
                                  right: 14,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Flexible(
                                        child: _HudPill(
                                          label: _roleLabel(local, phase),
                                          borderColor: isMonster || isCaged
                                              ? HorrorColors.glowingEmber
                                              : HorrorColors.flashlightAmber,
                                          textColor: isMonster || isCaged
                                              ? HorrorColors.glowingEmber
                                              : HorrorColors.flashlightAmber,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: _HudPill(
                                          label:
                                              '${cameraTarget != null ? MansionLayout.roomNameAt(cameraTarget.x, cameraTarget.y) : 'FOYER'}  •  FUSES: $repairedFuses/4',
                                          borderColor: repairedFuses == 4
                                              ? const Color(0xFF7ED957)
                                              : HorrorColors.slateBorder,
                                          textColor: HorrorColors.boneWhite,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _HudPill(
                                            label: _phaseTimerLabel(
                                              phase,
                                              remaining,
                                              freeSurvivors,
                                            ),
                                            borderColor:
                                                HorrorColors.bloodCrimson,
                                            textColor: HorrorColors.boneWhite,
                                          ),
                                          const SizedBox(width: 8),
                                          if (kDebugMode) ...[
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              onTap: () => setState(
                                                () => _showDebugHud =
                                                    !_showDebugHud,
                                              ),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.all(6),
                                                decoration: BoxDecoration(
                                                  color: HorrorColors.pitchBlack
                                                      .withValues(alpha: 0.84),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: _showDebugHud
                                                        ? HorrorColors
                                                            .glowingEmber
                                                        : HorrorColors
                                                            .slateBorder,
                                                    width: 1.4,
                                                  ),
                                                ),
                                                child: Icon(
                                                  Icons.bug_report,
                                                  size: 18,
                                                  color: _showDebugHud
                                                      ? HorrorColors
                                                          .glowingEmber
                                                      : HorrorColors.ashGrey,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                          ],
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            onTap: _togglePauseMenu,
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: HorrorColors.pitchBlack
                                                    .withValues(alpha: 0.84),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: HorrorColors
                                                      .flashlightAmber,
                                                  width: 1.4,
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.settings,
                                                size: 18,
                                                color: HorrorColors
                                                    .flashlightAmber,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Positioned(
                                  key: const ValueKey('hud_phase_banner'),
                                  top: 52,
                                  left: 0,
                                  right: 0,
                                  child: IgnorePointer(
                                    child: _buildPhaseBannerText(
                                      phase: phase,
                                      isMonster: isMonster,
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  key: const ValueKey('hud_freeze_countdown'),
                                  child: IgnorePointer(
                                    child: phase == NetworkProtocol.phaseFreeze
                                        ? Center(
                                            child: Text(
                                              '${remaining.ceil().clamp(1, 5)}',
                                              style: TextStyle(
                                                fontFamily:
                                                    HorrorPalette.displayFont,
                                                fontSize: 108,
                                                color:
                                                    HorrorColors.glowingEmber,
                                                shadows: [
                                                  Shadow(
                                                    color: HorrorColors
                                                        .bloodCrimson,
                                                    blurRadius: 24,
                                                  ),
                                                  const Shadow(
                                                    color: Colors.black,
                                                    offset: Offset(4, 4),
                                                    blurRadius: 10,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ),
                                Positioned(
                                  key: const ValueKey('hud_status_banner'),
                                  top: 50,
                                  left: 0,
                                  right: 0,
                                  child: IgnorePointer(
                                    child: isHiding
                                        ? const Center(
                                            child: _HudPill(
                                              label:
                                                  'HIDING IN CLOSET — STAY QUIET',
                                              borderColor:
                                                  HorrorColors.flashlightAmber,
                                              textColor:
                                                  HorrorColors.flashlightAmber,
                                            ),
                                          )
                                        : (!isMonster &&
                                                (local?.isAlive ?? true) &&
                                                cagedTeammates.isNotEmpty &&
                                                phase ==
                                                    NetworkProtocol.phaseHunt)
                                            ? Center(
                                                child: _CagedWarningBanner(
                                                  cagedPlayer:
                                                      cagedTeammates.first,
                                                  isSelf:
                                                      cagedTeammates.first.id ==
                                                          local?.id,
                                                ),
                                              )
                                            : const SizedBox.shrink(),
                                  ),
                                ),
                                // Bottom-Left Joystick (persistent across all active phases)
                                Positioned(
                                  key: const ValueKey('hud_joystick_slot'),
                                  left: 22,
                                  bottom: 18,
                                  child: (!isSpectating &&
                                          phase != NetworkProtocol.phaseEnded)
                                      ? IgnorePointer(
                                          ignoring: controlsLocked,
                                          child: Opacity(
                                            opacity:
                                                controlsLocked ? 0.35 : 1.0,
                                            child: _TouchJoystick(
                                              key: const ValueKey(
                                                  'touch_joystick'),
                                              locked: controlsLocked,
                                              onChanged: (dx, dy) {
                                                _joyDx = dx;
                                                _joyDy = dy;
                                              },
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                // Bottom-Right Controls (persistent across all active phases)
                                Positioned(
                                  key: const ValueKey('hud_right_controls_slot'),
                                  right: 20,
                                  bottom: 18,
                                  child: (!isSpectating &&
                                          phase != NetworkProtocol.phaseEnded)
                                      ? ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: max(
                                                220.0, screenWidth - 180.0),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.bottomRight,
                                            child: IgnorePointer(
                                              ignoring: isFrozenOrStunned,
                                              child: Opacity(
                                                opacity: isFrozenOrStunned
                                                    ? 0.35
                                                    : 1.0,
                                                child: _buildRightControls(
                                                  local: local,
                                                  phase: phase,
                                                  isMonster: isMonster,
                                                  isHiding: isHiding,
                                                  controlsLocked:
                                                      controlsLocked,
                                                  nearbyCaged: nearbyCaged,
                                                  nearbyFuse: nearbyFuse,
                                                  nearbyCloset: nearbyCloset,
                                                  nearbyDoor: nearbyDoor,
                                                ),
                                              ),
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                if (isSpectating &&
                                    phase != NetworkProtocol.phaseEnded)
                                  _buildSpectatorHud(cameraTarget),
                                if (_showYouDiedOverlay)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: Container(
                                        color: HorrorColors.pitchBlack
                                            .withValues(alpha: 0.78),
                                        child: Center(
                                          child: Text(
                                            'YOU DIED',
                                            style: TextStyle(
                                              fontFamily:
                                                  HorrorPalette.displayFont,
                                              fontSize: 84,
                                              letterSpacing: 4.0,
                                              color: HorrorColors.glowingEmber,
                                              shadows: [
                                                Shadow(
                                                  color:
                                                      HorrorColors.bloodCrimson,
                                                  blurRadius: 28,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                if (phase == NetworkProtocol.phaseEnded)
                                  _buildEndOfRoundSummary(
                                    winner: winner,
                                    repairedFuses: repairedFuses,
                                    aliveSurvivors: aliveSurvivors,
                                  ),
                                if (_showPauseMenu &&
                                    phase != NetworkProtocol.phaseEnded)
                                  _buildPauseOverlay(),
                                if (_showDebugHud) _buildDebugHud(local, phase),
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  bottom: 16,
                                  child: IgnorePointer(
                                    child: ValueListenableBuilder<String?>(
                                      valueListenable: _game.errorNotifier,
                                      builder: (context, errorMsg, _) {
                                        if (errorMsg == null) {
                                          return const SizedBox.shrink();
                                        }
                                        return Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: const Color(0xE68A0B0B),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: Colors.redAccent,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: Text(
                                            'RENDER ERROR: $errorMsg',
                                            style: const TextStyle(
                                              fontFamily: HorrorPalette.hudFont,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDebugHud(PlayerInfo? local, String phase) {
    final camPos = _game.camera.viewfinder.position;
    final actor = _game.world.cameraActor;
    final playerPos = actor != null
        ? '(${actor.position.x.toStringAsFixed(0)}, ${actor.position.y.toStringAsFixed(0)})'
        : local != null
            ? '(${local.x.toStringAsFixed(0)}, ${local.y.toStringAsFixed(0)})'
            : 'none';
    return Positioned(
      left: 14,
      top: 52,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: HorrorColors.pitchBlack.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: HorrorColors.flashlightAmber.withValues(alpha: 0.7),
            ),
          ),
          child: Text(
            'DBG | Phase: $phase | Player: $playerPos | '
            'Cam: (${camPos.x.toStringAsFixed(0)}, ${camPos.y.toStringAsFixed(0)}) | '
            'Actors: ${_game.world.actors.length}',
            style: const TextStyle(
              fontFamily: HorrorPalette.hudFont,
              fontSize: 11,
              color: HorrorColors.flashlightAmber,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEndOfRoundSummary({
    required String winner,
    required int repairedFuses,
    required int aliveSurvivors,
  }) {
    final survivorsWon = winner.contains('SURVIVORS');
    final headline = winner.isEmpty
        ? (survivorsWon ? 'SURVIVORS ESCAPED!' : 'THE MONSTER FEASTED!')
        : winner;

    return Center(
      child: HorrorPanel(
        borderColor: survivorsWon
            ? HorrorColors.flashlightAmber
            : HorrorColors.glowingEmber,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              headline,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: HorrorPalette.displayFont,
                fontSize: 40,
                letterSpacing: 2.2,
                color: survivorsWon
                    ? HorrorColors.flashlightAmber
                    : HorrorColors.glowingEmber,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Fuses Repaired: $repairedFuses/4  •  Survivors Alive: $aliveSurvivors',
              style: const TextStyle(
                fontFamily: HorrorPalette.hudFont,
                fontSize: 13,
                color: HorrorColors.boneWhite,
              ),
            ),
            const SizedBox(height: 16),
            if (widget.controller.isOfflineMode)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HorrorButton(
                    label: 'PLAY AGAIN',
                    icon: Icons.replay,
                    primaryColor: HorrorColors.bloodCrimson,
                    accentColor: HorrorColors.glowingEmber,
                    onPressed: () {
                      FeedbackService.instance.playClick();
                      widget.controller.playAgainOffline();
                    },
                  ),
                  const SizedBox(width: 12),
                  HorrorButton(
                    label: 'EXIT TO MENU',
                    icon: Icons.exit_to_app,
                    primaryColor: HorrorColors.darkSlate,
                    accentColor: HorrorColors.flashlightAmber,
                    textColor: HorrorColors.flashlightAmber,
                    onPressed: _leaveMatch,
                  ),
                ],
              )
            else if (widget.controller.isHost)
              HorrorButton(
                label: 'PLAY AGAIN',
                icon: Icons.replay,
                primaryColor: HorrorColors.bloodCrimson,
                accentColor: HorrorColors.glowingEmber,
                onPressed: () {
                  FeedbackService.instance.playClick();
                  widget.controller.returnToLobby();
                },
              )
            else
              const Text(
                'Waiting for Host to return everyone to the Lobby...',
                style: TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  color: HorrorColors.flashlightAmber,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPauseOverlay() {
    return Positioned.fill(
      child: Container(
        color: HorrorColors.pitchBlack.withValues(alpha: 0.78),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: HorrorPanel(
              borderColor: HorrorColors.bloodCrimson.withValues(alpha: 0.9),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.controller.isOfflineMode
                        ? 'GAME PAUSED'
                        : 'MATCH MENU',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: HorrorPalette.displayFont,
                      fontSize: 34,
                      letterSpacing: 2.2,
                      color: HorrorColors.glowingEmber,
                    ),
                  ),
                  const SizedBox(height: 16),
                  HorrorButton(
                    label: 'RESUME',
                    icon: Icons.play_arrow,
                    primaryColor: HorrorColors.bloodCrimson,
                    accentColor: HorrorColors.glowingEmber,
                    onPressed: _togglePauseMenu,
                  ),
                  const SizedBox(height: 10),
                  HorrorButton(
                    label: 'AUDIO SETTINGS',
                    icon: Icons.volume_up,
                    primaryColor: HorrorColors.darkSlate,
                    accentColor: HorrorColors.flashlightAmber,
                    textColor: HorrorColors.flashlightAmber,
                    onPressed: () => showAudioSettingsModal(context),
                  ),
                  const SizedBox(height: 10),
                  HorrorButton(
                    label: 'LEAVE MATCH',
                    icon: Icons.exit_to_app,
                    primaryColor: HorrorColors.pitchBlack,
                    accentColor: HorrorColors.slateBorder,
                    textColor: HorrorColors.boneWhite,
                    onPressed: _leaveMatch,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpectatorHud(PlayerInfo? spectated) {
    final targetName = spectated?.name ?? 'NO SURVIVORS LEFT';
    final hasMultiple = widget.controller.spectatableSurvivors.length > 1;
    return Positioned(
      left: 20,
      right: 20,
      bottom: 18,
      child: Center(
        child: HorrorPanel(
          borderColor: HorrorColors.bloodCrimson,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HorrorButton(
                  label: '< PREV',
                  compact: true,
                  primaryColor: HorrorColors.darkSlate,
                  accentColor: HorrorColors.flashlightAmber,
                  textColor: HorrorColors.flashlightAmber,
                  onPressed: hasMultiple
                      ? () => widget.controller.cycleSpectator(-1)
                      : null,
                ),
                const SizedBox(width: 12),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'SPECTATOR MODE (SURVIVORS ONLY)',
                      style: TextStyle(
                        fontFamily: HorrorPalette.hudFont,
                        fontSize: 10,
                        color: HorrorColors.ashGrey,
                      ),
                    ),
                    Text(
                      'SPECTATING: $targetName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: HorrorPalette.displayFont,
                        fontSize: 22,
                        letterSpacing: 1.6,
                        color: HorrorColors.flashlightAmber,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                HorrorButton(
                  label: 'NEXT >',
                  compact: true,
                  primaryColor: HorrorColors.darkSlate,
                  accentColor: HorrorColors.flashlightAmber,
                  textColor: HorrorColors.flashlightAmber,
                  onPressed: hasMultiple
                      ? () => widget.controller.cycleSpectator(1)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _roleLabel(PlayerInfo? local, String phase) {
    if (phase == NetworkProtocol.phaseRoam ||
        phase == NetworkProtocol.phaseFreeze) {
      return 'ROLE: UNKNOWN';
    }
    if (local?.isHunter ?? false) return 'ROLE: THE MONSTER';
    if (local?.isCaged ?? false) {
      return 'CAGED (${local!.cageTimer.ceil()}s)';
    }
    if (local?.isHiding ?? false) return 'HIDING';
    if (local?.isAlive ?? true) return 'ROLE: SURVIVOR';
    return 'DEAD — SPECTATING';
  }

  String _phaseTimerLabel(String phase, double remaining, int freeSurvivors) {
    final secs = remaining.ceil().clamp(0, 999);
    switch (phase) {
      case NetworkProtocol.phaseRoam:
        return 'ROAM: ${secs}s';
      case NetworkProtocol.phaseFreeze:
        return 'FREEZE: ${secs}s';
      case NetworkProtocol.phaseReveal:
        return 'AWAKENING: ${secs}s';
      case NetworkProtocol.phaseHunt:
        return 'HUNT: ${secs.toString().padLeft(2, '0')}s  •  FREE: $freeSurvivors';
      default:
        return 'FREE: $freeSurvivors';
    }
  }

  Widget _buildPhaseBannerText({
    required String phase,
    required bool isMonster,
  }) {
    if (phase == NetworkProtocol.phaseRoam) {
      return const Center(
        child: _HorrorBannerText(
          title: 'SPREAD OUT...',
          subtitle: 'Find somewhere to hide before the blackout',
          color: HorrorColors.flashlightAmber,
          fontSize: 38,
        ),
      );
    }

    if (phase == NetworkProtocol.phaseFreeze) {
      return const Center(
        child: _HorrorBannerText(
          title: "DON'T MOVE...",
          subtitle: 'Controls locked',
          color: HorrorColors.glowingEmber,
          fontSize: 42,
        ),
      );
    }

    if (phase == NetworkProtocol.phaseReveal) {
      return Center(
        child: _HorrorBannerText(
          title: 'THE MONSTER AWAKENS!',
          subtitle: isMonster
              ? 'YOU ARE THE MONSTER — STUNNED (2s)'
              : 'RUN! THE MONSTER IS STUNNED FOR 2 SECONDS!',
          color: HorrorColors.glowingEmber,
          fontSize: 42,
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildRightControls({
    required PlayerInfo? local,
    required String phase,
    required bool isMonster,
    required bool isHiding,
    required bool controlsLocked,
    required PlayerInfo? nearbyCaged,
    required FuseBoxState? nearbyFuse,
    required ClosetState? nearbyCloset,
    required SlamDoorState? nearbyDoor,
  }) {
    final stamina = local?.stamina ?? 100.0;
    final isSprinting = local?.isSprinting ?? false;
    final lungeCd = local?.lungeCooldown ?? 0.0;
    final bloodCd = local?.bloodSenseCooldown ?? 0.0;
    final bloodActive = local?.bloodSenseActive ?? false;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!isMonster &&
            nearbyCaged != null &&
            phase == NetworkProtocol.phaseHunt &&
            !controlsLocked) ...[
          _HoldActionProgressButton(
            title: 'HOLD TO RESCUE',
            subtitle: 'Free ${nearbyCaged.name}',
            progress: nearbyCaged.rescueProgress,
            isHolding: _rescueHeld,
            onHoldChanged: (held) => setState(() => _rescueHeld = held),
          ),
          const SizedBox(height: 8),
        ] else if (!isMonster &&
            nearbyFuse != null &&
            phase == NetworkProtocol.phaseHunt &&
            !controlsLocked) ...[
          _HoldActionProgressButton(
            title: 'REPAIR',
            subtitle: '${nearbyFuse.roomName} Fuse Box',
            progress: nearbyFuse.progress,
            isHolding: _repairHeld,
            onHoldChanged: (held) => setState(() => _repairHeld = held),
          ),
          const SizedBox(height: 8),
        ],
        if (isHiding) ...[
          HorrorButton(
            label: 'EXIT CLOSET',
            icon: Icons.door_front_door,
            compact: true,
            primaryColor: HorrorColors.darkSlate,
            accentColor: HorrorColors.flashlightAmber,
            textColor: HorrorColors.flashlightAmber,
            onPressed: _triggerInteract,
          ),
          const SizedBox(height: 8),
        ] else if (isMonster &&
            nearbyCloset != null &&
            phase == NetworkProtocol.phaseHunt &&
            !controlsLocked) ...[
          HorrorButton(
            label: 'CHECK',
            icon: Icons.search,
            compact: true,
            primaryColor: HorrorColors.bloodCrimson,
            accentColor: HorrorColors.glowingEmber,
            onPressed: _triggerInteract,
          ),
          const SizedBox(height: 8),
        ] else if (!isMonster && !controlsLocked && nearbyCloset != null) ...[
          HorrorButton(
            label: 'HIDE',
            icon: Icons.sensor_door,
            compact: true,
            primaryColor: HorrorColors.darkSlate,
            accentColor: HorrorColors.flashlightAmber,
            textColor: HorrorColors.flashlightAmber,
            onPressed: _triggerInteract,
          ),
          const SizedBox(height: 8),
        ] else if (!isMonster &&
            !controlsLocked &&
            nearbyDoor != null &&
            (nearbyDoor.isClosed || nearbyDoor.recloseCooldown <= 0.0)) ...[
          HorrorButton(
            label: nearbyDoor.isClosed ? 'OPEN DOOR' : 'SLAM DOOR',
            icon: Icons.meeting_room,
            compact: true,
            primaryColor: HorrorColors.darkSlate,
            accentColor: HorrorColors.glowingEmber,
            textColor: HorrorColors.boneWhite,
            onPressed: _triggerInteract,
          ),
          const SizedBox(height: 8),
        ],
        if (!isMonster)
          _StaminaMeter(
            stamina: stamina,
            isSprinting: isSprinting,
          )
        else if (bloodActive)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: HorrorColors.bloodCrimson.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: HorrorColors.glowingEmber),
            ),
            child: const Text(
              'BLOOD SENSE ACTIVE — TRACKING PREY',
              style: TextStyle(
                fontFamily: HorrorPalette.hudFont,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: HorrorColors.boneWhite,
              ),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HorrorButton(
              label: _flashlightOn ? 'LIGHT ON' : 'LIGHT OFF',
              icon: _flashlightOn
                  ? Icons.flashlight_on
                  : Icons.flashlight_off,
              compact: true,
              primaryColor: _flashlightOn
                  ? HorrorColors.darkSlate
                  : HorrorColors.pitchBlack,
              accentColor: _flashlightOn
                  ? HorrorColors.flashlightAmber
                  : HorrorColors.slateBorder,
              textColor: _flashlightOn
                  ? HorrorColors.flashlightAmber
                  : HorrorColors.ashGrey,
              onPressed: isHiding
                  ? null
                  : () {
                      setState(() => _flashlightOn = !_flashlightOn);
                    },
            ),
            const SizedBox(width: 10),
            if (isMonster) ...[
              _MonsterAbilityButton(
                label: 'BLOOD SENSE',
                icon: Icons.radar,
                cooldownRemaining: bloodCd,
                maxCooldown: MansionLayout.bloodSenseCooldown,
                isActive: bloodActive,
                enabled: phase == NetworkProtocol.phaseHunt &&
                    bloodCd <= 0.05 &&
                    !controlsLocked,
                onTap: _triggerBloodSense,
              ),
              const SizedBox(width: 10),
              _MonsterAbilityButton(
                label: 'LUNGE',
                icon: Icons.bolt,
                cooldownRemaining: lungeCd,
                maxCooldown: MansionLayout.lungeCooldown,
                isActive: local?.isLunging ?? false,
                enabled: phase == NetworkProtocol.phaseHunt &&
                    lungeCd <= 0.05 &&
                    !controlsLocked,
                onTap: _triggerLunge,
              ),
            ] else
              IgnorePointer(
                ignoring: isHiding,
                child: Opacity(
                  opacity: isHiding ? 0.35 : 1.0,
                  child: _SprintHoldButton(
                    isPressed: _sprintHeld,
                    canSprint: !controlsLocked && stamina > 1.0,
                    locked: controlsLocked,
                    onHoldChanged: (held) {
                      setState(
                          () => _sprintHeld = controlsLocked ? false : held);
                    },
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CagedWarningBanner extends StatelessWidget {
  const _CagedWarningBanner({
    required this.cagedPlayer,
    required this.isSelf,
  });

  final PlayerInfo cagedPlayer;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    final secs = cagedPlayer.cageTimer.ceil().clamp(0, 99);
    final text = isSelf
        ? 'YOU ARE TRAPPED IN A CURSED CAGE! ($secs' 's)'
        : '${cagedPlayer.name} IS TRAPPED! (${secs}s)';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: HorrorColors.bloodCrimson.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: HorrorColors.glowingEmber, width: 1.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: HorrorColors.flashlightAmber,
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              fontFamily: HorrorPalette.hudFont,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: HorrorColors.boneWhite,
            ),
          ),
        ],
      ),
    );
  }
}

class _HoldActionProgressButton extends StatelessWidget {
  const _HoldActionProgressButton({
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.isHolding,
    required this.onHoldChanged,
  });

  final String title;
  final String subtitle;
  final double progress;
  final bool isHolding;
  final ValueChanged<bool> onHoldChanged;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => onHoldChanged(true),
      onPointerUp: (_) => onHoldChanged(false),
      onPointerCancel: (_) => onHoldChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isHolding
                ? [HorrorColors.flashlightAmber, HorrorColors.bloodCrimson]
                : [HorrorColors.darkSlate, HorrorColors.pitchBlack],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: HorrorColors.flashlightAmber,
            width: isHolding ? 2.2 : 1.6,
          ),
          boxShadow: [
            BoxShadow(
              color: HorrorColors.flashlightAmber.withValues(alpha: 0.35),
              blurRadius: 12,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                strokeWidth: 3.2,
                backgroundColor: HorrorColors.slateBorder,
                color: isHolding
                    ? HorrorColors.pitchBlack
                    : HorrorColors.flashlightAmber,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: HorrorPalette.displayFont,
                    fontSize: 18,
                    letterSpacing: 1.4,
                    color: isHolding
                        ? HorrorColors.pitchBlack
                        : HorrorColors.flashlightAmber,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: HorrorPalette.hudFont,
                    fontSize: 10,
                    color: isHolding
                        ? HorrorColors.pitchBlack
                        : HorrorColors.boneWhite,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HorrorBannerText extends StatelessWidget {
  const _HorrorBannerText({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.fontSize,
  });

  final String title;
  final String subtitle;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: HorrorColors.pitchBlack.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7), width: 1.4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: HorrorPalette.displayFont,
              fontSize: fontSize,
              letterSpacing: 2.4,
              color: color,
              shadows: [
                Shadow(
                  color: HorrorColors.bloodCrimson,
                  blurRadius: 16,
                ),
              ],
            ),
          ),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: HorrorPalette.hudFont,
              fontSize: 12,
              color: HorrorColors.boneWhite,
            ),
          ),
        ],
      ),
    );
  }
}

class _HudPill extends StatelessWidget {
  const _HudPill({
    required this.label,
    required this.borderColor,
    required this.textColor,
  });

  final String label;
  final Color borderColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: HorrorColors.pitchBlack.withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1.4),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: HorrorPalette.hudFont,
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }
}

class _MonsterAbilityButton extends StatelessWidget {
  const _MonsterAbilityButton({
    required this.label,
    required this.icon,
    required this.cooldownRemaining,
    required this.maxCooldown,
    required this.isActive,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final double cooldownRemaining;
  final double maxCooldown;
  final bool isActive;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ready = enabled && cooldownRemaining <= 0.05;
    final subLabel = isActive
        ? 'ACTIVE'
        : cooldownRemaining > 0.05
            ? '${cooldownRemaining.ceil()}s'
            : 'READY';

    return GestureDetector(
      onTap: ready ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isActive
                ? [HorrorColors.glowingEmber, HorrorColors.bloodCrimson]
                : ready
                    ? [HorrorColors.bloodCrimson, HorrorColors.pitchBlack]
                    : [HorrorColors.darkSlate, HorrorColors.pitchBlack],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive
                ? HorrorColors.flashlightAmber
                : ready
                    ? HorrorColors.glowingEmber
                    : HorrorColors.slateBorder,
            width: isActive ? 2.2 : 1.5,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: ready || isActive
                      ? HorrorColors.boneWhite
                      : HorrorColors.ashGrey,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: HorrorPalette.displayFont,
                    fontSize: 18,
                    letterSpacing: 1.4,
                    color: ready || isActive
                        ? HorrorColors.boneWhite
                        : HorrorColors.ashGrey,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subLabel,
              style: TextStyle(
                fontFamily: HorrorPalette.hudFont,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isActive
                    ? HorrorColors.flashlightAmber
                    : ready
                        ? HorrorColors.flashlightAmber
                        : HorrorColors.ashGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaminaMeter extends StatelessWidget {
  const _StaminaMeter({
    required this.stamina,
    required this.isSprinting,
  });

  final double stamina;
  final bool isSprinting;

  @override
  Widget build(BuildContext context) {
    final ratio = (stamina / MansionLayout.maxStamina).clamp(0.0, 1.0);
    final isLow = stamina < MansionLayout.staminaExhaustedThreshold;
    final barColor = isLow
        ? HorrorColors.glowingEmber
        : isSprinting
            ? HorrorColors.flashlightAmber
            : HorrorColors.boneWhite;

    return Container(
      width: 210,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: HorrorColors.pitchBlack.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isLow ? HorrorColors.glowingEmber : HorrorColors.slateBorder,
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isLow ? 'EXHAUSTED' : 'STAMINA',
                style: TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: barColor,
                ),
              ),
              Text(
                '${stamina.round()}%',
                style: TextStyle(
                  fontFamily: HorrorPalette.hudFont,
                  fontSize: 11,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 8,
              color: HorrorColors.darkSlate,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: ratio,
                child: Container(color: barColor),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SprintHoldButton extends StatelessWidget {
  const _SprintHoldButton({
    required this.isPressed,
    required this.canSprint,
    required this.locked,
    required this.onHoldChanged,
  });

  final bool isPressed;
  final bool canSprint;
  final bool locked;
  final ValueChanged<bool> onHoldChanged;

  @override
  Widget build(BuildContext context) {
    final active = isPressed && canSprint && !locked;
    return Listener(
      onPointerDown: locked ? null : (_) => onHoldChanged(true),
      onPointerUp: (_) => onHoldChanged(false),
      onPointerCancel: (_) => onHoldChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: active
                ? [HorrorColors.glowingEmber, HorrorColors.bloodCrimson]
                : [HorrorColors.bloodCrimson, HorrorColors.pitchBlack],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? HorrorColors.flashlightAmber
                : canSprint
                    ? HorrorColors.glowingEmber
                    : HorrorColors.slateBorder,
            width: active ? 2.2 : 1.6,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: HorrorColors.glowingEmber.withValues(alpha: 0.45),
                    blurRadius: 14,
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              locked ? Icons.lock : Icons.directions_run,
              color: canSprint ? HorrorColors.boneWhite : HorrorColors.ashGrey,
              size: 20,
            ),
            const SizedBox(width: 6),
            Text(
              'SPRINT',
              style: TextStyle(
                fontFamily: HorrorPalette.displayFont,
                fontSize: 20,
                letterSpacing: 1.6,
                color: canSprint ? HorrorColors.boneWhite : HorrorColors.ashGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TouchJoystick extends StatefulWidget {
  const _TouchJoystick({
    super.key,
    required this.onChanged,
    this.locked = false,
  });

  final void Function(double dx, double dy) onChanged;
  final bool locked;

  @override
  State<_TouchJoystick> createState() => _TouchJoystickState();
}

class _TouchJoystickState extends State<_TouchJoystick> {
  static const double _outerRadius = 56;
  static const double _knobRadius = 22;

  Offset _knobOffset = Offset.zero;

  @override
  void didUpdateWidget(covariant _TouchJoystick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.locked && _knobOffset != Offset.zero) {
      _knobOffset = Offset.zero;
      widget.onChanged(0, 0);
    }
  }

  void _updateOffset(Offset localPosition) {
    if (widget.locked) return;
    const center = Offset(_outerRadius, _outerRadius);
    final delta = localPosition - center;
    final dist = delta.distance;
    const maxDist = _outerRadius - _knobRadius;
    final clamped = dist > maxDist ? delta * (maxDist / dist) : delta;

    setState(() => _knobOffset = clamped);
    widget.onChanged(clamped.dx / maxDist, clamped.dy / maxDist);
  }

  void _reset() {
    setState(() => _knobOffset = Offset.zero);
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: widget.locked ? null : (d) => _updateOffset(d.localPosition),
      onPanUpdate:
          widget.locked ? null : (d) => _updateOffset(d.localPosition),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: Container(
        width: _outerRadius * 2,
        height: _outerRadius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: HorrorColors.darkSlate.withValues(alpha: 0.6),
          border: Border.all(
            color: widget.locked
                ? HorrorColors.glowingEmber
                : HorrorColors.flashlightAmber.withValues(alpha: 0.55),
            width: 1.6,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: HorrorColors.slateBorder.withValues(alpha: 0.7),
                ),
              ),
            ),
            Transform.translate(
              offset: _knobOffset,
              child: Container(
                width: _knobRadius * 2,
                height: _knobRadius * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.locked
                      ? HorrorColors.darkSlate
                      : HorrorColors.bloodCrimson.withValues(alpha: 0.88),
                  border: Border.all(
                    color: HorrorColors.glowingEmber,
                    width: 1.8,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
