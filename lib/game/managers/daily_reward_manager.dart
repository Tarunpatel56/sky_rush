import 'dart:async';

import 'package:get/get.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';

/// 7-day escalating daily login reward system with countdown & duplicate protection.
class DailyRewardManager extends GetxController {
  DailyRewardManager({
    required StorageService storageService,
    required CoinManager coinManager,
    required AnalyticsManager analyticsManager,
    DateTime Function()? clock,
  })  : _storage = storageService,
        _coins = coinManager,
        _analytics = analyticsManager,
        _clock = clock ?? DateTime.now;

  final StorageService _storage;
  final CoinManager _coins;
  final AnalyticsManager _analytics;
  final DateTime Function() _clock;

  static const List<int> dailyCoinRewards = [
    50,
    100,
    250,
    500,
    800,
    1200,
    2500,
  ];

  final RxInt currentDayIndex = 0.obs; // 0..6 representing Day 1..7
  final RxBool canClaimToday = true.obs;
  final RxString countdownFormatted = 'READY!'.obs;
  final RxList<String> claimHistory = <String>[].obs;

  String _lastClaimDateKey = '';
  Timer? _countdownTimer;

  int get nextRewardDayNumber => currentDayIndex.value + 1;
  int get nextRewardCoins =>
      dailyCoinRewards[currentDayIndex.value.clamp(0, dailyCoinRewards.length - 1)];

  Future<void> initialize() async {
    await _storage.init();
    final raw = _storage.getJsonMap(AppConstants.keyDailyRewardState);
    if (raw.isNotEmpty) {
      currentDayIndex.value =
          ((raw['currentDayIndex'] as num?)?.toInt() ?? 0).clamp(0, 6);
      _lastClaimDateKey = (raw['lastClaimDateKey'] ?? '').toString();
      final hist = raw['claimHistory'];
      if (hist is List) {
        claimHistory.assignAll(hist.map((e) => e.toString()));
      }
    }
    refreshAvailability();
  }

  void startCountdownTicker() {
    refreshAvailability();
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => refreshAvailability(),
    );
  }

  void stopCountdownTicker() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void refreshAvailability() {
    final now = _clock();
    final todayKey = _dateKey(now);

    if (_lastClaimDateKey.isEmpty) {
      canClaimToday.value = true;
      countdownFormatted.value = 'READY!';
      return;
    }

    if (_lastClaimDateKey == todayKey) {
      canClaimToday.value = false;
      final nextMidnight = DateTime(now.year, now.month, now.day + 1);
      final diff = nextMidnight.difference(now);
      final h = diff.inHours.toString().padLeft(2, '0');
      final m = (diff.inMinutes % 60).toString().padLeft(2, '0');
      final s = (diff.inSeconds % 60).toString().padLeft(2, '0');
      countdownFormatted.value = '$h:$m:$s';
      return;
    }

    // Check if player missed > 1 full day (reset streak to Day 1 if broken)
    final lastDate = DateTime.tryParse(_lastClaimDateKey);
    if (lastDate != null) {
      final todayMidnight = DateTime(now.year, now.month, now.day);
      final dayGap = todayMidnight.difference(lastDate).inDays;
      if (dayGap > 1) {
        currentDayIndex.value = 0;
      }
    }

    canClaimToday.value = true;
    countdownFormatted.value = 'READY!';
  }

  /// Claims today's reward once, updates streak/history, and persists immediately.
  Future<int> claimTodayReward() async {
    refreshAvailability();
    if (!canClaimToday.value) return 0;

    final now = _clock();
    final todayKey = _dateKey(now);
    final dayNumber = nextRewardDayNumber;
    final reward = nextRewardCoins;

    final txRes = await _coins.grantBonusCoins(
      amount: reward,
      transactionId: 'daily_$todayKey',
      sourceLabel: 'daily_day_$dayNumber',
    );
    if (!txRes.success) {
      canClaimToday.value = false;
      return 0;
    }

    _lastClaimDateKey = todayKey;
    claimHistory.add('Day $dayNumber (+$reward) • $todayKey');
    if (claimHistory.length > 30) {
      claimHistory.removeAt(0);
    }

    currentDayIndex.value = (currentDayIndex.value + 1) % dailyCoinRewards.length;
    await _persist();
    await _analytics.logDailyRewardClaim(day: dayNumber, coins: reward);
    refreshAvailability();
    return reward;
  }

  static String _dateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _persist() async {
    await _storage.setJsonMap(AppConstants.keyDailyRewardState, <String, dynamic>{
      'currentDayIndex': currentDayIndex.value,
      'lastClaimDateKey': _lastClaimDateKey,
      'claimHistory': claimHistory.toList(growable: false),
    });
  }

  @override
  void onClose() {
    _countdownTimer?.cancel();
    super.onClose();
  }
}
