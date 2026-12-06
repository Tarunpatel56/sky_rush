import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';

/// Abstraction over audio playback so unit/widget tests can swap or verify calls.
abstract class AudioPlayerHandle {
  Future<void> setReleaseMode(ReleaseMode mode);
  Future<void> setPlayerMode(PlayerMode mode);
  Future<void> setVolume(double volume);
  Future<void> playAsset(String assetPath);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

/// Optional extended interface for real platform handles supporting upfront
/// AudioContext focus tuning and RAM asset preloading without test-fake breakage.
abstract interface class PreloadableAudioPlayerHandle implements AudioPlayerHandle {
  Future<void> configureAudioContext(AudioContext context);
  Future<void> preloadAsset(String assetPath);
  Future<void> playPreloaded(String assetPath);
}

class _RealAudioPlayerHandle implements PreloadableAudioPlayerHandle {
  _RealAudioPlayerHandle({VoidCallback? onLoopComplete})
      : _player = AudioPlayer() {
    // Disable FramePositionUpdater so players never poll getCurrentPosition() on every VSync frame!
    _player.positionUpdater = null;
    if (onLoopComplete != null) {
      _completeSub = _player.onPlayerComplete.listen((_) => onLoopComplete());
    }
  }

  final AudioPlayer _player;
  StreamSubscription<void>? _completeSub;
  static final Map<String, AssetSource> _sourceCache = {};
  String? _preloadedAsset;
  Future<void> _opChain = Future<void>.value();
  bool _disposed = false;

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _opChain.then((_) {
      if (_disposed) return Future<void>.value();
      return task();
    });
    _opChain = next.catchError((_) {});
    return next;
  }

  @override
  Future<void> configureAudioContext(AudioContext context) =>
      _enqueue(() => _player.setAudioContext(context));

  @override
  Future<void> preloadAsset(String assetPath) => _enqueue(() async {
        try {
          await _player.setSource(
            _sourceCache.putIfAbsent(assetPath, () => AssetSource(assetPath)),
          );
          _preloadedAsset = assetPath;
        } catch (_) {
          _preloadedAsset = null;
        }
      });

  @override
  Future<void> playPreloaded(String assetPath) => _enqueue(() async {
        if (_preloadedAsset == assetPath) {
          try {
            await _player.stop();
            await _player.resume();
            return;
          } catch (_) {
            _preloadedAsset = null;
          }
        }
        await _player.stop();
        await _player.play(
          _sourceCache.putIfAbsent(assetPath, () => AssetSource(assetPath)),
        );
      });

  @override
  Future<void> setReleaseMode(ReleaseMode mode) =>
      _enqueue(() => _player.setReleaseMode(mode));

  @override
  Future<void> setPlayerMode(PlayerMode mode) =>
      _enqueue(() => _player.setPlayerMode(mode));

  @override
  Future<void> setVolume(double volume) =>
      _enqueue(() => _player.setVolume(volume));

  @override
  Future<void> playAsset(String assetPath) => _enqueue(
        () => _player.play(
          _sourceCache.putIfAbsent(assetPath, () => AssetSource(assetPath)),
        ),
      );

  @override
  Future<void> pause() => _enqueue(() => _player.pause());

  @override
  Future<void> resume() => _enqueue(() => _player.resume());

  @override
  Future<void> stop() => _enqueue(() => _player.stop());

  @override
  Future<void> dispose() {
    _disposed = true;
    _completeSub?.cancel();
    _completeSub = null;
    return _opChain.then((_) => _player.dispose()).catchError((_) {});
  }
}

typedef AudioHandleFactory = AudioPlayerHandle Function();

/// Manages Sky Rush music and pooled low-latency sound effects cleanly.
class AudioManager {
  AudioManager({AudioHandleFactory? handleFactory})
      : _isDefaultFactory = handleFactory == null,
        _handleFactory = handleFactory ?? (() => _RealAudioPlayerHandle());

