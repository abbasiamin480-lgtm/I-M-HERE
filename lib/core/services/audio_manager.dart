import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'platform_env.dart';

/// Singleton audio engine with dedicated channels so SFX never interrupt
/// the continuous background music (`assets/audio/bgm_im_here.mp3`).
class AudioManager extends ChangeNotifier {
  AudioManager._();

  static final AudioManager instance = AudioManager._();

  static const String _bgmAsset = 'audio/bgm_im_here.mp3';
  static const int _sfxPoolSize = 4;

  AudioPlayer? _bgmPlayer;
  AudioPlayer? _heartbeatPlayer;
  AudioPlayer? _breathPlayer;
  AudioPlayer? _stingPlayer;
  final List<AudioPlayer> _sfxPool = [];
  int _sfxPoolIndex = 0;

  bool _initialized = false;
  bool _bgmStarted = false;
  bool _breathStarted = false;
  double _lastBreathProximity = 0.0;

  double _bgmVolume = 0.55;
  bool _bgmMuted = false;
  double _sfxVolume = 0.85;
  bool _sfxMuted = false;

  double get bgmVolume => _bgmVolume;
  bool get bgmMuted => _bgmMuted;
  double get sfxVolume => _sfxVolume;
  bool get sfxMuted => _sfxMuted;

  double get effectiveBgmVolume => _bgmMuted ? 0.0 : _bgmVolume;
  double get effectiveSfxVolume => _sfxMuted ? 0.0 : _sfxVolume;

  bool get _isTestEnv => !kIsWeb && isFlutterTest;

  AudioContext get _mixAudioContext => AudioContextConfig(
        focus: AudioContextConfigFocus.mixWithOthers,
      ).build();

  Future<void> initialize() async {
    if (_initialized || _isTestEnv) {
      _initialized = true;
      return;
    }
    _initialized = true;
    try {
      await AudioPlayer.global.setAudioContext(_mixAudioContext);
      _ensurePlayers();
    } catch (e) {
      debugPrint('AudioManager init skipped: $e');
    }
  }

  void _ensurePlayers() {
    if (_isTestEnv) return;
    _bgmPlayer ??= _createPlayer();
    _heartbeatPlayer ??= _createPlayer();
    _breathPlayer ??= _createPlayer();
    _stingPlayer ??= _createPlayer();
    while (_sfxPool.length < _sfxPoolSize) {
      _sfxPool.add(_createPlayer());
    }
  }

  AudioPlayer _createPlayer() {
    final player = AudioPlayer();
    player.setAudioContext(_mixAudioContext).catchError((Object e) {
      debugPrint('AudioContext skipped: $e');
    });
    return player;
  }

  /// Starts the continuous looping BGM (`I'm here`) immediately on app launch.
  Future<void> startBgm() async {
    if (_isTestEnv) return;
    await initialize();
    if (_bgmStarted) {
      await _applyBgmVolume();
      return;
    }
    _bgmStarted = true;
    try {
      final player = _bgmPlayer!;
      await player.setAudioContext(_mixAudioContext);
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(
        AssetSource(_bgmAsset),
        volume: effectiveBgmVolume,
      );
    } catch (e) {
      _bgmStarted = false;
      debugPrint('BGM start skipped: $e');
    }
  }

  Future<void> preloadAssets() async {
    if (_isTestEnv) return;
    await startBgm();
    // Touch audio cache paths silently without interrupting playback.
    try {
      final cache = AudioCache(prefix: 'assets/');
      await cache.loadAll([
        _bgmAsset,
        'audio/click.wav',
        'audio/door_slam.wav',
        'audio/closet_creak.wav',
        'audio/heartbeat.wav',
        'audio/monster_breath.wav',
        'audio/monster_roar.wav',
        'audio/freeze_sting.wav',
        'audio/catch_sting.wav',
        'audio/cage_alarm.wav',
        'audio/fuse_spark.wav',
        'audio/victory_sting.wav',
        'audio/defeat_sting.wav',
      ]);
    } catch (e) {
      debugPrint('Audio preload skipped: $e');
    }
  }

  Future<void> _applyBgmVolume() async {
    if (_isTestEnv) return;
    try {
      await _bgmPlayer?.setVolume(effectiveBgmVolume);
    } catch (_) {}
  }

  Future<void> setBgmVolume(double volume) async {
    _bgmVolume = volume.clamp(0.0, 1.0);
    if (_bgmVolume > 0.0 && _bgmMuted) {
      _bgmMuted = false;
    }
    await _applyBgmVolume();
    notifyListeners();
  }

  Future<void> setBgmMuted(bool muted) async {
    _bgmMuted = muted;
    await _applyBgmVolume();
    notifyListeners();
  }

  Future<void> toggleBgmMute() => setBgmMuted(!_bgmMuted);

