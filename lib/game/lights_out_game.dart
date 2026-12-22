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
  }
}