  final bool _isDefaultFactory;
  final AudioHandleFactory _handleFactory;
  static const MethodChannel _nativeSfxChannel =
      MethodChannel('com.skyrush.sky_rush/sfx');
  bool _nativeAndroidSfxActive = false;

  static const int _flapPoolSize = 3;
  static const int _coinPoolSize = 2;

  AudioPlayerHandle? _bgmPlayer;
  final List<AudioPlayerHandle> _flapPool = [];
  int _flapPoolIndex = 0;

  final List<AudioPlayerHandle> _coinPool = [];
  int _coinPoolIndex = 0;

  AudioPlayerHandle? _scorePlayer;
  AudioPlayerHandle? _hitPlayer;
  AudioPlayerHandle? _clickPlayer;
  AudioPlayerHandle? _gameOverPlayer;
  AudioPlayerHandle? _newRecordPlayer;
  AudioPlayerHandle? _purchasePlayer;
  AudioPlayerHandle? _rewardPlayer;
  AudioPlayerHandle? _revivePlayer;

  bool _initialized = false;
  bool _disposed = false;
  bool _soundEnabled = true;
  bool _musicEnabled = true;
  bool _bgmStarted = false;
  bool _bgmPausedByLifecycle = false;
  bool _bgmPausedExplicitly = false;
  bool _appBackgrounded = false;
  bool _bgmPausedByAppBackground = false;
  bool _resumeMusicPendingForeground = false;
  bool _bgmDeferredStartInBackground = false;

  DateTime _lastFlapAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastCoinAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastClickAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _bgmRecoveryTimer;

  bool get isInitialized => _initialized;
  bool get isDisposed => _disposed;
  bool get isSoundEnabled => _soundEnabled;
  bool get isMusicEnabled => _musicEnabled;
  bool get isAppBackgrounded => _appBackgrounded;
  bool get isBgmActive =>
      _bgmStarted &&
      _musicEnabled &&
      !_bgmPausedByLifecycle &&
      !_bgmPausedExplicitly &&
      !_bgmPausedByAppBackground &&
      !_appBackgrounded &&
      !_disposed;

