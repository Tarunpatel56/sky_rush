import 'dart:async';

import 'package:get/get.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/transaction_manager.dart';

/// Reactive controller managing player wallet balance, per-run coin collection,
/// rewarded coin doubling, and transaction persistence.
class CoinManager extends GetxController {
  CoinManager({
    required TransactionManager transactionManager,
    required AudioManager audioManager,
    required AnalyticsManager analyticsManager,
  })  : _tx = transactionManager,
        _audio = audioManager,
        _analytics = analyticsManager;

  final TransactionManager _tx;
  final AudioManager _audio;
  final AnalyticsManager _analytics;

  final RxInt walletBalance = 0.obs;
  final RxInt runCoinsCollected = 0.obs;
  final RxBool hasDoubledRunCoins = false.obs;

  final int _sessionStamp = DateTime.now().microsecondsSinceEpoch;
  int _runCounter = 0;
  int _coinSeq = 0;
  int _rewardSeq = 0;

  TransactionManager get ledger => _tx;

  Future<void> initialize() async {
    await _tx.load();
    walletBalance.value = _tx.walletBalance;
  }

  void syncBalance() {
    walletBalance.value = _tx.walletBalance;
  }

  void startNewRun() {
    _runCounter++;
    _coinSeq = 0;
    runCoinsCollected.value = 0;
    hasDoubledRunCoins.value = false;
  }

  /// Collects a gameplay coin with strict one-shot deduplication and deferred disk flush.
  Future<bool> collectGameplayCoin({
    int value = GameConfig.coinValue,
    bool persistImmediately = false,
  }) async {
    if (value <= 0) return false;
    _coinSeq++;
    final txId = 'gp_${_sessionStamp}_${_runCounter}_$_coinSeq';
    final res = await _tx.creditCoins(
      amount: value,
      source: CoinSourceBucket.gameplay,
      transactionId: txId,
      persistImmediately: persistImmediately,
      persistTxHistory: false,
    );
    if (!res.success) return false;

    runCoinsCollected.value += value;
    walletBalance.value = res.newBalance;
    unawaited(_audio.playCoin());
    return true;
  }

  /// Flushes any deferred gameplay coin transactions to disk cleanly.
  Future<void> flushPendingCoins() => _tx.flush();

  /// Doubles coins collected during the current run after a verified Rewarded Ad.
  Future<TransactionResult> doubleRunCoinsAfterAd({
    required String rewardEventId,
  }) async {
    if (hasDoubledRunCoins.value || runCoinsCollected.value <= 0) {
      return TransactionResult(
        success: false,
        newBalance: walletBalance.value,
        wasDuplicate: hasDoubledRunCoins.value,
        errorMessage: hasDoubledRunCoins.value
            ? 'Run coins already doubled.'
            : 'No coins collected in this run.',
      );
    }

    final bonus = runCoinsCollected.value;
    final res = await _tx.creditCoins(
      amount: bonus,
      source: CoinSourceBucket.rewardedAd,
      transactionId: 'double_${_runCounter}_$rewardEventId',
    );
    if (res.success) {
      hasDoubledRunCoins.value = true;
      runCoinsCollected.value += bonus;
      walletBalance.value = res.newBalance;
      await _audio.playReward();
      await _analytics.logCoinCollection(amount: bonus, source: 'rewarded_2x');
    }
    return res;
  }

  /// Grants coins from watching a voluntary Rewarded Ad (+50 coins etc.).
  Future<TransactionResult> grantRewardedAdCoins({
    int amount = GameConfig.rewardedBonusCoins,
    String? rewardEventId,
    String placement = 'menu_bonus',
  }) async {
    _rewardSeq++;
    final id = rewardEventId ?? 'ad_${DateTime.now().microsecondsSinceEpoch}_$_rewardSeq';
    final res = await _tx.creditCoins(
      amount: amount,
      source: CoinSourceBucket.rewardedAd,
      transactionId: id,
    );
    if (res.success) {
      walletBalance.value = res.newBalance;
      await _audio.playReward();
      await _analytics.logCoinCollection(amount: amount, source: 'rewarded_$placement');
    }
    return res;
  }

  /// Grants coins from Daily Rewards or Missions.
  Future<TransactionResult> grantBonusCoins({
    required int amount,
    required String transactionId,
    required String sourceLabel,
  }) async {
    final res = await _tx.creditCoins(
      amount: amount,
      source: CoinSourceBucket.dailyOrMission,
      transactionId: transactionId,
    );
    if (res.success) {
      walletBalance.value = res.newBalance;
      await _audio.playReward();
      await _analytics.logCoinCollection(amount: amount, source: sourceLabel);
    }
    return res;
  }

  /// Grants coins strictly from a verified Google Play Billing purchase.
  Future<TransactionResult> grantVerifiedPaidCoins({
    required int amount,
    required String purchaseId,
    required String productId,
  }) async {
    final res = await _tx.creditCoins(
      amount: amount,
      source: CoinSourceBucket.paid,
      transactionId: purchaseId,
      isIapPurchase: true,
    );
    if (res.success) {
      walletBalance.value = res.newBalance;
      await _audio.playPurchase();
      await _analytics.logCoinPackPurchase(productId: productId, coins: amount);
      await _analytics.logCoinCollection(amount: amount, source: 'iap_$productId');
    }
    return res;
  }
}
