import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';
import 'package:sky_rush/screens/game_over/game_over_overlay.dart';
import 'package:sky_rush/screens/gameplay/pause_overlay.dart';
import 'package:sky_rush/widgets/custom_button.dart';

/// Main interactive gameplay screen hosting Flame `SkyRushGame`, live score &
/// coin HUD, Ready prompt, Pause overlay, and monetized Game Over overlay.
class GameplayScreen extends StatefulWidget {
  const GameplayScreen({
    super.key,
    this.gameOverride,
  });

  final SkyRushGame? gameOverride;

  @override
  State<GameplayScreen> createState() => _GameplayScreenState();
}

class _GameplayScreenState extends State<GameplayScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final GameController _gameController;
  late final SettingsController _settingsController;
  late final CoinManager? _coinManager;
  late final BirdSkinManager? _skinManager;
  late final AdManager? _adManager;
  late final SkyRushGame _game;
  late final AnimationController _scorePulseController;
  late final Animation<double> _scorePulseScale;
  Worker? _scorePulseWorker;
  Worker? _fullScreenAdWorker;
  Worker? _playStateWorker;
  Worker? _dayNightWorker;
  Worker? _weatherWorker;
  bool _appBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _gameController = Get.find<GameController>();
    _settingsController = Get.find<SettingsController>();
    _coinManager =
        Get.isRegistered<CoinManager>() ? Get.find<CoinManager>() : null;
    _skinManager = Get.isRegistered<BirdSkinManager>()
        ? Get.find<BirdSkinManager>()
        : null;
    _adManager = Get.isRegistered<AdManager>() ? Get.find<AdManager>() : null;

    _scorePulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _scorePulseScale = Tween<double>(begin: 1.32, end: 1.0).animate(
      CurvedAnimation(parent: _scorePulseController, curve: Curves.easeOutBack),
    );
    _scorePulseController.value = 1.0;
    _scorePulseWorker = ever<int>(_gameController.scorePulseTick, (tick) {
      if (tick > 0 && mounted) {
        _scorePulseController.forward(from: 0.0);
      }
    });

    _game = widget.gameOverride ??
        SkyRushGame(
          gameController: _gameController,
          skinManager: _skinManager,
          dynamicDayNightEnabled:
              _settingsController.dynamicDayNightEnabled.value,
          weatherEffectsEnabled:
              _settingsController.weatherEffectsEnabled.value,
          onGameOverSettled: _syncFlameEngineState,
        );

    _dayNightWorker = ever<bool>(
      _settingsController.dynamicDayNightEnabled,
      _game.setDynamicDayNightEnabled,
    );
    _weatherWorker = ever<bool>(
      _settingsController.weatherEffectsEnabled,
      _game.setWeatherEffectsEnabled,
    );

    final ads = _adManager;
    if (ads != null) {
      _fullScreenAdWorker = ever<bool>(ads.isShowingFullScreenAd, (_) {
        _syncFlameEngineState();
      });
    }
    _playStateWorker = ever<GamePlayState>(_gameController.playState, (state) {
      _syncFlameEngineState();
      if (state == GamePlayState.ready || state == GamePlayState.playing) {
        _adManager?.cancelPendingPreloads();
      } else if (state == GamePlayState.gameOver) {
        final adSvc = _adManager;
        if (adSvc != null && !adSvc.isRewardedReady.value) {
          unawaited(adSvc.preloadRewardedAd(respectBackoff: true));
        }
      }
    });

    _gameController.isGameplayScreenOpen.value = true;
    _gameController.prepareNewRun();
  }

  void _syncFlameEngineState() {
    if (!mounted) return;
    final state = _gameController.playState.value;
    final showingAd = _adManager?.isShowingFullScreenAd.value ?? false;
    final shouldPause = _appBackgrounded ||
        showingAd ||
        state == GamePlayState.paused ||
        (state == GamePlayState.gameOver && _game.hasSettledGameOver);
    if (shouldPause) {
      if (!_game.paused) {
        _game.pauseEngine();
      }
    } else {
      if (_game.paused) {
        _game.resumeEngine();
      }
    }
  }

  @override
  void didHaveMemoryPressure() {
    _game.trimMemory();
    PaintingBinding.instance.imageCache.clear();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (!_appBackgrounded) {
        _appBackgrounded = true;
        _adManager?.cancelPendingPreloads();
        if (_gameController.playState.value == GamePlayState.playing) {
          _game.pauseGameplay();
        }
        _syncFlameEngineState();
        // Idempotent guard if GameplayScreen is hosted standalone without SkyRushApp.
        unawaited(_settingsController.audioManager.onAppBackgrounded());
      }
      if (state == AppLifecycleState.detached) {
        _game.pauseEngine();
        if (widget.gameOverride == null) {
          _game.onDispose();
        }
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!_appBackgrounded) return;
      _appBackgrounded = false;
      _syncFlameEngineState();
      final showingAd = _adManager?.isShowingFullScreenAd.value ?? false;
      final allowBgmResume = !showingAd &&
          _settingsController.musicEnabled.value &&
          _gameController.playState.value != GamePlayState.paused;
      unawaited(
        _settingsController.audioManager.onAppResumed(
          allowBgmResume: allowBgmResume,
        ),
      );
    }
  }

  @override
  void dispose() {
    _gameController.isGameplayScreenOpen.value = false;
    WidgetsBinding.instance.removeObserver(this);
    _scorePulseWorker?.dispose();
    _fullScreenAdWorker?.dispose();
    _playStateWorker?.dispose();
    _dayNightWorker?.dispose();
    _weatherWorker?.dispose();
    _scorePulseController.dispose();
    unawaited(_gameController.flushProgress());
    _game.pauseEngine();
    if (widget.gameOverride == null) {
      _game.onDispose();
    }
    super.dispose();
  }

  void _handleBackNavigation() {
    final state = _gameController.playState.value;
    if (state == GamePlayState.playing) {
      _game.pauseGameplay();
      return;
    }
    if (state == GamePlayState.paused) {
      _game.resumeGameplay();
      return;
    }
    _leaveToHome(fromGameOver: state == GamePlayState.gameOver);
  }

  Future<void> _restartFromGameOver() async {
    await _gameController.maybeShowInterstitialBetweenSessions();
    if (!mounted) return;
    _game.restartGame();
  }

  Future<void> _leaveToHome({bool fromGameOver = false}) async {
    if (fromGameOver) {
      await _gameController.maybeShowInterstitialBetweenSessions();
      if (!mounted) return;
    }
    _game.pauseEngine();
    unawaited(_gameController.flushProgress());
    if (_settingsController.musicEnabled.value) {
      unawaited(_settingsController.audioManager.resumeMusic());
    }
    Get.back();
  }

  Future<void> _handleRewardedRevive() async {
    final ads = _adManager;
    if (ads == null) return;
    final res = await ads.showRewardedAd(
      placement: 'game_over_revive',
      isGameplayActive: _gameController.playState.value == GamePlayState.playing,
      onRewardEarned: (_) async {
        _game.reviveAfterAd();
      },
    );
    if (!res.rewardGranted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message ?? 'Ad did not complete. Revive unavailable.',
          ),
          backgroundColor: AppColors.deepNavy,
        ),
      );
    }
  }

  Future<void> _handleRewardedDoubleCoins() async {
    final ads = _adManager;
    final coins = _coinManager;
    if (ads == null || coins == null) return;
    final res = await ads.showRewardedAd(
      placement: 'game_over_double',
      isGameplayActive: _gameController.playState.value == GamePlayState.playing,
      onRewardEarned: (rewardId) =>
          coins.doubleRunCoinsAfterAd(rewardEventId: rewardId),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.rewardGranted
              ? 'Coins doubled!'
              : (res.message ?? 'Ad cancelled. Coins were not doubled.'),
        ),
        backgroundColor:
            res.rewardGranted ? AppColors.emeraldDark : AppColors.deepNavy,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.skyTop,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Flame 2D Canvas (GameWidget includes its own RepaintBoundary)
            GameWidget<SkyRushGame>(game: _game),

            // Live Gameplay HUD (isolated RepaintBoundaries avoid full-HUD raster invalidation)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Left stack: Best Score + Run Coin Counter
                        RepaintBoundary(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Obx(() {
                                final isRecord =
                                    _gameController.isNewRecord.value;
                                final best =
                                    _settingsController.bestScore.value;
                                return Container(
                                  constraints: const BoxConstraints(minHeight: 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isRecord
                                        ? AppColors.sunnyYellow
                                        : const Color(0xD9FFFBF0),
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: AppColors.inkOutline,
                                      width: 2,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isRecord
                                            ? Icons.auto_awesome_rounded
                                            : Icons.emoji_events_rounded,
                                        size: 16,
                                        color: AppColors.goldenOrange,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        isRecord ? 'REC: $best' : 'BEST: $best',
                                        style: const TextStyle(
                                          fontFamily: AppTextStyles.fontFamily,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textDark,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                              if (_coinManager != null) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xD9FFFBF0),
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: AppColors.inkOutline,
                                      width: 2,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Image.asset(
                                        AssetPaths.coinFull,
                                        width: 16,
                                        height: 16,
                                        cacheWidth: 48,
                                        errorBuilder: (_, _, _) => const Icon(
                                          Icons.monetization_on_rounded,
                                          size: 16,
                                          color: AppColors.sunnyYellow,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Obx(
                                        () => Text(
                                          '${_coinManager.runCoinsCollected.value}',
                                          style: const TextStyle(
                                            fontFamily:
                                                AppTextStyles.fontFamily,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textDark,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Center live score: RepaintBoundary inside ScaleTransition allows pure GPU matrix transform
                        Expanded(
                          child: Center(
                            child: ScaleTransition(
                              scale: _scorePulseScale,
                              child: RepaintBoundary(
                                child: Obx(
                                  () => Text(
                                    '${_gameController.score.value}',
                                    style: AppTextStyles.hudScore,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Pause button isolated from Canvas repaints and zero-blur shadow
                        RepaintBoundary(
                          child: Obx(() {
                            final state = _gameController.playState.value;
                            if (state == GamePlayState.paused ||
                                state == GamePlayState.gameOver) {
                              return const SizedBox(width: 48);
                            }
                            return CustomButton(
                              width: 48,
                              height: 44,
                              borderRadius: 14,
                              padding: EdgeInsets.zero,
                              icon: Icons.pause_rounded,
                              color: AppColors.cardCream,
                              shadowColor: const Color(0xFFCBB68E),
                              textColor: AppColors.inkOutline,
                              showShadowBlur: false,
                              onPressed: () {
                                if (state == GamePlayState.ready) {
                                  _gameController.startPlaying();
                                }
                                _game.pauseGameplay();
                              },
                            );
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // "TAP TO FLY" prompt
            Obx(() {
              final showingAd =
                  _adManager?.isShowingFullScreenAd.value ?? false;
              if (_gameController.playState.value != GamePlayState.ready ||
                  showingAd) {
                return const SizedBox.shrink();
              }
              return const IgnorePointer(
                child: _TapToFlyPrompt(),
              );
            }),

            // Pause Overlay
            Obx(() {
              if (_gameController.playState.value != GamePlayState.paused) {
                return const SizedBox.shrink();
              }
              return PauseOverlay(
                onResume: _game.resumeGameplay,
                onRestart: _game.restartGame,
                onHome: () => _leaveToHome(fromGameOver: false),
              );
            }),

            // Game Over Overlay
            Obx(() {
              if (_gameController.playState.value != GamePlayState.gameOver) {
                return const SizedBox.shrink();
              }
              final runCoins = _coinManager?.runCoinsCollected.value ?? 0;
              final wallet = _coinManager?.walletBalance.value ?? 0;
              final canRevive = !_gameController.hasRevivedThisRun.value &&
                  _adManager != null;
              final canDouble = runCoins > 0 &&
                  !(_coinManager?.hasDoubledRunCoins.value ?? true) &&
                  _adManager != null;

              return GameOverOverlay(
                score: _gameController.score.value,
                bestScore: _settingsController.bestScore.value,
                isNewRecord: _gameController.isNewRecord.value,
                runCoins: runCoins,
                walletBalance: wallet,
                canRevive: canRevive,
                canDoubleCoins: canDouble,
                onRevivePressed: _handleRewardedRevive,
                onDoubleCoinsPressed: _handleRewardedDoubleCoins,
                onPlayAgain: _restartFromGameOver,
                onHome: () => _leaveToHome(fromGameOver: true),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _TapToFlyPrompt extends StatefulWidget {
  const _TapToFlyPrompt();

  @override
  State<_TapToFlyPrompt> createState() => _TapToFlyPromptState();
}

class _TapToFlyPromptState extends State<_TapToFlyPrompt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: const Alignment(0, 0.28),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final scale = 0.96 + _controller.value * 0.08;
          return Transform.scale(scale: scale, child: child);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.cardCream,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.inkOutline, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4512233C),
                  offset: Offset(0, 6),
                  blurRadius: 0,
                ),
              ],
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.touch_app_rounded,
                    color: AppColors.goldenOrange,
                    size: 28,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'TAP TO FLY!',
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
