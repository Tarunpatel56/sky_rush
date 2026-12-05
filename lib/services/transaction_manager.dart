import 'dart:math' as math;

import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';

/// Categorized coin source buckets separating free, ad, bonus, and paid coins.
enum CoinSourceBucket {
  gameplay,
  rewardedAd,
  paid,
  dailyOrMission,
}

/// Non-sensitive purchase verification input (tokens never stored in SharedPreferences).
class PurchaseVerificationRequest {
  const PurchaseVerificationRequest({
    required this.productId,
    required this.purchaseId,
    required this.verificationData,
  });

  final String productId;
  final String purchaseId;
  final String verificationData;
}

/// Hook interface allowing backend Google Play Developer API receipt validation.
abstract interface class PurchaseVerifier {
  Future<bool> verifyPurchase(PurchaseVerificationRequest request);
}

/// Default structural verifier ensuring non-empty Play transaction ID & payload.
class StructuralPurchaseVerifier implements PurchaseVerifier {
  const StructuralPurchaseVerifier();

  @override
  Future<bool> verifyPurchase(PurchaseVerificationRequest request) async {
    return request.productId.trim().isNotEmpty &&
        request.purchaseId.trim().isNotEmpty &&
        request.verificationData.trim().isNotEmpty;
  }
}

/// Result of a centralized economy transaction.
class TransactionResult {
  const TransactionResult({
    required this.success,
    required this.newBalance,
    this.wasDuplicate = false,
    this.errorMessage,
  });

  final bool success;
  final int newBalance;
  final bool wasDuplicate;
  final String? errorMessage;
}

/// Centralized, persistent, tamper-guarded transaction ledger separating
/// free gameplay coins, rewarded ad coins, bonus coins, paid coins, and cosmetic debits.
class TransactionManager {
  TransactionManager({required StorageService storageService})
      : _storage = storageService;

  final StorageService _storage;

  int _gameplayCoins = 0;
  int _rewardedAdCoins = 0;
  int _paidCoins = 0;
  int _bonusCoins = 0;
  int _spentCoins = 0;

  final List<String> _recentRewardTxIds = [];
  final Set<String> _recentRewardTxSet = {};
  final Set<String> _sessionOnlyTxSet = {};

  final Set<String> _processedIapPurchaseIds = {};
  final Set<String> _unlockedSkins = {};
  bool _dirty = false;

  static const int _maxRewardHistory = 80;

  int get gameplayCoins => _gameplayCoins;
  int get rewardedAdCoins => _rewardedAdCoins;
  int get paidCoins => _paidCoins;
  int get bonusCoins => _bonusCoins;
  int get spentCoins => _spentCoins;

  int get totalEarnedCoins =>
      _gameplayCoins + _rewardedAdCoins + _paidCoins + _bonusCoins;

  int get walletBalance => math.max(0, totalEarnedCoins - _spentCoins);

  Set<String> get unlockedSkins => Set.unmodifiable(_unlockedSkins);

  Future<void> load() async {
    await _storage.init();
    _unlockedSkins
      ..clear()
      ..addAll(_storage.getUnlockedSkins());

    final map = _storage.getJsonMap(AppConstants.keyEconomyLedger);
    if (map.isEmpty) return;

    _gameplayCoins = _readSafeNonNegInt(map['gameplayCoins']);
    _rewardedAdCoins = _readSafeNonNegInt(map['rewardedAdCoins']);
    _paidCoins = _readSafeNonNegInt(map['paidCoins']);
    _bonusCoins = _readSafeNonNegInt(map['bonusCoins']);
    _spentCoins = _readSafeNonNegInt(map['spentCoins']);

    // Clamp spentCoins cleanly if corrupted so balance is never negative.
    if (_spentCoins > totalEarnedCoins) {
      _spentCoins = totalEarnedCoins;
    }

    final rewardIds = map['recentRewardTxIds'];
    if (rewardIds is List) {
      // Drop legacy per-coin `gp_*` entries so upgraded installs never reject new runs.
      _recentRewardTxIds
        ..clear()
        ..addAll(
          rewardIds
              .map((e) => e.toString())
              .where((id) => !id.startsWith('gp_')),
        );
      _recentRewardTxSet
        ..clear()
        ..addAll(_recentRewardTxIds);
    }

    final iapIds = map['processedIapIds'];
    if (iapIds is List) {
      _processedIapPurchaseIds
        ..clear()
        ..addAll(iapIds.map((e) => e.toString()));
    }
  }

  static int _readSafeNonNegInt(dynamic raw) {
    if (raw is int) return math.max(0, raw);
    if (raw is num) return math.max(0, raw.toInt());
    return 0;
  }

