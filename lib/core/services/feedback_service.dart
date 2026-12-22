import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

class FeedbackService {
  FeedbackService._();

  static final FeedbackService instance = FeedbackService._();

  AudioPlayer? _sfxPlayer;
  AudioPlayer? _ambientPlayer;
  AudioPlayer? _dronePlayer;

  bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  AudioPlayer _getSfxPlayer() => _sfxPlayer ??= AudioPlayer();
  AudioPlayer _getAmbientPlayer() => _ambientPlayer ??= AudioPlayer();
  AudioPlayer _getDronePlayer() => _dronePlayer ??= AudioPlayer();

  Future<void> _playAsset(
    AudioPlayer Function() getPlayer,
    String asset,
    double vol,
  ) async {
    if (_isTestEnv) return;
    try {
      final player = getPlayer();
      await player.stop();
      await player.play(AssetSource(asset), volume: vol);
    } catch (e) {
      debugPrint('Audio ($asset) skipped: $e');
    }
  }

  Future<void> playClick() =>
      _playAsset(_getSfxPlayer, 'audio/click.wav', 0.65);

  Future<void> playHeartbeat() =>
      _playAsset(_getAmbientPlayer, 'audio/heartbeat.wav', 0.72);

  Future<void> playMonsterRoar() =>
      _playAsset(_getAmbientPlayer, 'audio/monster_roar.wav', 0.85);

  Future<void> playCageAlarm() =>
      _playAsset(_getSfxPlayer, 'audio/cage_alarm.wav', 0.75);

  Future<void> playFuseSpark() =>
      _playAsset(_getSfxPlayer, 'audio/fuse_spark.wav', 0.75);

  Future<void> playVictorySting() =>
      _playAsset(_getAmbientPlayer, 'audio/victory_sting.wav', 0.8);

  Future<void> playDefeatSting() =>
      _playAsset(_getAmbientPlayer, 'audio/defeat_sting.wav', 0.8);

  Future<void> playSting() => playDefeatSting();

  Future<void> startLobbyDrone() async {
    if (_isTestEnv) return;
    try {
      final player = _getDronePlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource('audio/lobby_drone.wav'), volume: 0.35);
    } catch (e) {
      debugPrint('Lobby drone skipped: $e');
    }
  }

  Future<void> stopLobbyDrone() async {
    if (_isTestEnv) return;
    try {
      await _dronePlayer?.stop();
    } catch (_) {}
  }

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
