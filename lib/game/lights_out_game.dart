import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/horror_theme.dart';
import '../network/network_controller.dart';
import 'mansion_world.dart';

class LightsOutGame extends FlameGame<MansionWorld> {
  LightsOutGame({required this.controller})
      : super(world: MansionWorld(controller: controller));

  final NetworkController controller;
  final Random _rng = Random();

  PlayerActor? _followedActor;
  bool _loggedInitialAttach = false;
  double _shakeTimeRemaining = 0.0;
  double _shakeDuration = 0.45;
  double _shakeIntensity = 0.0;

  void triggerCameraShake({
    double intensity = 15.0,
    double duration = 0.45,
  }) {
    _shakeIntensity = intensity;
    _shakeDuration = max(0.05, duration);
    _shakeTimeRemaining = _shakeDuration;
  }

  @override
  Color backgroundColor() => HorrorColors.pitchBlack;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    camera.viewfinder.anchor = Anchor.center;
    world.syncPlayers(controller.players);
    _attachCameraToTarget();
  }

  void _attachCameraToTarget() {
    final targetActor = world.cameraActor;
    if (targetActor == null) return;

    if (!identical(_followedActor, targetActor)) {
      _followedActor = targetActor;
      camera.follow(targetActor, snap: true);
      camera.viewfinder.position = targetActor.position.clone();

      if (kDebugMode && !_loggedInitialAttach) {
        _loggedInitialAttach = true;
        debugPrint(
          '[LightsOutGame] Camera following ${targetActor.player.name} '
          'at (${targetActor.position.x.toStringAsFixed(1)}, '
          '${targetActor.position.y.toStringAsFixed(1)}), '
          'phase=${controller.gamePhase}',
        );
      }
    }
  }

  @override
  void update(double dt) {
    world.syncPlayers(controller.players);
    _attachCameraToTarget();

    super.update(dt);

    final targetActor = world.cameraActor;
    if (targetActor != null && _shakeTimeRemaining > 0.0) {
      _shakeTimeRemaining = max(0.0, _shakeTimeRemaining - dt);
      final decay = (_shakeTimeRemaining / _shakeDuration).clamp(0.0, 1.0);
      final mag = _shakeIntensity * decay;
      camera.viewfinder.position = targetActor.position +
          Vector2(
            (_rng.nextDouble() * 2.0 - 1.0) * mag,
            (_rng.nextDouble() * 2.0 - 1.0) * mag,
          );
    }
  }
}