  /// Credits coins atomically into the appropriate bucket, rejecting invalid or duplicate rewards.
  Future<TransactionResult> creditCoins({
    required int amount,
    required CoinSourceBucket source,
    String? transactionId,
    bool isIapPurchase = false,
    bool persistImmediately = true,
    bool persistTxHistory = true,
  }) async {
    if (amount <= 0) {
      return TransactionResult(
        success: false,
        newBalance: walletBalance,
        errorMessage: 'Invalid coin amount.',
      );
    }

    if (transactionId != null && transactionId.isNotEmpty) {
      if (isIapPurchase && _processedIapPurchaseIds.contains(transactionId)) {
        return TransactionResult(
          success: false,
          newBalance: walletBalance,
          wasDuplicate: true,
          errorMessage: 'Purchase already processed.',
        );
      }
      if (!isIapPurchase &&
          (_recentRewardTxSet.contains(transactionId) ||
              _sessionOnlyTxSet.contains(transactionId))) {
        return TransactionResult(
          success: false,
          newBalance: walletBalance,
          wasDuplicate: true,
          errorMessage: 'Reward already claimed.',
        );
      }
    }

    switch (source) {
      case CoinSourceBucket.gameplay:
        _gameplayCoins += amount;
        break;
      case CoinSourceBucket.rewardedAd:
        _rewardedAdCoins += amount;
        break;
      case CoinSourceBucket.paid:
        _paidCoins += amount;
        break;
      case CoinSourceBucket.dailyOrMission:
        _bonusCoins += amount;
        break;
    }

    if (transactionId != null && transactionId.isNotEmpty) {
      if (isIapPurchase) {
        _processedIapPurchaseIds.add(transactionId);
      } else if (persistTxHistory) {
        _recordRewardTxId(transactionId);
      } else {
        _sessionOnlyTxSet.add(transactionId);
        if (_sessionOnlyTxSet.length > 400) {
          _sessionOnlyTxSet.remove(_sessionOnlyTxSet.first);
        }
      }
    }

    if (persistImmediately) {
      await _persist();
    } else {
      _dirty = true;
    }
    return TransactionResult(success: true, newBalance: walletBalance);
  }

  /// Flushes any deferred gameplay coin credits cleanly to disk.
  Future<void> flush() async {
    if (!_dirty) return;
    await _persist();
  }

  /// Atomically purchases and unlocks a bird skin, preventing negative balances and double-charges.
  Future<TransactionResult> purchaseSkin({
    required String skinId,
    required int price,
  }) async {
    if (_unlockedSkins.contains(skinId)) {
      return TransactionResult(
        success: false,
        newBalance: walletBalance,
        wasDuplicate: true,
        errorMessage: 'Skin already unlocked.',
      );
    }
    if (price < 0) {
      return TransactionResult(
        success: false,
        newBalance: walletBalance,
        errorMessage: 'Invalid skin price.',
      );
    }
    if (walletBalance < price) {
      return TransactionResult(
        success: false,
        newBalance: walletBalance,
        errorMessage: 'Insufficient coins.',
      );
    }

    _spentCoins += price;
    _unlockedSkins.add(skinId);
    await _storage.setUnlockedSkins(_unlockedSkins);
    await _persist();

    return TransactionResult(success: true, newBalance: walletBalance);
  }

  bool isIapAlreadyProcessed(String purchaseId) =>
      _processedIapPurchaseIds.contains(purchaseId);

  Future<void> markIapProcessed(String purchaseId) async {
    if (purchaseId.isEmpty) return;
    _processedIapPurchaseIds.add(purchaseId);
    await _persist();
  }

  void _recordRewardTxId(String id) {
    _recentRewardTxIds.add(id);
    _recentRewardTxSet.add(id);
    while (_recentRewardTxIds.length > _maxRewardHistory) {
      final removed = _recentRewardTxIds.removeAt(0);
      _recentRewardTxSet.remove(removed);
    }
  }

  Future<void> _persist() async {
    _dirty = false;
    await _storage.setJsonMap(AppConstants.keyEconomyLedger, <String, dynamic>{
      'gameplayCoins': _gameplayCoins,
      'rewardedAdCoins': _rewardedAdCoins,
      'paidCoins': _paidCoins,
      'bonusCoins': _bonusCoins,
      'spentCoins': _spentCoins,
      'recentRewardTxIds': _recentRewardTxIds,
      'processedIapIds': _processedIapPurchaseIds.toList(growable: false),
    });
  }
}