  static final AudioContext _bgmAudioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.game,
      // Keep BGM resilient against transient Android notifications or WebView chimes;
      // AdService and GameplayScreen explicitly pause/resume music on ads & backgrounding.
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  static final AudioContext _sfxAudioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  Future<void> init({
    required bool soundEnabled,
    required bool musicEnabled,
  }) async {
    _soundEnabled = soundEnabled;
    _musicEnabled = musicEnabled;

    if (_initialized || _disposed) return;

    try {
      final bgm = _isDefaultFactory
          ? _RealAudioPlayerHandle(onLoopComplete: _handleBgmCompletedUnexpectedly)
          : _handleFactory();
      _bgmPlayer = bgm;
      if (bgm is PreloadableAudioPlayerHandle) {
        await bgm.configureAudioContext(_bgmAudioContext);
      }
      await bgm.setReleaseMode(ReleaseMode.loop);
      await bgm.setVolume(0.35);

      if (_isDefaultFactory &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        try {
          final ok = await _nativeSfxChannel.invokeMethod<bool>(
            'preloadAll',
            <String, Object>{
              'assets': <String>[
                AssetPaths.audioFlap,
                AssetPaths.audioCoin,
                AssetPaths.audioScore,
                AssetPaths.audioHit,
                AssetPaths.audioClick,
                AssetPaths.audioGameOver,
                AssetPaths.audioNewRecord,
                AssetPaths.audioPurchase,
                AssetPaths.audioReward,
                AssetPaths.audioRevive,
              ],
            },
          );
          _nativeAndroidSfxActive = ok == true;
        } catch (_) {
          _nativeAndroidSfxActive = false;
        }
      }

      if (!_nativeAndroidSfxActive) {
        for (var i = 0; i < _flapPoolSize; i++) {
          _flapPool.add(
            await _createSfxPlayer(
              volume: 0.62,
              lowLatency: true,
              preloadPath: AssetPaths.audioFlap,
            ),
          );
        }
        for (var i = 0; i < _coinPoolSize; i++) {
          _coinPool.add(
            await _createSfxPlayer(
              volume: 0.72,
              lowLatency: true,
              preloadPath: AssetPaths.audioCoin,
            ),
          );
        }

        _scorePlayer = await _createSfxPlayer(
          volume: 0.70,
          lowLatency: true,
          preloadPath: AssetPaths.audioScore,
        );
        _hitPlayer = await _createSfxPlayer(
          volume: 0.85,
          lowLatency: true,
          preloadPath: AssetPaths.audioHit,
        );
        _clickPlayer = await _createSfxPlayer(
          volume: 0.58,
          lowLatency: true,
          preloadPath: AssetPaths.audioClick,
        );
        _gameOverPlayer = await _createSfxPlayer(
          volume: 0.75,
          lowLatency: true,
          preloadPath: AssetPaths.audioGameOver,
        );
        _newRecordPlayer = await _createSfxPlayer(
          volume: 0.82,
          lowLatency: true,
          preloadPath: AssetPaths.audioNewRecord,
        );
        _purchasePlayer = await _createSfxPlayer(
          volume: 0.78,
          lowLatency: true,
          preloadPath: AssetPaths.audioPurchase,
        );
        _rewardPlayer = await _createSfxPlayer(
          volume: 0.78,
          lowLatency: true,
          preloadPath: AssetPaths.audioReward,
        );
        _revivePlayer = await _createSfxPlayer(
          volume: 0.78,
          lowLatency: true,
          preloadPath: AssetPaths.audioRevive,
        );
      }

      _initialized = true;
    } catch (e) {
      debugPrint('AudioManager init fallback (audio disabled): $e');
    }
  }

  void _handleBgmCompletedUnexpectedly() {
    if (_disposed ||
        !_musicEnabled ||
        _bgmPausedByLifecycle ||
        _bgmPausedByAppBackground ||
        _appBackgrounded ||
        !_bgmStarted) {
      return;
    }
    unawaited(_safeCall(() => _bgmPlayer?.playAsset(AssetPaths.audioBgm)));
  }

  Future<void> _playNativeSfx(
    String assetPath,
    double volume, {
    AudioPlayerHandle? fallbackPlayer,
  }) async {
    try {
      final played = await _nativeSfxChannel.invokeMethod<bool>(
        'play',
        <String, Object>{'asset': assetPath, 'volume': volume},
      );
      if (played == true || _disposed || !_soundEnabled || _appBackgrounded) {
        return;
      }
    } catch (_) {
      if (_disposed || !_soundEnabled || _appBackgrounded) return;
    }

    // Fallback via zero-poller SoundPool handle if native preload has not settled yet.
    final fallback = fallbackPlayer ??
        (_scorePlayer ??= await _createSfxPlayer(
          volume: volume,
          lowLatency: true,
        ));
    await _replaySingle(fallback, assetPath);
  }

  Future<AudioPlayerHandle> _createSfxPlayer({
    required double volume,
    required bool lowLatency,
    String? preloadPath,
  }) async {
    final player = _handleFactory();
    if (lowLatency) {
      await player.setPlayerMode(PlayerMode.lowLatency);
    }
    if (player is PreloadableAudioPlayerHandle) {
      await player.configureAudioContext(_sfxAudioContext);
    }
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setVolume(volume);
    if (preloadPath != null && player is PreloadableAudioPlayerHandle) {
      await player.preloadAsset(preloadPath);
    }
    return player;
  }

