import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/game/managers/daily_reward_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/screens/daily_rewards/daily_reward_dialog.dart';
import 'package:sky_rush/screens/leaderboard/player_name_setup_dialog.dart';
import 'package:sky_rush/widgets/animated_bird_widget.dart';
import 'package:sky_rush/widgets/animated_logo.dart';
import 'package:sky_rush/widgets/banner_ad_widget.dart';
import 'package:sky_rush/widgets/coin_balance_pill.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Main lobby screen showcasing Sky Rush logo, equipped animated bird,
/// wallet balance, shops, daily rewards, missions, best score, global rankings, and bottom banner.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Worker? _promptWorker;

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<LeaderboardController>()) {
      final lb = Get.find<LeaderboardController>();
      _promptWorker = ever<bool>(lb.needsOneTimeNamePrompt, (needed) {
        if (needed && mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && lb.needsOneTimeNamePrompt.value) {
              showOneTimePlayerNameDialogIfNeeded(context, lb);
            }
          });
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && lb.needsOneTimeNamePrompt.value) {
          showOneTimePlayerNameDialogIfNeeded(context, lb);
        }
      });
    }
  }

  @override
  void dispose() {
    _promptWorker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<SettingsController>();
    final daily = Get.isRegistered<DailyRewardManager>()
        ? Get.find<DailyRewardManager>()
        : null;
    final missions = Get.isRegistered<MissionManager>()
        ? Get.find<MissionManager>()
        : null;

    return Scaffold(
      body: SkyBackdrop(
        child: Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight - 24,
                        ),
                        child: IntrinsicHeight(
                          child: Column(
                            children: [
                              // Top bar: Best Score + Wallet + Quick Audio
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Obx(
                                          () => _BestBadge(
                                            bestScore: settings.bestScore.value,
                                          ),
                                        ),
                                        CoinBalancePill(
                                          onTap: () =>
                                              Get.toNamed(AppRoutes.coinShop),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Obx(
                                    () => Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _QuickIconButton(
                                          icon: settings.soundEnabled.value
                                              ? Icons.volume_up_rounded
                                              : Icons.volume_off_rounded,
                                          active: settings.soundEnabled.value,
                                          tooltip: 'Toggle Sound',
                                          onTap: () => settings.toggleSound(),
                                        ),
                                        const SizedBox(width: 8),
                                        _QuickIconButton(
                                          icon: settings.musicEnabled.value
                                              ? Icons.music_note_rounded
                                              : Icons.music_off_rounded,
                                          active: settings.musicEnabled.value,
                                          tooltip: 'Toggle Music',
                                          onTap: () => settings.toggleMusic(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const Spacer(),

                              // Hero Logo & Equipped Animated Bird
                              const AnimatedLogo(compact: true),
                              const SizedBox(height: 12),
                              const AnimatedBirdWidget(
                                size: 108,
                                bobAmplitude: 10,
                              ),

                              const Spacer(),

                              // Action Controls
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 360),
                                child: Column(
                                  children: [
                                    CustomButton(
                                      width: double.infinity,
                                      height: 60,
                                      fontSize: 22,
                                      label: 'PLAY',
                                      icon: Icons.play_arrow_rounded,
                                      color: AppColors.mintGreen,
                                      shadowColor: AppColors.emeraldDark,
                                      onPressed: () =>
                                          Get.toNamed(AppRoutes.gameplay),
                                    ),
                                    const SizedBox(height: 12),

                                    // Bird Shop & Coin Shop
                                    Row(
                                      children: [
                                        Expanded(
                                          child: CustomButton(
                                            height: 50,
                                            fontSize: 15,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            label: 'BIRD SHOP',
                                            icon: Icons.flutter_dash_rounded,
                                            color: AppColors.goldenOrange,
                                            shadowColor:
                                                const Color(0xFFC85D00),
                                            onPressed: () => Get.toNamed(
                                              AppRoutes.birdShop,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: CustomButton(
                                            height: 50,
                                            fontSize: 15,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            label: 'COIN SHOP',
                                            icon: Icons.storefront_rounded,
                                            color: AppColors.purpleAccent,
                                            shadowColor: AppColors.purpleDark,
                                            onPressed: () => Get.toNamed(
                                              AppRoutes.coinShop,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 10),

                                    // Daily Rewards & Missions
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              CustomButton(
                                                width: double.infinity,
                                                height: 48,
                                                fontSize: 14,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                ),
                                                label: 'DAILY',
                                                icon:
                                                    Icons.card_giftcard_rounded,
                                                color: AppColors.sunnyYellow,
                                                shadowColor:
                                                    const Color(0xFFCC8200),
                                                textColor: AppColors.inkOutline,
                                                onPressed: () {
                                                  showDialog<void>(
                                                    context: context,
                                                    builder: (_) =>
                                                        const DailyRewardDialog(),
                                                  );
                                                },
                                              ),
                                              if (daily != null)
                                                Obx(() {
                                                  if (!daily
                                                      .canClaimToday.value) {
                                                    return const SizedBox
                                                        .shrink();
                                                  }
                                                  return const Positioned(
                                                    right: -4,
                                                    top: -4,
                                                    child: _NotificationBadge(
                                                      text: '!',
                                                    ),
                                                  );
                                                }),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              CustomButton(
                                                width: double.infinity,
                                                height: 48,
                                                fontSize: 14,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                ),
                                                label: 'MISSIONS',
                                                icon: Icons.flag_rounded,
                                                color: AppColors.skyBlue,
                                                shadowColor:
                                                    AppColors.royalBlue,
                                                onPressed: () => Get.toNamed(
                                                  AppRoutes.missions,
                                                ),
                                              ),
                                              if (missions != null)
                                                Obx(() {
                                                  final count = missions
                                                      .claimableCount.value;
                                                  if (count <= 0) {
                                                    return const SizedBox
                                                        .shrink();
                                                  }
                                                  return Positioned(
                                                    right: -4,
                                                    top: -4,
                                                    child: _NotificationBadge(
                                                      text: '$count',
                                                    ),
                                                  );
                                                }),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 10),

                                    // How to Play & Settings
                                    Row(
                                      children: [
                                        Expanded(
                                          child: CustomButton(
                                            height: 46,
                                            fontSize: 13.5,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            label: 'HOW TO PLAY',
                                            icon: Icons.menu_book_rounded,
                                            color: AppColors.cardCream,
                                            shadowColor:
                                                const Color(0xFFCBB68E),
                                            textColor: AppColors.textDark,
                                            onPressed: () => Get.toNamed(
                                              AppRoutes.howToPlay,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: CustomButton(
                                            height: 46,
                                            fontSize: 13.5,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            label: 'SETTINGS',
                                            icon: Icons.settings_rounded,
                                            color: AppColors.cardCream,
                                            shadowColor:
                                                const Color(0xFFCBB68E),
                                            textColor: AppColors.textDark,
                                            onPressed: () => Get.toNamed(
                                              AppRoutes.settings,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    CustomButton(
                                      width: double.infinity,
                                      height: 46,
                                      fontSize: 14.5,
                                      label: 'GLOBAL LEADERBOARD',
                                      icon: Icons.leaderboard_rounded,
                                      color: const Color(0xFF28B5FF),
                                      shadowColor: AppColors.royalBlue,
                                      onPressed: () => Get.toNamed(
                                        AppRoutes.leaderboard,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 18),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            // Dedicated non-overlapping Banner Ad slot
            const SkyBannerAdWidget(),
          ],
        ),
      ),
    );
  }
}

class _BestBadge extends StatelessWidget {
  const _BestBadge({required this.bestScore});

  final int bestScore;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Get.toNamed(AppRoutes.leaderboard),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.cardCream,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.inkOutline, width: 2.3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x361B2440),
              offset: Offset(0, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.emoji_events_rounded,
              color: AppColors.goldenOrange,
              size: 20,
            ),
            const SizedBox(width: 5),
            Text(
              'BEST: $bestScore',
              style: const TextStyle(
                fontFamily: AppTextStyles.fontFamily,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickIconButton extends StatelessWidget {
  const _QuickIconButton({
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: CustomButton(
        width: 44,
        height: 40,
        borderRadius: 13,
        fontSize: 16,
        padding: EdgeInsets.zero,
        icon: icon,
        color: active ? AppColors.sunnyYellow : const Color(0xFFB5C3D4),
        shadowColor:
            active ? const Color(0xFFCC7E00) : const Color(0xFF7D8C9E),
        textColor: AppColors.inkOutline,
        onPressed: onTap,
      ),
    );
  }
}

class _NotificationBadge extends StatelessWidget {
  const _NotificationBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.coralRed,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: AppTextStyles.fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
