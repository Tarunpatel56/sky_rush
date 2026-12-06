import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/score_card.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Game Over overlay displaying score, best score, collected coins, wallet
/// balance, optional Rewarded Revive & 2x Coins, Play Again, and Home.
class GameOverOverlay extends StatefulWidget {
  const GameOverOverlay({
    super.key,
    required this.score,
    required this.bestScore,
    required this.isNewRecord,
    required this.onPlayAgain,
    required this.onHome,
    this.runCoins = 0,
    this.walletBalance = 0,
    this.canRevive = false,
    this.canDoubleCoins = false,
    this.onRevivePressed,
    this.onDoubleCoinsPressed,
  });

  final int score;
  final int bestScore;
  final bool isNewRecord;
  final VoidCallback onPlayAgain;
  final VoidCallback onHome;
  final int runCoins;
  final int walletBalance;
  final bool canRevive;
  final bool canDoubleCoins;
  final Future<void> Function()? onRevivePressed;
  final Future<void> Function()? onDoubleCoinsPressed;

  @override
  State<GameOverOverlay> createState() => _GameOverOverlayState();
}

class _GameOverOverlayState extends State<GameOverOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _entryController;
  late final AnimationController _confettiController;
  Worker? _adWorker;
  bool _adBusy = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    )..forward();

    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (Get.isRegistered<AdManager>()) {
      final ads = Get.find<AdManager>();
      _adWorker = ever<bool>(ads.isShowingFullScreenAd, (_) => _syncConfetti());
    }
    _syncConfetti();
  }

  void _syncConfetti() {
    final adOpen = Get.isRegistered<AdManager>() &&
        Get.find<AdManager>().isShowingFullScreenAd.value;
    if (widget.isNewRecord && !adOpen) {
      if (!_confettiController.isAnimating) {
        _confettiController.repeat();
      }
    } else if (_confettiController.isAnimating) {
      _confettiController.stop();
    }
  }

  @override
  void didUpdateWidget(covariant GameOverOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isNewRecord != widget.isNewRecord) {
      _syncConfetti();
    }
  }

  @override
  void dispose() {
    _adWorker?.dispose();
    _entryController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  Future<void> _runRewardedAction(Future<void> Function()? action) async {
    if (_adBusy || action == null) return;
    setState(() => _adBusy = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _adBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _entryController, curve: Curves.easeOutBack),
    );

    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.overlayBarrier,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.isNewRecord)
              Obx(() {
                final adOpen = Get.isRegistered<AdManager>() &&
                    Get.find<AdManager>().isShowingFullScreenAd.value;
                return IgnorePointer(
                  child: TickerMode(
                    enabled: !adOpen,
                    child: AnimatedBuilder(
                      animation: _confettiController,
                      builder: (context, _) {
                        return CustomPaint(
                          painter: _ConfettiPainter(
                            progress: _confettiController.value,
                          ),
                        );
                      },
                    ),
                  ),
                );
              }),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 14,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: FadeTransition(
                      opacity: _entryController,
                      child: SlideTransition(
                        position: slideAnim,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Game Over banner
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    AppColors.coralRed,
                                    Color(0xFFE63946),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: AppColors.inkOutline,
                                  width: 3.5,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x5512233C),
                                    offset: Offset(0, 8),
                                    blurRadius: 0,
                                  ),
                                ],
                              ),
                              child: Text(
                                'GAME OVER',
                                style: AppTextStyles.displayTitle.copyWith(
                                  fontSize: 32,
                                ),
                              ),
                            ),

                            if (widget.isNewRecord) ...[
                              const SizedBox(height: 10),
                              TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0.7, end: 1.0),
                                duration: const Duration(milliseconds: 500),
                                curve: Curves.elasticOut,
                                builder: (context, s, child) {
                                  return Transform.scale(scale: s, child: child);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        AppColors.sunnyYellow,
                                        AppColors.goldenOrange,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: AppColors.inkOutline,
                                      width: 2.5,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        color: AppColors.inkOutline,
                                        size: 18,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'NEW HIGH SCORE!',
                                        style: TextStyle(
                                          fontFamily: AppTextStyles.fontFamily,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.0,
                                          color: AppColors.inkOutline,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],

                            const SizedBox(height: 14),

                            ScoreCard(
                              score: widget.score,
                              bestScore: widget.bestScore,
                              isNewRecord: widget.isNewRecord,
                              runCoins: widget.runCoins,
                              walletBalance: widget.walletBalance,
                            ),

                            // Optional Rewarded Ad boosts (Revive & Double Coins)
                            if (widget.canRevive || widget.canDoubleCoins) ...[
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  if (widget.canRevive &&
                                      widget.onRevivePressed != null)
                                    Expanded(
                                      child: CustomButton(
                                        height: 48,
                                        fontSize: 13.5,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        label: _adBusy
                                            ? 'LOADING...'
                                            : 'REVIVE (AD)',
                                        icon: Icons.favorite_rounded,
                                        color: AppColors.purpleAccent,
                                        shadowColor: AppColors.purpleDark,
                                        onPressed: () => _runRewardedAction(
                                          widget.onRevivePressed,
                                        ),
                                      ),
                                    ),
                                  if (widget.canRevive &&
                                      widget.onRevivePressed != null &&
                                      widget.canDoubleCoins &&
                                      widget.onDoubleCoinsPressed != null)
                                    const SizedBox(width: 10),
                                  if (widget.canDoubleCoins &&
                                      widget.onDoubleCoinsPressed != null)
                                    Expanded(
                                      child: CustomButton(
                                        height: 48,
                                        fontSize: 13.5,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        label: _adBusy
                                            ? 'LOADING...'
                                            : '2X COINS (AD)',
                                        icon: Icons.ondemand_video_rounded,
                                        color: AppColors.sunnyYellow,
                                        shadowColor: const Color(0xFFCC8200),
                                        textColor: AppColors.inkOutline,
                                        onPressed: () => _runRewardedAction(
                                          widget.onDoubleCoinsPressed,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],

                            const SizedBox(height: 16),

                            CustomButton(
                              width: double.infinity,
                              height: 56,
                              fontSize: 20,
                              label: 'PLAY AGAIN',
                              icon: Icons.replay_rounded,
                              color: AppColors.mintGreen,
                              shadowColor: AppColors.emeraldDark,
                              onPressed: widget.onPlayAgain,
                            ),
                            const SizedBox(height: 10),
                            CustomButton(
                              width: double.infinity,
                              height: 50,
                              fontSize: 17,
                              label: 'HOME',
                              icon: Icons.home_rounded,
                              color: AppColors.skyBlue,
                              shadowColor: AppColors.royalBlue,
                              onPressed: widget.onHome,
                            ),
                            const SizedBox(height: 10),
                            CustomButton(
                              width: double.infinity,
                              height: 46,
                              fontSize: 14.5,
                              label: 'GLOBAL LEADERBOARD',
                              icon: Icons.leaderboard_rounded,
                              color: AppColors.sunnyYellow,
                              shadowColor: const Color(0xFFCC8200),
                              textColor: AppColors.inkOutline,
                              onPressed: () =>
                                  Get.toNamed(AppRoutes.leaderboard),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Standalone route screen wrapper for `/game-over` if navigated directly.
class GameOverScreen extends StatelessWidget {
  const GameOverScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final gameCtrl = Get.find<GameController>();
    final coinMgr =
        Get.isRegistered<CoinManager>() ? Get.find<CoinManager>() : null;
    final adMgr = Get.isRegistered<AdManager>() ? Get.find<AdManager>() : null;

    return Scaffold(
      body: SkyBackdrop(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Obx(
              () => GameOverOverlay(
                score: gameCtrl.score.value,
                bestScore: gameCtrl.bestScore,
                isNewRecord: gameCtrl.isNewRecord.value,
                runCoins: coinMgr?.runCoinsCollected.value ?? 0,
                walletBalance: coinMgr?.walletBalance.value ?? 0,
                canDoubleCoins: (coinMgr?.runCoinsCollected.value ?? 0) > 0 &&
                    !(coinMgr?.hasDoubledRunCoins.value ?? true) &&
                    adMgr != null,
                onDoubleCoinsPressed: (coinMgr != null && adMgr != null)
                    ? () async {
                        await adMgr.showRewardedAd(
                          placement: 'game_over_double',
                          isGameplayActive:
                              gameCtrl.playState.value == GamePlayState.playing,
                          onRewardEarned: (id) =>
                              coinMgr.doubleRunCoinsAfterAd(rewardEventId: id),
                        );
                      }
                    : null,
                onPlayAgain: () => Get.offNamed(AppRoutes.gameplay),
                onHome: () => Get.offAllNamed(AppRoutes.home),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.progress});

  final double progress;

  static final List<Paint> _paints = [
    Paint()..color = AppColors.sunnyYellow.withValues(alpha: 0.9),
    Paint()..color = AppColors.coralRed.withValues(alpha: 0.9),
    Paint()..color = AppColors.mintGreen.withValues(alpha: 0.9),
    Paint()..color = AppColors.skyBlue.withValues(alpha: 0.9),
    Paint()..color = AppColors.purpleAccent.withValues(alpha: 0.9),
    Paint()..color = AppColors.goldenOrange.withValues(alpha: 0.9),
  ];

  static final RRect _confettiShape = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-5, -3, 10, 6),
    const Radius.circular(2),
  );

  @override
  void paint(Canvas canvas, Size size) {
    const count = 34;

    for (var i = 0; i < count; i++) {
      final seed = i * 1.6180339;
      final xFrac = (seed * 0.37) % 1.0;
      final speed = 0.75 + (i % 4) * 0.22;
      final yFrac = ((progress * speed) + (i * 0.13)) % 1.15 - 0.08;
      final drift = math.sin(progress * math.pi * 2 + i) * 18.0;

      final x = xFrac * size.width + drift;
      final y = yFrac * size.height;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * math.pi * 4 * (i.isEven ? 1 : -1) + i);
      canvas.drawRRect(_confettiShape, _paints[i % _paints.length]);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