  void updatePreferences({
    required bool soundEnabled,
    required bool musicEnabled,
  }) {
    final musicChanged = _musicEnabled != musicEnabled;
    _soundEnabled = soundEnabled;
    _musicEnabled = musicEnabled;

    if (!soundEnabled) {
      unawaited(_stopAllSfx());
    }

    if (musicChanged) {
      if (musicEnabled) {
        _bgmPausedExplicitly = false;
        if (!_appBackgrounded) {
          unawaited(startMusic());
        } else {
          _resumeMusicPendingForeground = true;
        }
      } else {
        _bgmPausedExplicitly = false;
        _bgmPausedByAppBackground = false;
        _resumeMusicPendingForeground = false;
        _bgmDeferredStartInBackground = false;
        unawaited(stopMusic());
      }
    }
  }

  Future<void> startMusic() async {
    if (!_initialized || _disposed || !_musicEnabled) return;
    if (_appBackgrounded) {
      // Defer starting/resuming until app returns to foreground (unmuted).
      if (!_bgmStarted) {
        _bgmDeferredStartInBackground = true;
      } else if (!_bgmPausedByLifecycle && !_bgmPausedExplicitly) {
        _bgmPausedByAppBackground = true;
      }
      return;
    }
    if (_bgmStarted) {
      if (_bgmPausedByLifecycle ||
          _bgmPausedByAppBackground ||
          _bgmPausedExplicitly) {
        _bgmPausedByLifecycle = false;
        _bgmPausedByAppBackground = false;
        _bgmPausedExplicitly = false;
        _resumeMusicPendingForeground = false;
        await _safeCall(() => _bgmPlayer?.resume());
      }
      return;
    }
    _bgmStarted = true;
    _bgmPausedByLifecycle = false;
    _bgmPausedByAppBackground = false;
    _bgmPausedExplicitly = false;
    _resumeMusicPendingForeground = false;
    _bgmDeferredStartInBackground = false;
    await _safeCall(() => _bgmPlayer?.playAsset(AssetPaths.audioBgm));
  }

  Future<void> pauseMusic({bool fromLifecycle = false}) async {
    _bgmRecoveryTimer?.cancel();
    _bgmRecoveryTimer = null;
    if (!_initialized || _disposed || !_bgmStarted) return;
    if (fromLifecycle) {
      _bgmPausedByLifecycle = true;
    } else {
      _bgmPausedExplicitly = true;
      _bgmPausedByAppBackground = false;
      _resumeMusicPendingForeground = false;
    }
    await _safeCall(() => _bgmPlayer?.pause());
  }

  Future<void> resumeMusic() async {
    if (!_initialized || _disposed || !_musicEnabled) return;
    _bgmPausedByLifecycle = false;
    _bgmPausedExplicitly = false;
    if (_appBackgrounded) {
      if (_bgmStarted) {
        _resumeMusicPendingForeground = true;
      } else {
        _bgmDeferredStartInBackground = true;
      }
      return;
    }
    _bgmPausedByAppBackground = false;
    _resumeMusicPendingForeground = false;
    if (_bgmStarted) {
      await _safeCall(() => _bgmPlayer?.resume());
      if (_bgmPlayer is PreloadableAudioPlayerHandle) {
        // Guard against Android AudioFocus rejection while fullscreen ad AudioFocus settles.
        _bgmRecoveryTimer?.cancel();
        _bgmRecoveryTimer = Timer(const Duration(milliseconds: 350), () {
          _bgmRecoveryTimer = null;
          if (_disposed ||
              !_musicEnabled ||
              _bgmPausedByLifecycle ||
              _bgmPausedExplicitly ||
              _bgmPausedByAppBackground ||
              _appBackgrounded ||
              !_bgmStarted) {
            return;
          }
          unawaited(_safeCall(() => _bgmPlayer?.resume()));
        });
      }
    } else {
      await startMusic();
    }
  }