  Future<void> setSfxVolume(double volume) async {
    _sfxVolume = volume.clamp(0.0, 1.0);
    if (_sfxVolume > 0.0 && _sfxMuted) {
      _sfxMuted = false;
    }
    await _applyBreathVolume();
    notifyListeners();
  }

  Future<void> setSfxMuted(bool muted) async {
    _sfxMuted = muted;
    await _applyBreathVolume();
    notifyListeners();
  }

  Future<void> toggleSfxMute() => setSfxMuted(!_sfxMuted);

  Future<void> _playChannel(
    AudioPlayer? player,
    String asset,
    double baseVolume,
  ) async {
    if (_isTestEnv) return;
    await initialize();
    if (_sfxMuted || _sfxVolume <= 0.001) return;
    if (player == null) return;
    try {
      final vol = (baseVolume * effectiveSfxVolume).clamp(0.0, 1.0);
      await player.stop();
      await player.setAudioContext(_mixAudioContext);
      await player.setReleaseMode(ReleaseMode.release);
      await player.play(AssetSource(asset), volume: vol);
    } catch (e) {
      debugPrint('SFX ($asset) skipped: $e');
    }
  }

  Future<void> _playPooledSfx(String asset, double baseVolume) async {
    if (_isTestEnv) return;
    await initialize();
    if (_sfxPool.isEmpty) return;
    final player = _sfxPool[_sfxPoolIndex];
    _sfxPoolIndex = (_sfxPoolIndex + 1) % _sfxPool.length;
    await _playChannel(player, asset, baseVolume);
  }

  Future<void> playClick() => _playPooledSfx('audio/click.wav', 0.65);

  Future<void> playDoorSlam() => _playPooledSfx('audio/door_slam.wav', 0.85);

  Future<void> playClosetCreak() =>
      _playPooledSfx('audio/closet_creak.wav', 0.78);

  Future<void> playCageAlarm() => _playPooledSfx('audio/cage_alarm.wav', 0.78);

  Future<void> playFuseSpark() => _playPooledSfx('audio/fuse_spark.wav', 0.78);

  Future<void> playHeartbeat({double intensity = 1.0}) => _playChannel(
        _heartbeatPlayer,
        'audio/heartbeat.wav',
        (0.45 + 0.50 * intensity).clamp(0.25, 0.95),
      );

  Future<void> playMonsterRoar() =>
      _playChannel(_stingPlayer, 'audio/monster_roar.wav', 0.88);

  Future<void> playFreezeSting() =>
      _playChannel(_stingPlayer, 'audio/freeze_sting.wav', 0.90);

  Future<void> playCatchSting() =>
      _playChannel(_stingPlayer, 'audio/catch_sting.wav', 0.92);

  Future<void> playVictorySting() =>
      _playChannel(_stingPlayer, 'audio/victory_sting.wav', 0.85);

  Future<void> playDefeatSting() =>
      _playChannel(_stingPlayer, 'audio/defeat_sting.wav', 0.85);

  /// Dynamically scales continuous Monster heavy breathing / growl with
  /// Monster proximity (`0.0` = silent/out of range, `1.0` = right beside you).
  Future<void> updateMonsterProximity(double closeness) async {
    final clamped = closeness.clamp(0.0, 1.0);
    _lastBreathProximity = clamped;
    if (_isTestEnv) return;
    await initialize();
    final player = _breathPlayer;
    if (player == null) return;

    if (clamped <= 0.02 || _sfxMuted || effectiveSfxVolume <= 0.001) {
      if (_breathStarted) {
        try {
          await player.setVolume(0.0);
        } catch (_) {}
      }
      return;
    }

    final targetVol = (clamped * 0.82 * effectiveSfxVolume).clamp(0.0, 1.0);
    try {
      if (!_breathStarted) {
        _breathStarted = true;
        await player.setAudioContext(_mixAudioContext);
        await player.setReleaseMode(ReleaseMode.loop);
        await player.play(
          AssetSource('audio/monster_breath.wav'),
          volume: targetVol,
        );
      } else {
        await player.setVolume(targetVol);
      }
    } catch (e) {
      _breathStarted = false;
      debugPrint('Monster breath skipped: $e');
    }
  }

  Future<void> stopMonsterProximity() async {
    _lastBreathProximity = 0.0;
    if (_isTestEnv) return;
    if (_breathStarted) {
      _breathStarted = false;
      try {
        await _breathPlayer?.stop();
      } catch (_) {}
    }
  }

  Future<void> _applyBreathVolume() async {
    if (_isTestEnv || !_breathStarted) return;
    final targetVol =
        (_lastBreathProximity * 0.82 * effectiveSfxVolume).clamp(0.0, 1.0);
    try {
      await _breathPlayer?.setVolume(targetVol);
    } catch (_) {}
  }
}
