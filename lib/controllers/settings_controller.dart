import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/core/utils/haptic_service.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/daily_reward_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';

/// Application-level settings, persistence, and persistent player stats controller.
class SettingsController extends GetxController {
  SettingsController({
    required StorageService storageService,
    required AudioManager audioManager,
  })  : _storage = storageService,
        _audio = audioManager;

  final StorageService _storage;
  final AudioManager _audio;

  final RxBool soundEnabled = true.obs;
  final RxBool musicEnabled = true.obs;
  final RxBool vibrationEnabled = true.obs;
  final RxBool dynamicDayNightEnabled = true.obs;
  final RxBool weatherEffectsEnabled = true.obs;
  final RxString localPlayerName = ''.obs;
  final RxBool hasCompletedPlayerSetup = false.obs;
  final RxInt bestScore = 0.obs;
  final RxInt totalGamesPlayed = 0.obs;

  bool _initialized = false;
  Future<void>? _initInFlight;

  AudioManager get audioManager => _audio;

  /// Saves the player's local device nickname (strictly separate from the
  /// official Google Play Games gamer profile name).
  Future<bool> saveLocalPlayerName(
    String rawName, {
    bool markSetupCompleted = true,
  }) async {
    final cleaned = rawName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) {
      return false;
    }
    final bounded =
        cleaned.length > 20 ? cleaned.substring(0, 20).trim() : cleaned;
    localPlayerName.value = bounded;
    await _storage.setPlayerDisplayName(bounded);
    if (markSetupCompleted && !hasCompletedPlayerSetup.value) {
      hasCompletedPlayerSetup.value = true;
      await _storage.setNameSetupCompleted(true);
    }
    return true;
  }

  /// Marks first-launch player setup done so guest players can enter freely.
  Future<void> skipPlayerNameSetupAsGuest() async {
    if (localPlayerName.value.trim().isEmpty) {
      localPlayerName.value = 'Guest Pilot';
      await _storage.setPlayerDisplayName(localPlayerName.value);
    }
    hasCompletedPlayerSetup.value = true;
    await _storage.setNameSetupCompleted(true);
  }

  /// Enables or disables dynamic day/night sky cycles during gameplay.
  Future<void> toggleDynamicDayNight([bool? value]) async {
    final next = value ?? !dynamicDayNightEnabled.value;
    if (dynamicDayNightEnabled.value == next) return;
    dynamicDayNightEnabled.value = next;
    await _storage.setDynamicDayNightEnabled(next);
  }

  /// Enables or disables atmospheric weather particle effects during gameplay.
  Future<void> toggleWeatherEffects([bool? value]) async {
    final next = value ?? !weatherEffectsEnabled.value;
    if (weatherEffectsEnabled.value == next) return;
    weatherEffectsEnabled.value = next;
    await _storage.setWeatherEffectsEnabled(next);
  }

  /// Loads preferences, initializes audio, economy, skins, ads, IAP, and missions.
  Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initInFlight ??= _runInitialize();
  }

  Future<void> _runInitialize() async {
    try {
    await _storage.init();

    soundEnabled.value = _storage.getSoundEnabled();
    musicEnabled.value = _storage.getMusicEnabled();
    vibrationEnabled.value = _storage.getVibrationEnabled();
    dynamicDayNightEnabled.value = _storage.getDynamicDayNightEnabled();
    weatherEffectsEnabled.value = _storage.getWeatherEffectsEnabled();
    localPlayerName.value = _storage.getPlayerDisplayName();
    hasCompletedPlayerSetup.value = _storage.getNameSetupCompleted();
    bestScore.value = _storage.getBestScore();
    totalGamesPlayed.value = _storage.getTotalGamesPlayed();

    await _audio.init(
      soundEnabled: soundEnabled.value,
      musicEnabled: musicEnabled.value,
    );

    if (Get.isRegistered<AnalyticsManager>()) {
      final analytics = Get.find<AnalyticsManager>();
      await analytics.load();
      await analytics.logGameSessionStart();
    }
    if (Get.isRegistered<CoinManager>()) {
      await Get.find<CoinManager>().initialize();
    }
    if (Get.isRegistered<BirdSkinManager>()) {
      await Get.find<BirdSkinManager>().initialize();
    }
    if (Get.isRegistered<DailyRewardManager>()) {
      await Get.find<DailyRewardManager>().initialize();
    }
    if (Get.isRegistered<MissionManager>()) {
      final nonDefaultCount = Get.isRegistered<BirdSkinManager>()
          ? Get.find<BirdSkinManager>().nonDefaultUnlockedCount
          : 0;
      await Get.find<MissionManager>().initialize(
        unlockedNonDefaultBirds: nonDefaultCount,
        totalGamesPlayed: totalGamesPlayed.value,
      );
    }
    if (Get.isRegistered<AdManager>()) {
      // Never block splash navigation on external AdMob SDK startup
      unawaited(
        Get.find<AdManager>().initialize().catchError((Object e) {
          debugPrint('AdManager init ignored: $e');
        }),
      );
    }
    if (Get.isRegistered<IAPManager>()) {
      // Never block splash navigation on Google Play Billing network calls
      unawaited(
        Get.find<IAPManager>().initialize().catchError((Object e) {
          debugPrint('IAPManager init ignored: $e');
        }),
      );
    }
    if (Get.isRegistered<LeaderboardController>()) {
      unawaited(
        Get.find<LeaderboardController>()
            .initializeOnLaunch()
            .catchError((Object e) {
          debugPrint('LeaderboardController init ignored: $e');
        }),
      );
    }

      if (musicEnabled.value) {
        await _audio.startMusic();
      }
      _initialized = true;
    } catch (_) {
      _initInFlight = null;
      rethrow;
    }
  }

  Future<void> toggleSound([bool? value]) async {
    final next = value ?? !soundEnabled.value;
    soundEnabled.value = next;
    _audio.updatePreferences(
      soundEnabled: next,
      musicEnabled: musicEnabled.value,
    );
    await _storage.setSoundEnabled(next);
    if (next) {
      await _audio.playClick();
    }
    await HapticService.selection(enabled: vibrationEnabled.value);
  }

  Future<void> toggleMusic([bool? value]) async {
    final next = value ?? !musicEnabled.value;
    musicEnabled.value = next;
    _audio.updatePreferences(
      soundEnabled: soundEnabled.value,
      musicEnabled: next,
    );
    await _storage.setMusicEnabled(next);
    await _audio.playClick();
    await HapticService.selection(enabled: vibrationEnabled.value);
  }

  Future<void> toggleVibration([bool? value]) async {
    final next = value ?? !vibrationEnabled.value;
    vibrationEnabled.value = next;
    await _storage.setVibrationEnabled(next);
    await _audio.playClick();
    await HapticService.light(enabled: next);
  }

  Future<void> playButtonFeedback() async {
    await _audio.playClick();
    await HapticService.selection(enabled: vibrationEnabled.value);
  }

  Future<void> updateBestScoreIfHigher(
    int score, {
    bool persist = true,
  }) async {
    if (score > bestScore.value) {
      bestScore.value = score;
      if (persist) {
        await _storage.setBestScore(score);
      }
    }
  }

  Future<void> flushBestScore() async {
    if (bestScore.value > _storage.getBestScore()) {
      await _storage.setBestScore(bestScore.value);
    }
  }

  Future<bool> recordRunCompleted(
    int score, {
    required int previousBest,
  }) async {
    final nextGames = totalGamesPlayed.value + 1;
    totalGamesPlayed.value = nextGames;
    await _storage.setTotalGamesPlayed(nextGames);

    final beatRecord = score > previousBest && score > 0;
    if (score > bestScore.value ||
        (beatRecord && _storage.getBestScore() < score)) {
      bestScore.value = score;
      await _storage.setBestScore(score);
    }
    return beatRecord;
  }

  @override
  void onClose() {
    _audio.dispose();
    super.onClose();
  }
}