  Future<void> stopMusic() async {
    _bgmRecoveryTimer?.cancel();
    _bgmRecoveryTimer = null;
    if (!_initialized || _disposed) return;
    _bgmStarted = false;
    _bgmPausedByLifecycle = false;
    _bgmPausedExplicitly = false;
    _bgmPausedByAppBackground = false;
    _resumeMusicPendingForeground = false;
    _bgmDeferredStartInBackground = false;
    await _safeCall(() => _bgmPlayer?.stop());
  }

  /// Idempotently halts all BGM, timers, and active SFX when app backgrounds.
  Future<void> onAppBackgrounded() async {
    if (_disposed || _appBackgrounded) return;
    _appBackgrounded = true;
    _bgmRecoveryTimer?.cancel();
    _bgmRecoveryTimer = null;

    if (_initialized) {
      if (_bgmStarted &&
          _musicEnabled &&
          !_bgmPausedByLifecycle &&
          !_bgmPausedExplicitly) {
        _bgmPausedByAppBackground = true;
      }
      if (_bgmStarted) {
        await _safeCall(() => _bgmPlayer?.pause());
      }
      await _stopAllSfx();
    }
  }

  /// Idempotently restores audio on foreground only when allowed and unmuted.
  Future<void> onAppResumed({required bool allowBgmResume}) async {
    if (_disposed || !_appBackgrounded) return;
    _appBackgrounded = false;

    final shouldRestore = _bgmPausedByAppBackground ||
        _resumeMusicPendingForeground ||
        _bgmDeferredStartInBackground;
    _bgmPausedByAppBackground = false;
    _resumeMusicPendingForeground = false;
    _bgmDeferredStartInBackground = false;

    if (!shouldRestore || !allowBgmResume || !_initialized || !_musicEnabled) {
      return;
    }
    if (_bgmPausedByLifecycle || _bgmPausedExplicitly) return;

    if (_bgmStarted) {
      await _safeCall(() => _bgmPlayer?.resume());
    } else {
      await startMusic();
    }
  }

