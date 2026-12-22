import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

import 'audio_manager.dart';

class FeedbackService {
  FeedbackService._();

  static final FeedbackService instance = FeedbackService._();

  bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> playClick() => AudioManager.instance.playClick();

  Future<void> playDoorSlam() => AudioManager.instance.playDoorSlam();

  Future<void> playClosetCreak() => AudioManager.instance.playClosetCreak();

  Future<void> playHeartbeat({double intensity = 1.0}) =>
      AudioManager.instance.playHeartbeat(intensity: intensity);

  Future<void> playMonsterRoar() => AudioManager.instance.playMonsterRoar();

  Future<void> playFreezeSting() => AudioManager.instance.playFreezeSting();

  Future<void> playCatchSting() => AudioManager.instance.playCatchSting();

  Future<void> playCageAlarm() => AudioManager.instance.playCageAlarm();

  Future<void> playFuseSpark() => AudioManager.instance.playFuseSpark();

  Future<void> playVictorySting() => AudioManager.instance.playVictorySting();

  Future<void> playDefeatSting() => AudioManager.instance.playDefeatSting();

  Future<void> playSting() => AudioManager.instance.playDefeatSting();

  Future<void> updateMonsterProximity(double closeness) =>
      AudioManager.instance.updateMonsterProximity(closeness);

  Future<void> stopMonsterProximity() =>
      AudioManager.instance.stopMonsterProximity();

  /// Continuous `bgm_im_here.mp3` now runs seamlessly across menus and gameplay.
  Future<void> startLobbyDrone() => AudioManager.instance.startBgm();

  Future<void> stopLobbyDrone() async {}

  Future<void> vibrateShort() async {
    if (_isTestEnv) return;
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator == true) {
        await Vibration.vibrate(duration: 35);
      }
    } catch (e) {
      debugPrint('Vibration skipped: $e');
    }
  }

  Future<void> vibrateProximityPulse() async {
    if (_isTestEnv) return;
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator == true) {
        await Vibration.vibrate(pattern: [0, 35, 85, 45]);
      }
    } catch (e) {
      debugPrint('Proximity vibration skipped: $e');
    }
  }

  Future<void> vibrateWarning() async {
    if (_isTestEnv) return;
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator == true) {
        await Vibration.vibrate(pattern: [0, 110, 60, 160]);
      }
    } catch (e) {
      debugPrint('Vibration warning skipped: $e');
    }
  }
}
