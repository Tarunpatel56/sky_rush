import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';
import 'package:sky_rush/screens/leaderboard/player_name_setup_dialog.dart';
import 'package:sky_rush/services/leaderboard_service.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Premium Global Leaderboard backed by Google Play Games Services with Top 100
/// descending score rankings, time filters, and a fixed sticky MY POSITION card.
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
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _controller.loadLeaderboard(forceReload: false);
      if (mounted && _controller.needsOneTimeNamePrompt.value) {
        await showOneTimePlayerNameDialogIfNeeded(context, _controller);
      }
    });
  }

  @override
  void dispose() {
    _controller.isLeaderboardOpen.value = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = Get.isRegistered<SettingsController>()
        ? Get.find<SettingsController>()
        : null;

    return Scaffold(
      body: SkyBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              children: [
                // Header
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
                      onPressed: () => Get.back(),
                    ),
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
                    Obx(() {
                      final busy = _controller.isLoading.value;
                      return CustomButton(
                        width: 48,
                        height: 44,
                        borderRadius: 14,
                        padding: EdgeInsets.zero,
                        icon: Icons.refresh_rounded,
                        color: AppColors.sunnyYellow,
                        shadowColor: const Color(0xFFCC8200),
                        textColor: AppColors.inkOutline,
                        onPressed:
                            busy ? () {} : () => _controller.retryAndRefresh(),
                      );
                    }),
                  ],
                ),

                const SizedBox(height: 12),

                // Time Span Filters (Daily | Weekly | All Time)
                Obx(() {
                  final selected = _controller.selectedTimeSpan.value;
                  return Row(
                    children: [
                      for (var i = 0; i < LeaderboardTimeSpan.values.length; i++)
                        ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: _TimeSpanChip(
                              label: LeaderboardTimeSpan.values[i].label,
                              active: selected == LeaderboardTimeSpan.values[i],
                              onTap: () => _controller.selectTimeSpan(
                                LeaderboardTimeSpan.values[i],
                              ),
                            ),
                          ),
                        ],
                    ],
                  );
                }),

                const SizedBox(height: 12),

                // Dedicated Column Header Bar: LEFT RANK | PLAYER | RIGHT PLAYER SCORE
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.deepNavy,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.inkOutline, width: 2),
                  ),
                  child: const Row(
                    children: [
                      SizedBox(
                        width: 58,
                        child: Text(
                          'RANK',
                          style: TextStyle(
                            fontFamily: AppTextStyles.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: AppColors.sunnyYellow,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'PLAYER',
                          style: TextStyle(
                            fontFamily: AppTextStyles.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Text(
                        'PLAYER SCORE',
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: AppColors.mintGreen,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Scrollable Top 100 Leaderboard Content / States
                Expanded(
                  child: Obx(() {
                    final status = _controller.loadStatus.value;
                    final entries = _controller.entries;

                    if (status == LeaderboardLoadStatus.loading ||
                        status == LeaderboardLoadStatus.initial) {
                      return const _StatusPanel(
                        icon: Icons.emoji_events_rounded,
                        iconColor: AppColors.goldenOrange,
                        title: 'LOADING RANKINGS',
                        subtitle:
                            'Connecting to Google Play Games Services...',
                        showSpinner: true,
                      );
                    }

                    if (status == LeaderboardLoadStatus.offline) {
                      return _StatusPanel(
                        icon: Icons.wifi_off_rounded,
                        iconColor: AppColors.coralRed,
                        title: 'OFFLINE',
                        subtitle:
                            'Connect to the internet to load live global rankings. Your local high score stays saved safely.',
                        actionLabel: 'RETRY',
                        actionColor: AppColors.sunnyYellow,
                        actionShadow: const Color(0xFFCC8200),
                        actionTextColor: AppColors.inkOutline,
                        onAction: () => _controller.retryAndRefresh(),
                      );
                    }

                    if (status == LeaderboardLoadStatus.notConfigured) {
                      return _StatusPanel(
                        icon: Icons.settings_applications_rounded,
                        iconColor: AppColors.purpleAccent,
                        title: 'PLAY GAMES SETUP REQUIRED',
                        subtitle:
                            'Configure your Play Console App ID and Leaderboard ID in Android resources, link your SHA-1 signing certificate, and publish Play Games Services to load live global rankings.',
                        actionLabel: 'RETRY',
                        actionColor: AppColors.skyBlue,
                        actionShadow: AppColors.royalBlue,
                        onAction: () => _controller.retryAndRefresh(),
                      );
                    }

                    if (status == LeaderboardLoadStatus.unauthenticated) {
                      return _StatusPanel(
                        icon: Icons.sports_esports_rounded,
                        iconColor: AppColors.mintGreen,
                        title: 'SIGN IN WITH PLAY GAMES',
                        subtitle:
                            'Authenticate with Google Play Games to view real Top 100 rankings and sync your personal global rank.',
                        actionLabel: _controller.isSigningIn.value
                            ? 'SIGNING IN...'
                            : 'SIGN IN',
                        actionColor: AppColors.mintGreen,
                        actionShadow: AppColors.emeraldDark,
                        onAction: _controller.isSigningIn.value
                            ? () {}
                            : () => _controller.signInWithPlayGames(),
                      );
                    }

                    if (status == LeaderboardLoadStatus.error) {
                      return _StatusPanel(
                        icon: Icons.error_outline_rounded,
                        iconColor: AppColors.coralRed,
                        title: 'UNABLE TO LOAD SCORES',
                        subtitle: _controller.errorMessage.value.isNotEmpty
                            ? _controller.errorMessage.value
                            : 'Google Play Games leaderboard is temporarily unavailable.',
                        actionLabel: 'RETRY',
                        actionColor: AppColors.sunnyYellow,
                        actionShadow: const Color(0xFFCC8200),
                        actionTextColor: AppColors.inkOutline,
                        onAction: () => _controller.retryAndRefresh(),
                      );
                    }

                    if (status == LeaderboardLoadStatus.empty || entries.isEmpty) {
                      return _StatusPanel(
                        icon: Icons.leaderboard_rounded,
                        iconColor: AppColors.skyBlue,
                        title: 'NO SCORES YET',
                        subtitle:
                            'Complete a flight while signed in to set the first score for ${_controller.selectedTimeSpan.value.label.toLowerCase()}!',
                        actionLabel: 'REFRESH',
                        actionColor: AppColors.skyBlue,
                        actionShadow: AppColors.royalBlue,
                        onAction: () => _controller.retryAndRefresh(),
                      );
                    }

                    return RefreshIndicator(
                      onRefresh: () => _controller.retryAndRefresh(),
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.only(bottom: 10),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _LeaderboardRowCard(
                          entry: entries[index],
                        ),
                      ),
                    );
                  }),
                ),

                const SizedBox(height: 10),

                // Fixed Sticky Bottom Card: MY POSITION (always visible while list scrolls)
                Obx(() {
                  final prof = _controller.profile.value;
                  final myEntry = _controller.myPositionEntry.value;
                  final pending = _controller.pendingOfflineScore.value;
                  final localBest = settings?.bestScore.value ?? 0;

                  return _MyPositionCard(
                    profile: prof,
                    myEntry: myEntry,
                    localBestScore: localBest,
                    pendingScore: pending,
                    onSignInTap: (!prof.isAuthenticated && prof.isConfigured)
                        ? () => _controller.signInWithPlayGames()
                        : null,
                  );
                }),
              ],
            ),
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
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppColors.sunnyYellow : AppColors.cardCream,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.inkOutline,
            width: active ? 2.8 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: active ? const Color(0xFFCC8200) : const Color(0xFFCBB68E),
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
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: active ? AppColors.inkOutline : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _LeaderboardRowCard extends StatelessWidget {
  const _LeaderboardRowCard({required this.entry});

  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) {
    final rank = entry.rank;
    final isTop1 = rank == 1;
    final isTop2 = rank == 2;
    final isTop3 = rank == 3;
    final isPodium = isTop1 || isTop2 || isTop3;

    Color bg = AppColors.cardCream;
    Color borderColor = AppColors.inkOutline;
    double borderWidth = 2.2;

    if (entry.isCurrentPlayer) {
      bg = const Color(0xFFDDF7EC);
      borderColor = AppColors.emeraldDark;
      borderWidth = 3.0;
    } else if (isTop1) {
      bg = const Color(0xFFFFF2C2);
      borderColor = const Color(0xFFE09100);
      borderWidth = 3.0;
    } else if (isTop2) {
      bg = const Color(0xFFF3F6FA);
      borderColor = const Color(0xFF7B8FA6);
      borderWidth = 2.6;
    } else if (isTop3) {
      bg = const Color(0xFFFCE8D8);
      borderColor = const Color(0xFFB56632);
      borderWidth = 2.6;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: const [
          BoxShadow(
            color: Color(0x221B2440),
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          // LEFT: RANK
          SizedBox(
            width: 58,
            child: _RankBadge(
              rank: rank,
              displayRank: entry.displayRank,
              isTop1: isTop1,
              isTop2: isTop2,
              isTop3: isTop3,
            ),
          ),

          // CENTER: PROFILE IMAGE + PLAYER NAME (+ YOU badge if signed-in user)
          _PlayerAvatar(
            avatarBytes: entry.avatarBytes,
            displayName: entry.displayName,
            radius: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    entry.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                if (entry.isCurrentPlayer) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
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
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(width: 10),

          // RIGHT: HIGHEST SCORE
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                entry.formattedScore,
                style: TextStyle(
                  fontFamily: AppTextStyles.fontFamily,
                  fontSize: isPodium ? 17.5 : 16,
                  fontWeight: FontWeight.w700,
                  color: isTop1
                      ? const Color(0xFFB36B00)
                      : (entry.isCurrentPlayer
                          ? AppColors.emeraldDark
                          : AppColors.textDark),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({
    required this.rank,
    required this.displayRank,
    required this.isTop1,
    required this.isTop2,
    required this.isTop3,
  });

  final int? rank;
  final String displayRank;
  final bool isTop1;
  final bool isTop2;
  final bool isTop3;

  @override
  Widget build(BuildContext context) {
    final text = rank != null ? '#$rank' : (displayRank.isNotEmpty ? displayRank : '--');

    if (isTop1 || isTop2 || isTop3) {
      final badgeColor = isTop1
          ? const Color(0xFFFFC107)
          : (isTop2 ? const Color(0xFFC8D4E3) : const Color(0xFFD98A4E));
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: badgeColor,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppColors.inkOutline, width: 1.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isTop1 ? Icons.workspace_premium_rounded : Icons.military_tech_rounded,
              size: 14,
              color: AppColors.inkOutline,
            ),
            const SizedBox(width: 2),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkOutline,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: AppTextStyles.fontFamily,
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
          color: AppColors.textMuted,
        ),
      ),
    );
  }
}

class _MyPositionCard extends StatelessWidget {
  const _MyPositionCard({
    required this.profile,
    required this.myEntry,
    required this.localBestScore,
    required this.pendingScore,
    this.onSignInTap,
  });

  final LeaderboardPlayerProfile profile;
  final LeaderboardEntry? myEntry;
  final int localBestScore;
  final int pendingScore;
  final VoidCallback? onSignInTap;

  @override
  Widget build(BuildContext context) {
    final name = (myEntry?.displayName.isNotEmpty ?? false)
        ? myEntry!.displayName
        : (profile.hasValidName ? profile.displayName : 'Guest Flyer');
    final avatar = myEntry?.avatarBytes ?? profile.avatarBytes;

    final hasValidRank = myEntry?.rank != null && myEntry!.rank! > 0;
    final rankText = hasValidRank
        ? 'YOUR RANK #${MethodChannelPlayGamesBackend.formatScore(myEntry!.rank!)}'
        : 'Rank unavailable';

    final bestDisplayScore = myEntry != null
        ? myEntry!.formattedScore
        : MethodChannelPlayGamesBackend.formatScore(
            localBestScore > pendingScore ? localBestScore : pendingScore,
          );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF233058), Color(0xFF17203C)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.sunnyYellow, width: 2.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x5512233C),
            offset: Offset(0, 6),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text(
                'MY POSITION',
                style: TextStyle(
                  fontFamily: AppTextStyles.fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: AppColors.sunnyYellow,
                ),
              ),
              const Spacer(),
              if (pendingScore > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldenOrange,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'SYNC PENDING',
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _PlayerAvatar(
                avatarBytes: avatar,
                displayName: name,
                radius: 22,
                borderColor: AppColors.sunnyYellow,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rankText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTextStyles.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: hasValidRank
                            ? AppColors.mintGreen
                            : Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTextStyles.fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'BEST SCORE',
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: Color(0xFFB7C5E8),
                    ),
                  ),
                  Text(
                    bestDisplayScore,
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.sunnyYellow,
                    ),
                  ),
                ],
              ),
              if (onSignInTap != null) ...[
                const SizedBox(width: 8),
                CustomButton(
                  width: 82,
                  height: 36,
                  fontSize: 11,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  borderRadius: 10,
                  label: 'SIGN IN',
                  color: AppColors.mintGreen,
                  shadowColor: AppColors.emeraldDark,
                  onPressed: onSignInTap ?? () {},
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayerAvatar extends StatelessWidget {
  const _PlayerAvatar({
    required this.avatarBytes,
    required this.displayName,
    this.radius = 20,
    this.borderColor = AppColors.inkOutline,
  });

  final Uint8List? avatarBytes;
  final String displayName;
  final double radius;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final initial =
        displayName.trim().isNotEmpty ? displayName.trim()[0].toUpperCase() : '?';

    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.skyBlue,
        border: Border.all(color: borderColor, width: 2),
      ),
      child: ClipOval(
        child: avatarBytes != null
            ? Image.memory(
                avatarBytes!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: radius * 0.85,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              )
            : Center(
                child: Text(
                  initial,
                  style: TextStyle(
                    fontFamily: AppTextStyles.fontFamily,
                    fontSize: radius * 0.85,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
      ),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.showSpinner = false,
    this.actionLabel,
    this.actionColor,
    this.actionShadow,
    this.actionTextColor = Colors.white,
    this.onAction,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool showSpinner;
  final String? actionLabel;
  final Color? actionColor;
  final Color? actionShadow;
  final Color actionTextColor;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.cardCream,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.inkOutline, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x361B2440),
                  offset: Offset(0, 6),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 46, color: iconColor),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontFamily,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body,
                ),
                if (showSpinner) ...[
                  const SizedBox(height: 16),
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: AppColors.royalBlue,
                    ),
                  ),
                ],
                if (actionLabel != null) ...[
                  const SizedBox(height: 16),
                  CustomButton(
                    width: 200,
                    height: 46,
                    fontSize: 15,
                    label: actionLabel!,
                    color: actionColor ?? AppColors.royalBlue,
                    shadowColor: actionShadow ?? AppColors.deepNavy,
                    textColor: actionTextColor,
                    onPressed: onAction ?? () {},
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