  Future<void> playFlap() async {
    if (!_canPlaySfx()) return;
    final now = DateTime.now();
    if (now.difference(_lastFlapAt).inMilliseconds < 55) return;
    _lastFlapAt = now;

    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioFlap, 0.62));
      return;
    }
    if (_flapPool.isEmpty) return;
    final player = _flapPool[_flapPoolIndex];
    _flapPoolIndex = (_flapPoolIndex + 1) % _flapPool.length;
    await _safeCall(() {
      if (player is PreloadableAudioPlayerHandle) {
        return player.playPreloaded(AssetPaths.audioFlap);
      }
      return player.playAsset(AssetPaths.audioFlap);
    });
  }

  Future<void> playCoin() async {
    if (!_canPlaySfx()) return;
    final now = DateTime.now();
    if (now.difference(_lastCoinAt).inMilliseconds < 65) return;
    _lastCoinAt = now;

    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioCoin, 0.72));
      return;
    }
    if (_coinPool.isEmpty) return;
    final player = _coinPool[_coinPoolIndex];
    _coinPoolIndex = (_coinPoolIndex + 1) % _coinPool.length;
    await _safeCall(() {
      if (player is PreloadableAudioPlayerHandle) {
        return player.playPreloaded(AssetPaths.audioCoin);
      }
      return player.playAsset(AssetPaths.audioCoin);
    });
  }

  Future<void> playScore() async {
    if (!_canPlaySfx()) return;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioScore, 0.70));
      return;
    }
    await _replaySingle(_scorePlayer, AssetPaths.audioScore);
  }

  Future<void> playHit() async {
    if (!_canPlaySfx()) return;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioHit, 0.85));
      return;
    }
    await _replaySingle(_hitPlayer, AssetPaths.audioHit);
  }

  Future<void> playClick() async {
    if (!_canPlaySfx()) return;
    final now = DateTime.now();
    if (now.difference(_lastClickAt).inMilliseconds < 50) return;
    _lastClickAt = now;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioClick, 0.58));
      return;
    }
    await _replaySingle(_clickPlayer, AssetPaths.audioClick);
  }

  Future<void> playGameOver() async {
    if (!_canPlaySfx()) return;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioGameOver, 0.75));
      return;
    }
    await _replaySingle(_gameOverPlayer, AssetPaths.audioGameOver);
  }

  Future<void> playNewRecord() async {
    if (!_canPlaySfx()) return;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioNewRecord, 0.82));
      return;
    }
    await _replaySingle(_newRecordPlayer, AssetPaths.audioNewRecord);
  }

  Future<void> playPurchase() async {
    if (!_canPlaySfx()) return;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioPurchase, 0.78));
      return;
    }
    await _replaySingle(_purchasePlayer, AssetPaths.audioPurchase);
  }

  Future<void> playReward() async {
    if (!_canPlaySfx()) return;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioReward, 0.78));
      return;
    }
    await _replaySingle(_rewardPlayer, AssetPaths.audioReward);
  }

  Future<void> playRevive() async {
    if (!_canPlaySfx()) return;
    if (_nativeAndroidSfxActive) {
      unawaited(_playNativeSfx(AssetPaths.audioRevive, 0.78));
      return;
    }
    await _replaySingle(_revivePlayer, AssetPaths.audioRevive);
  }

  bool _canPlaySfx() =>
      _initialized && !_disposed && _soundEnabled && !_appBackgrounded;

  Future<void> _replaySingle(
    AudioPlayerHandle? player,
    String assetPath,
  ) async {
    if (player == null) return;
    await _safeCall(() async {
      if (player is PreloadableAudioPlayerHandle) {
        await player.playPreloaded(assetPath);
        return;
      }
      await player.stop();
      await player.playAsset(assetPath);
    });
  }

  Future<void> _stopAllSfx() async {
    if (_nativeAndroidSfxActive) {
      try {
        await _nativeSfxChannel.invokeMethod<bool>('stopAll');
      } catch (_) {}
    }
    for (final p in _flapPool) {
      await _safeCall(() => p.stop());
    }
    for (final p in _coinPool) {
      await _safeCall(() => p.stop());
    }
    await _safeCall(() => _scorePlayer?.stop());
    await _safeCall(() => _hitPlayer?.stop());
    await _safeCall(() => _clickPlayer?.stop());
    await _safeCall(() => _gameOverPlayer?.stop());
    await _safeCall(() => _newRecordPlayer?.stop());
    await _safeCall(() => _purchasePlayer?.stop());
    await _safeCall(() => _rewardPlayer?.stop());
    await _safeCall(() => _revivePlayer?.stop());
  }

  Future<void> _safeCall(Future<void>? Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Audio playback ignored: $e');
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _appBackgrounded = true;
    _bgmRecoveryTimer?.cancel();
    _bgmRecoveryTimer = null;
    _bgmStarted = false;
    _bgmPausedByLifecycle = false;
    _bgmPausedByAppBackground = false;
    _resumeMusicPendingForeground = false;
    await _stopAllSfx();
    await _safeCall(() => _bgmPlayer?.stop());
    await _safeCall(() => _bgmPlayer?.dispose());
    for (final p in _flapPool) {
      await _safeCall(() => p.dispose());
    }
    _flapPool.clear();
    for (final p in _coinPool) {
      await _safeCall(() => p.dispose());
    }
    _coinPool.clear();
    await _safeCall(() => _scorePlayer?.dispose());
    await _safeCall(() => _hitPlayer?.dispose());
    await _safeCall(() => _clickPlayer?.dispose());
    await _safeCall(() => _gameOverPlayer?.dispose());
    await _safeCall(() => _newRecordPlayer?.dispose());
    await _safeCall(() => _purchasePlayer?.dispose());
    await _safeCall(() => _rewardPlayer?.dispose());
    await _safeCall(() => _revivePlayer?.dispose());
  }
}
