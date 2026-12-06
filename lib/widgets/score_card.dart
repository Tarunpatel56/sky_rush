import 'package:flutter/material.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';

/// Animated Game Over scoreboard card showing final score, best score,
/// collected run coins, wallet balance, medal earned, and New Record badge.
class ScoreCard extends StatefulWidget {
  const ScoreCard({
    super.key,
    required this.score,
    required this.bestScore,
    required this.isNewRecord,
    this.runCoins = 0,
    this.walletBalance = 0,
    this.onBestScoreTap,
  });

  final int score;
  final int bestScore;
  final bool isNewRecord;
  final int runCoins;
  final int walletBalance;
  final VoidCallback? onBestScoreTap;

  @override
  State<ScoreCard> createState() => _ScoreCardState();
}

class _ScoreCardState extends State<ScoreCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _badgeController;
  bool _isRouteActive = true;

  @override
  void initState() {
    super.initState();
    _badgeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _syncBadgeTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (isCurrent != _isRouteActive) {
      _isRouteActive = isCurrent;
      _syncBadgeTicker();
    }
  }

  @override
  void didUpdateWidget(covariant ScoreCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isNewRecord != widget.isNewRecord) {
      _syncBadgeTicker();
    }
  }

  void _syncBadgeTicker() {
    if (widget.isNewRecord && _isRouteActive) {
      if (!_badgeController.isAnimating) {
        _badgeController.repeat(reverse: true);
      }
    } else if (_badgeController.isAnimating) {
      _badgeController.stop();
    }
  }

  @override
  void dispose() {
    _badgeController.dispose();
    super.dispose();
  }

  String? _medalPath() {
    if (widget.score >= AppConstants.platinumScore) {
      return AssetPaths.medalPlatinumFull;
    }
    if (widget.score >= AppConstants.goldScore) {
      return AssetPaths.medalGoldFull;
    }
    if (widget.score >= AppConstants.silverScore) {
      return AssetPaths.medalSilverFull;
    }
    if (widget.score >= AppConstants.bronzeScore) {
      return AssetPaths.medalBronzeFull;
    }
    return null;
  }

  String _medalLabel() {
    if (widget.score >= AppConstants.platinumScore) return 'PLATINUM';
    if (widget.score >= AppConstants.goldScore) return 'GOLD';
    if (widget.score >= AppConstants.silverScore) return 'SILVER';
    if (widget.score >= AppConstants.bronzeScore) return 'BRONZE';
    return 'ROOKIE';
  }

  @override
  Widget build(BuildContext context) {
    final medalPath = _medalPath();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardCream,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: AppColors.inkOutline,
          width: 3.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4512233C),
            offset: Offset(0, 10),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Medal column
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('MEDAL', style: AppTextStyles.statLabel),
                    const SizedBox(height: 8),
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFF3E7C8),
                        border: Border.all(
                          color: AppColors.cardWarmBorder,
                          width: 3,
                        ),
                      ),
                      child: medalPath != null
                          ? Padding(
                              padding: const EdgeInsets.all(6),
                              child: Image.asset(
                                medalPath,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.emoji_events_rounded,
                                  color: AppColors.sunnyYellow,
                                  size: 38,
                                ),
                              ),
                            )
                          : const Icon(
                              Icons.flight_takeoff_rounded,
                              color: AppColors.textMuted,
                              size: 34,
                            ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _medalLabel(),
                      style: AppTextStyles.statLabel.copyWith(
                        color: medalPath != null
                            ? AppColors.goldenOrange
                            : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),

              Container(
                width: 2,
                height: 110,
                color: AppColors.cardWarmBorder,
              ),

              // Scores column
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('SCORE', style: AppTextStyles.statLabel),
                      TweenAnimationBuilder<int>(
                        tween: IntTween(begin: 0, end: widget.score),
                        duration: const Duration(milliseconds: 520),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) {
                          return Text(
                            '$value',
                            style: AppTextStyles.statNumber,
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onBestScoreTap,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (widget.isNewRecord)
                                    ScaleTransition(
                                      scale: Tween<double>(begin: 0.94, end: 1.08)
                                          .animate(
                                        CurvedAnimation(
                                          parent: _badgeController,
                                          curve: Curves.easeInOut,
                                        ),
                                      ),
                                      child: Container(
                                        margin: const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.coralRed,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: AppColors.inkOutline,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: const Text(
                                          'NEW!',
                                          style: TextStyle(
                                            fontFamily: AppTextStyles.fontFamily,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  const Text('BEST', style: AppTextStyles.statLabel),
                                ],
                              ),
                            ),
                            Text(
                              '${widget.bestScore}',
                              style: AppTextStyles.statNumber.copyWith(
                                color: widget.isNewRecord
                                    ? AppColors.goldenOrange
                                    : AppColors.textDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const Divider(color: AppColors.cardWarmBorder, height: 22),

          // Coin summary row
          Row(
            children: [
              Expanded(
                child: _CoinSummaryTile(
                  label: 'COLLECTED',
                  value: '+${widget.runCoins}',
                ),
              ),
              Container(
                width: 2,
                height: 30,
                color: AppColors.cardWarmBorder,
              ),
              Expanded(
                child: _CoinSummaryTile(
                  label: 'WALLET',
                  value: '${widget.walletBalance}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoinSummaryTile extends StatelessWidget {
  const _CoinSummaryTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
        Image.asset(
          AssetPaths.coinFull,
          width: 20,
          height: 20,
          errorBuilder: (_, _, _) => const Icon(
            Icons.monetization_on_rounded,
            size: 20,
            color: AppColors.sunnyYellow,
          ),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontFamily,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
              ),
            ),
              Text(
                value,
                style: const TextStyle(
                  fontFamily: AppTextStyles.fontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
