import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/horror_theme.dart';
import '../network/network_controller.dart';
import 'mansion_world.dart';

class LightsOutGame extends FlameGame<MansionWorld> {
  LightsOutGame({required this.controller})
      : super(world: MansionWorld(controller: controller));

  final NetworkController controller;
  final Random _rng = Random();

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
  }

  @override
  void update(double dt) {
    super.update(dt);

    world.syncPlayers(controller.players);

    final targetActor = world.cameraActor;
    if (targetActor != null) {
      final alpha = (dt * 12.0).clamp(0.0, 1.0);
      camera.viewfinder.position.lerp(targetActor.position, alpha);
    }

    if (_shakeTimeRemaining > 0.0) {
      _shakeTimeRemaining = max(0.0, _shakeTimeRemaining - dt);
      final decay = (_shakeTimeRemaining / _shakeDuration).clamp(0.0, 1.0);
      final mag = _shakeIntensity * decay;
      camera.viewfinder.position.add(
        Vector2(
          (_rng.nextDouble() * 2.0 - 1.0) * mag,
          (_rng.nextDouble() * 2.0 - 1.0) * mag,
        ),
      );
    }
  }
}
