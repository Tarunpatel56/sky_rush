import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';

class _FakePreloadableAudioHandle extends _FakeAudioPlayerHandle
    implements PreloadableAudioPlayerHandle {
  AudioContext? configuredContext;
  final List<String> preloadedAssets = [];
  final List<String> preloadedPlayedAssets = [];

  @override
  Future<void> configureAudioContext(AudioContext context) async {
    configuredContext = context;
  }

  @override
  Future<void> preloadAsset(String assetPath) async {
    preloadedAssets.add(assetPath);
  }

  @override
  Future<void> playPreloaded(String assetPath) async {
    preloadedPlayedAssets.add(assetPath);
  }
}

class _FakeAudioPlayerHandle implements AudioPlayerHandle {
  final List<String> playedAssets = [];
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  int disposeCount = 0;
  ReleaseMode? releaseMode;
  double? volume;

  @override
  Future<void> dispose() async {
    disposeCount++;
  }

  @override
  Future<void> pause() async {
    pauseCount++;
  }

  @override
  Future<void> playAsset(String assetPath) async {
    playedAssets.add(assetPath);
  }

  @override
  Future<void> resume() async {
    resumeCount++;
  }

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> setReleaseMode(ReleaseMode mode) async {
    releaseMode = mode;
  }

  @override
  Future<void> setVolume(double volume) async {
    this.volume = volume;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SharedPreferences persistence & SettingsController', () {
    test('persists sound, music, vibration, best score, and games played across sessions', () async {
      SharedPreferences.setMockInitialValues({});

      final handles1 = <_FakeAudioPlayerHandle>[];
      final storage1 = StorageService();
      final audio1 = AudioManager(
        handleFactory: () {
          final h = _FakeAudioPlayerHandle();
          handles1.add(h);
          return h;
        },
      );
      final settings1 = SettingsController(
        storageService: storage1,
        audioManager: audio1,
      );
      await settings1.initialize();

      expect(settings1.soundEnabled.value, isTrue);
      expect(settings1.musicEnabled.value, isTrue);
      expect(settings1.vibrationEnabled.value, isTrue);
      expect(settings1.bestScore.value, equals(0));

      await settings1.toggleSound(false);
      await settings1.toggleMusic(false);
      await settings1.toggleVibration(false);
      await settings1.recordRunCompleted(14, previousBest: 0);

      settings1.onClose();

      // Re-create a brand new session reading from SharedPreferences
      final storage2 = StorageService();
      final audio2 = AudioManager(
        handleFactory: () => _FakeAudioPlayerHandle(),
      );
      final settings2 = SettingsController(
        storageService: storage2,
        audioManager: audio2,
      );
      await settings2.initialize();

      expect(settings2.soundEnabled.value, isFalse);
      expect(settings2.musicEnabled.value, isFalse);
      expect(settings2.vibrationEnabled.value, isFalse);
      expect(settings2.bestScore.value, equals(14));
      expect(settings2.totalGamesPlayed.value, equals(1));
      settings2.onClose();
    });
  });

  group('GameController scoring & New Record logic', () {
    test('awards points, prevents duplicate gameOver, and flags New Record only when > previousBest', () async {
      SharedPreferences.setMockInitialValues({
        AppConstants.keyBestScore: 3,
      });

      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _FakeAudioPlayerHandle());
      final settings = SettingsController(
        storageService: storage,
        audioManager: audio,
      );
      await settings.initialize();
      final gameCtrl = GameController(settingsController: settings);

      // Score 0 run is NOT a new record
      gameCtrl.prepareNewRun();
      gameCtrl.startPlaying();
      await gameCtrl.triggerGameOver();
      expect(gameCtrl.isNewRecord.value, isFalse);
      expect(settings.totalGamesPlayed.value, equals(1));

      // Duplicate triggerGameOver does not double-count totalGamesPlayed
      await gameCtrl.triggerGameOver();
      expect(settings.totalGamesPlayed.value, equals(1));

      // Score 4 run beats previous best (3)
      gameCtrl.prepareNewRun();
      gameCtrl.startPlaying();
      for (var i = 0; i < 4; i++) {
        gameCtrl.incrementScore();
      }
      await gameCtrl.triggerGameOver();
      expect(gameCtrl.score.value, equals(4));
      expect(gameCtrl.isNewRecord.value, isTrue);
      expect(settings.bestScore.value, equals(4));
      expect(storage.getBestScore(), equals(4));

      settings.onClose();
    });
  });

  group('AudioManager controls, deduplication & cleanup', () {
    test('respects SFX & music toggles, prevents duplicate BGM starts, and disposes players', () async {
      final created = <_FakeAudioPlayerHandle>[];
      final manager = AudioManager(
        handleFactory: () {
          final h = _FakeAudioPlayerHandle();
          created.add(h);
          return h;
        },
      );

      await manager.init(soundEnabled: true, musicEnabled: true);
      expect(manager.isInitialized, isTrue);
      expect(created.length, greaterThanOrEqualTo(8));

      final bgmHandle = created.first;
      await manager.startMusic();
      await manager.startMusic(); // Duplicate call should not replay BGM
      expect(bgmHandle.playedAssets.where((a) => a == AssetPaths.audioBgm).length, equals(1));

      // Sound toggle mutes SFX cleanly
      await manager.playFlap();
      final flapPlayed = created.expand((h) => h.playedAssets).where((a) => a == AssetPaths.audioFlap).length;
      expect(flapPlayed, equals(1));

      manager.updatePreferences(soundEnabled: false, musicEnabled: false);
      expect(bgmHandle.stopCount, greaterThanOrEqualTo(1));
      await manager.playScore();
      final scorePlayed = created.expand((h) => h.playedAssets).where((a) => a == AssetPaths.audioScore).length;
      expect(scorePlayed, equals(0));

      // Disposal releases all handles cleanly
      await manager.dispose();
      for (final h in created) {
        expect(h.disposeCount, equals(1));
      }
    });

    test('survives audio initialization error gracefully', () async {
      final failingManager = AudioManager(
        handleFactory: () => throw StateError('No audio device'),
      );
      await failingManager.init(soundEnabled: true, musicEnabled: true);
      expect(failingManager.isInitialized, isFalse);
      await failingManager.playFlap();
      await failingManager.dispose();
    });

    test('configures non-interrupting Android audio focus and preloads SFX assets', () async {
      final created = <_FakePreloadableAudioHandle>[];
      final manager = AudioManager(
        handleFactory: () {
          final h = _FakePreloadableAudioHandle();
          created.add(h);
          return h;
        },
      );

      await manager.init(soundEnabled: true, musicEnabled: true);

      final bgm = created.first;
      expect(bgm.configuredContext?.android.audioFocus, equals(AndroidAudioFocus.none));

      final sfxHandles = created.skip(1).toList();
      expect(sfxHandles, isNotEmpty);
      for (final h in sfxHandles) {
        expect(h.configuredContext?.android.audioFocus, equals(AndroidAudioFocus.none));
        expect(h.preloadedAssets, isNotEmpty);
      }

      await manager.playFlap();
      await manager.playScore();
      expect(
        sfxHandles.expand((h) => h.preloadedPlayedAssets),
        containsAll([AssetPaths.audioFlap, AssetPaths.audioScore]),
      );

      await manager.dispose();
    });
  });
}
