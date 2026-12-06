import 'dart:async';

import 'package:get/get.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/utils/haptic_service.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';

/// Lifecycle states of an active Sky Rush match.
enum GamePlayState {
  ready,
  playing,
  paused,
  gameOver,
}

/// Manages active match score, coins, revive state, missions, and analytics.
class GameController extends GetxController {
  GameController({
    required SettingsController settingsController,
    CoinManager? coinManager,
    BirdSkinManager? skinManager,
    MissionManager? missionManager,
    AdManager? adManager,
    AnalyticsManager? analyticsManager,
    LeaderboardController? leaderboardController,
  })  : _settings = settingsController,
        _coins = coinManager,
        _skins = skinManager,
        _missions = missionManager,
        _ads = adManager,
        _analytics = analyticsManager,
        _leaderboard = leaderboardController;

  final SettingsController _settings;
  final CoinManager? _coins;
  final BirdSkinManager? _skins;
  final MissionManager? _missions;
  final AdManager? _ads;
  final AnalyticsManager? _analytics;
  final LeaderboardController? _leaderboard;

  final Rx<GamePlayState> playState = GamePlayState.ready.obs;
  final RxBool isGameplayScreenOpen = false.obs;
  final RxInt score = 0.obs;
  final RxInt bestScoreBeforeRun = 0.obs;
  final RxBool isNewRecord = false.obs;
  final RxBool hasRevivedThisRun = false.obs;
  final RxInt scorePulseTick = 0.obs;

  int get bestScore => _settings.bestScore.value;
  int get totalGamesPlayed => _settings.totalGamesPlayed.value;

  void prepareNewRun() {
    score.value = 0;
    bestScoreBeforeRun.value = _settings.bestScore.value;
    isNewRecord.value = false;
    hasRevivedThisRun.value = false;
    _coins?.startNewRun();
    playState.value = GamePlayState.ready;
  }

  void startPlaying() {
    if (playState.value == GamePlayState.playing) return;
    playState.value = GamePlayState.playing;
    final skinId = _skins?.selectedSkinId.value ?? 'classic';
    unawaited(_analytics?.logGameStart(skinId: skinId));
  }

  void onBirdFlap() {
    unawaited(_settings.audioManager.playFlap());
    unawaited(HapticService.light(enabled: _settings.vibrationEnabled.value));
  }

  Future<void> onCoinCollected({int value = GameConfig.coinValue}) async {
    final added = await (_coins?.collectGameplayCoin(
          value: value,
          persistImmediately: false,
        ) ??
        Future.value(false));
    if (added) {
      unawaited(_missions?.recordCoinsCollected(value, deferPersist: true));
    }
  }

  void incrementScore() {
    if (playState.value != GamePlayState.playing) return;
    final next = score.value + 1;
    score.value = next;
    scorePulseTick.value++;

    if (next > bestScoreBeforeRun.value && next > 0) {
      isNewRecord.value = true;
    }
    if (next > 0 && next % GameConfig.streakBonusInterval == 0) {
      unawaited(onCoinCollected(value: GameConfig.streakBonusCoins));
    }
    unawaited(_settings.updateBestScoreIfHigher(next, persist: false));
    unawaited(
      _missions?.recordPointScored(
        currentRunScore: next,
        deferPersist: true,
      ),
    );

    unawaited(_settings.audioManager.playScore());
    unawaited(HapticService.selection(enabled: _settings.vibrationEnabled.value));
  }

  void recordPlaySeconds(int seconds) {
    if (seconds <= 0) return;
    unawaited(_missions?.recordPlaySeconds(seconds, deferPersist: true));
  }

  /// Flushes batched gameplay coins, missions, analytics, and best score outside the frame loop.
  Future<void> flushProgress() async {
    await _coins?.flushPendingCoins();
    await _missions?.flush();
    await _settings.flushBestScore();
    await _analytics?.flush();
  }

  void onReviveUsed() {
    hasRevivedThisRun.value = true;
    playState.value = GamePlayState.playing;
    unawaited(_settings.audioManager.playRevive());
    unawaited(HapticService.light(enabled: _settings.vibrationEnabled.value));
  }

  void pauseGame() {
    if (playState.value != GamePlayState.playing) return;
    playState.value = GamePlayState.paused;
    unawaited(flushProgress());
    unawaited(_settings.audioManager.pauseMusic());
  }

  void resumeGame() {
    if (playState.value != GamePlayState.paused) return;
    playState.value = GamePlayState.playing;
    if (_settings.musicEnabled.value) {
      unawaited(_settings.audioManager.resumeMusic());
    }
  }

  Future<void> triggerGameOver() async {
    if (playState.value == GamePlayState.gameOver) return;
    playState.value = GamePlayState.gameOver;

    // Trigger audio & heavy impact immediately before SharedPreferences writes.
    unawaited(_settings.audioManager.playHit());
    unawaited(HapticService.heavy(enabled: _settings.vibrationEnabled.value));

    final finalScore = score.value;
    await _coins?.flushPendingCoins();
    final beatBest = await _settings.recordRunCompleted(
      finalScore,
      previousBest: bestScoreBeforeRun.value,
    );
    if (beatBest) {
      isNewRecord.value = true;
    }

    await _missions?.recordGameCompleted(runScore: finalScore);

    final runCoins = _coins?.runCoinsCollected.value ?? 0;
    final skinId = _skins?.selectedSkinId.value ?? 'classic';
    unawaited(
      _analytics?.logGameOver(
        score: finalScore,
        coinsCollected: runCoins,
        skinId: skinId,
      ),
    );
    if (runCoins > 0) {
      unawaited(
        _analytics?.logCoinCollection(amount: runCoins, source: 'gameplay'),
      );
    }
    unawaited(_analytics?.flush());
    if (finalScore > 0) {
      unawaited(_leaderboard?.submitScoreAfterGame(finalScore));
    }

    Future.delayed(const Duration(milliseconds: 220), () {
      if (playState.value != GamePlayState.gameOver) return;
      if (isNewRecord.value) {
        unawaited(_settings.audioManager.playNewRecord());
      } else {
        unawaited(_settings.audioManager.playGameOver());
      }
    });
  }

  /// Shows frequency-capped interstitial strictly between gameplay sessions.
  Future<void> maybeShowInterstitialBetweenSessions() async {
    await _ads?.maybeShowInterstitialAfterGameOver(
      totalGamesPlayed: totalGamesPlayed,
      isGameplayActive: playState.value == GamePlayState.playing,
    );
  }
}
