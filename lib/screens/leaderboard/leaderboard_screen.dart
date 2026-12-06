import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';
import 'package:sky_rush/services/leaderboard_service.dart';
import 'package:sky_rush/widgets/animated_bird_widget.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Global Leaderboard screen accessible strictly from Settings.
///
/// Layout order:
///   A. Player Header (character icon, prominent name, actual rank when signed in)
///   B. Player Rank (`#125` or `--` when unavailable / unsigned)
///   C. Previous Best Score (above sign-in section; locally preserved for guests)
///   Middle: Real Google Play Games leaderboard rankings when signed in
///   D. Bottom: "Sign in with Google Play Games" button OR small account status/sign-out bar
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late final LeaderboardController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.find<LeaderboardController>();
    _controller.isLeaderboardOpen.value = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _controller.loadLeaderboard(forceReload: false);
      }
    });
  }

  @override
  void dispose() {
    _controller.isLeaderboardOpen.value = false;
    super.dispose();
  }

  int get _localBestScore => Get.isRegistered<SettingsController>()
      ? Get.find<SettingsController>().bestScore.value
      : 0;

  String get _savedPlayerName {
    if (!Get.isRegistered<SettingsController>()) return 'Pilot';
    final name = Get.find<SettingsController>().localPlayerName.value.trim();
    return name.isNotEmpty ? name : 'Pilot';
  }

  Future<void> _handleSignIn() async {
    await _controller.signInWithPlayGames(
      localBestScore: _localBestScore,
    );
  }

  Future<void> _handleSignOut() async {
    await _controller.signOutFromPlayGames();
  }

  Future<void> _openNativePlayGamesUi() async {
    final res = await _controller.openOfficialLeaderboard(
      localBestScore: _localBestScore,
    );
    if (!mounted) return;
    if (!res.isOpened && (res.errorMessage ?? '').trim().isNotEmpty) {
      _showSnackBar(res.errorMessage!.trim());
    }
  }

  void _showSnackBar(String message, {bool isSuccess = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              isSuccess ? AppColors.emeraldDark : AppColors.deepNavy,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final settings = Get.isRegistered<SettingsController>()
        ? Get.find<SettingsController>()
        : null;

    return Scaffold(
      body: SkyBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // App Bar
                    Row(
                      children: [
                        CustomButton(
                          width: 48,
                          height: 44,
                          borderRadius: 14,
                          padding: EdgeInsets.zero,
                          icon: Icons.arrow_back_rounded,
                          color: AppColors.cardCream,
                          shadowColor: const Color(0xFFCBB68E),
                          textColor: AppColors.textDark,
                          onPressed: () => Get.back<void>(),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'GLOBAL LEADERBOARD',
                                style: AppTextStyles.headingWhite,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Obx(() {
                          if (!_controller.isSignedIn.value) {
                            return const SizedBox(width: 48);
                          }
                          final busy = _controller.isLoading.value ||
                              _controller.isSigningIn.value;
                          return CustomButton(
                            key: const Key('leaderboard_refresh_button'),
                            width: 48,
                            height: 44,
                            borderRadius: 14,
                            padding: EdgeInsets.zero,
                            icon: Icons.refresh_rounded,
                            color: AppColors.cardCream,
                            shadowColor: const Color(0xFFCBB68E),
                            textColor:
                                busy ? AppColors.textMuted : AppColors.textDark,
                            onPressed: busy
                                ? () {}
                                : () => _controller.retryAndRefresh(),
                          );
                        }),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // A. Player Header, B. Player Rank, C. Previous Best Score
                    Obx(() {
                      final isSignedIn = _controller.isSignedIn.value;
                      final profile = _controller.profile.value;
                      final myEntry = _controller.myPositionEntry.value;
                      final localBest = settings?.bestScore.value ?? 0;

                      final displayName = isSignedIn
                          ? (profile.displayName.trim().isNotEmpty
                              ? profile.displayName.trim()
                              : 'Play Games Player')
                          : _savedPlayerName;

                      final int? rank = isSignedIn ? myEntry?.rank : null;
                      final rankText =
                          (rank != null && rank > 0) ? '#$rank' : '--';

                      final previousBest = isSignedIn
                          ? math.max(
                              localBest,
                              myEntry?.score ??
                                  _controller.submittedBestScore.value,
                            )
                          : localBest;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // A. Player Header
                          _PlayerHeaderCard(
                            key: const Key('leaderboard_player_header'),
                            playerName: displayName,
                            rankText: rankText,
                            isSignedIn: isSignedIn,
                          ),
                          const SizedBox(height: 8),

                          // B. Player Rank
                          _MetricCard(
                            key: const Key('leaderboard_rank_card'),
                            icon: Icons.leaderboard_rounded,
                            iconColor: AppColors.skyBlue,
                            label: 'PLAYER RANK',
                            value: rankText,
                            valueKey: const Key('leaderboard_rank_value'),
                            valueColor: isSignedIn && rank != null
                                ? AppColors.royalBlue
                                : AppColors.textMuted,
                          ),
                          const SizedBox(height: 8),

                          // C. Previous Best Score
                          _MetricCard(
                            key: const Key('leaderboard_best_score_card'),
                            icon: Icons.emoji_events_rounded,
                            iconColor: AppColors.goldenOrange,
                            label: 'PREVIOUS BEST SCORE',
                            value: GamesServicesLeaderboardBackend.formatScore(
                              previousBest,
                            ),
                            valueKey: const Key('leaderboard_best_score_value'),
                            valueColor: AppColors.textDark,
                          ),
                        ],
                      );
                    }),

                    const SizedBox(height: 10),

                    // Real Google Play Games leaderboard section when signed in
                    Expanded(
                      child: Obx(() {
                        final isSignedIn = _controller.isSignedIn.value;
                        final isSigningIn = _controller.isSigningIn.value;
                        final status = _controller.loadStatus.value;
                        final entries = _controller.entries;

                        if (!isSignedIn) {
                          return const SizedBox.shrink();
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                for (var i = 0;
                                    i < LeaderboardTimeSpan.values.length;
                                    i++) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: _TimeSpanChip(
                                      label: LeaderboardTimeSpan.values[i].label,
                                      active: _controller.selectedTimeSpan.value ==
                                          LeaderboardTimeSpan.values[i],
                                      onTap: () => _controller.selectTimeSpan(
                                        LeaderboardTimeSpan.values[i],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: Builder(
                                builder: (_) {
                                  if (isSigningIn ||
                                      status == LeaderboardLoadStatus.loading ||
                                      status == LeaderboardLoadStatus.initial) {
                                    return const Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3.5,
                                        color: Colors.white,
                                      ),
                                    );
                                  }

                                  if (status == LeaderboardLoadStatus.offline) {
                                    return _CompactStateCard(
                                      icon: Icons.wifi_off_rounded,
                                      iconColor: AppColors.goldenOrange,
                                      message:
                                          'Offline. Connect to load global rankings.',
                                      actionLabel: 'RETRY',
                                      onAction: () =>
                                          _controller.retryAndRefresh(),
                                    );
                                  }

                                  if (status == LeaderboardLoadStatus.error) {
                                    return _CompactStateCard(
                                      icon: Icons.error_outline_rounded,
                                      iconColor: AppColors.coralRed,
                                      message: _controller
                                              .errorMessage.value.isNotEmpty
                                          ? _controller.errorMessage.value
                                          : 'Unable to load leaderboard data.',
                                      actionLabel: 'RETRY',
                                      onAction: () =>
                                          _controller.retryAndRefresh(),
                                    );
                                  }

                                  if (status == LeaderboardLoadStatus.empty ||
                                      entries.isEmpty) {
                                    return _CompactStateCard(
                                      icon: Icons.emoji_events_outlined,
                                      iconColor: AppColors.goldenOrange,
                                      message: 'No global scores recorded yet.',
                                      actionLabel: 'REFRESH',
                                      onAction: () =>
                                          _controller.retryAndRefresh(),
                                    );
                                  }

                                  return Column(
                                    children: [
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 2,
                                        ),
                                        child: Row(
                                          children: [
                                            SizedBox(
                                              width: 54,
                                              child: Text(
                                                'RANK',
                                                style: TextStyle(
                                                  fontFamily:
                                                      AppTextStyles.fontFamily,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.sunnyYellow,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                'PLAYER',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontFamily:
                                                      AppTextStyles.fontFamily,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 82,
                                              child: Text(
                                                'SCORE',
                                                textAlign: TextAlign.right,
                                                style: TextStyle(
                                                  fontFamily:
                                                      AppTextStyles.fontFamily,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.sunnyYellow,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Expanded(
                                        child: RefreshIndicator(
                                          onRefresh: () =>
                                              _controller.retryAndRefresh(),
                                          child: ListView.separated(
                                            physics:
                                                const AlwaysScrollableScrollPhysics(
                                              parent: BouncingScrollPhysics(),
                                            ),
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            itemCount: entries.length,
                                            separatorBuilder: (_, _) =>
                                                const SizedBox(height: 7),
                                            itemBuilder: (context, index) =>
                                                _LeaderboardRowCard(
                                              entry: entries[index],
                                              highlightCurrentPlayer:
                                                  entries[index]
                                                      .isCurrentPlayer,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        );
                      }),
                    ),

                    const SizedBox(height: 10),

                    // D. Bottom Google Play Games Sign-in OR Compact Account Status/Sign-Out
                    Obx(() {
                      final isSignedIn = _controller.isSignedIn.value;
                      final isSigningIn = _controller.isSigningIn.value;
                      final authError = _controller.errorMessage.value.trim();

                      if (!isSignedIn) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (authError.isNotEmpty) ...[
                              Container(
                                key: const Key('leaderboard_auth_error'),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.cardCream,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.coralRed,
                                    width: 2,
                                  ),
                                ),
                                child: Text(
                                  authError,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: AppTextStyles.fontFamily,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.coralRed,
                                  ),
                                ),
                              ),
                            ],
                            CustomButton(
                              key: const Key('leaderboard_sign_in_button'),
                              width: double.infinity,
                              height: 50,
                              fontSize: 14,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              label: isSigningIn
                                  ? 'Signing in...'
                                  : 'Sign in with Google Play Games',
                              icon: isSigningIn
                                  ? Icons.hourglass_top_rounded
                                  : Icons.sports_esports_rounded,
                              color: AppColors.mintGreen,
                              shadowColor: AppColors.emeraldDark,
                              onPressed: isSigningIn ? () {} : _handleSignIn,
                            ),
                          ],
                        );
                      }

                      final gamerName =
                          _controller.profile.value.displayName.trim();
                      final statusLabel = gamerName.isNotEmpty
                          ? gamerName
                          : 'Play Games Connected';

                      return Container(
                        key: const Key('leaderboard_account_bar'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.cardCream,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.inkOutline,
                            width: 2.2,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x281B2440),
                              offset: Offset(0, 4),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.verified_user_rounded,
                              color: AppColors.emeraldDark,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                statusLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.body.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textDark,
                                ),
                              ),
                            ),
                            IconButton(
                              key: const Key('open_official_play_games_button'),
                              tooltip: 'Open Play Games UI',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              onPressed: _openNativePlayGamesUi,
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 18,
                                color: AppColors.royalBlue,
                              ),
                            ),
                            const SizedBox(width: 4),
                            TextButton(
                              key: const Key('leaderboard_sign_out_button'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                              ),
                              onPressed: _handleSignOut,
                              child: Text(
                                'Sign out',
                                style: AppTextStyles.body.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.coralRed,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerHeaderCard extends StatelessWidget {
  const _PlayerHeaderCard({
    super.key,
    required this.playerName,
    required this.rankText,
    required this.isSignedIn,
  });

  final String playerName;
  final String rankText;
  final bool isSignedIn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.cardCream,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.inkOutline, width: 2.6),
        boxShadow: const [
          BoxShadow(
            color: Color(0x301B2440),
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.skyBlue.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.inkOutline,
                width: 2.2,
              ),
            ),
            child: const Center(
              child: AnimatedBirdWidget(size: 42, bobAmplitude: 3.5),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              playerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.heading.copyWith(fontSize: 22),
            ),
          ),
          if (isSignedIn) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.sunnyYellow.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.goldenOrange, width: 1.6),
              ),
              child: Text(
                rankText,
                style: const TextStyle(
                  fontFamily: AppTextStyles.fontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.valueKey,
    required this.valueColor,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Key valueKey;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.cardCream,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.inkOutline, width: 2.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x241B2440),
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.statLabel.copyWith(
                fontSize: 12.5,
                color: AppColors.textDark,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            key: valueKey,
            style: AppTextStyles.titleMedium.copyWith(
              fontSize: 19,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactStateCard extends StatelessWidget {
  const _CompactStateCard({
    required this.icon,
    required this.iconColor,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final Color iconColor;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.cardCream,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.inkOutline, width: 2.4),
            boxShadow: const [
              BoxShadow(
                color: Color(0x261B2440),
                offset: Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: iconColor, size: 32),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTextStyles.body,
              ),
              const SizedBox(height: 14),
              CustomButton(
                width: double.infinity,
                height: 44,
                fontSize: 13.5,
                label: actionLabel,
                color: AppColors.sunnyYellow,
                shadowColor: const Color(0xFFCC8200),
                textColor: AppColors.inkOutline,
                onPressed: onAction,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeSpanChip extends StatelessWidget {
  const _TimeSpanChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.sunnyYellow : AppColors.cardCream,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: AppColors.inkOutline,
            width: active ? 2.4 : 1.9,
          ),
          boxShadow: [
            BoxShadow(
              color:
                  active ? const Color(0xFFCC8200) : const Color(0xFFCBB68E),
              offset: const Offset(0, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTextStyles.fontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: active ? AppColors.inkOutline : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _LeaderboardRowCard extends StatelessWidget {
  const _LeaderboardRowCard({
    required this.entry,
    required this.highlightCurrentPlayer,
  });

  final LeaderboardEntry entry;
  final bool highlightCurrentPlayer;

  @override
  Widget build(BuildContext context) {
    final rank = entry.rank;
    final rankLabel = rank != null
        ? '#$rank'
        : (entry.displayRank.isNotEmpty ? entry.displayRank : '--');

    final Color bg = highlightCurrentPlayer
        ? const Color(0xFFD9F7EA)
        : AppColors.cardCream;
    final Color borderColor =
        highlightCurrentPlayer ? AppColors.emeraldDark : AppColors.inkOutline;
    final double borderWidth = highlightCurrentPlayer ? 2.6 : 1.9;

    final Color rankColor = rank == 1
        ? const Color(0xFFB36B00)
        : (rank == 2
            ? const Color(0xFF56697F)
            : (rank == 3 ? const Color(0xFFA0522D) : AppColors.textMuted));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: const [
          BoxShadow(
            color: Color(0x201B2440),
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 54,
            child: Text(
              rankLabel,
              style: TextStyle(
                fontFamily: AppTextStyles.fontFamily,
                fontSize: (rank != null && rank <= 3) ? 15.5 : 14,
                fontWeight: FontWeight.w700,
                color: rankColor,
              ),
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    entry.displayName,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: highlightCurrentPlayer
                          ? AppColors.emeraldDark
                          : AppColors.textDark,
                    ),
                  ),
                ),
                if (highlightCurrentPlayer) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldDark,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'YOU',
                      style: TextStyle(
                        fontFamily: AppTextStyles.fontFamily,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(
            width: 82,
            child: Text(
              entry.formattedScore,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: AppTextStyles.fontFamily,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: highlightCurrentPlayer
                    ? AppColors.emeraldDark
                    : AppColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
