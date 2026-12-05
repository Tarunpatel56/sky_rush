import 'dart:math' as math;

import 'package:get/get.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/mission_data.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';

/// Tracks persistent progress across all gameplay, economy, and skin missions.
class MissionManager extends GetxController {
  MissionManager({
    required StorageService storageService,
    required CoinManager coinManager,
  })  : _storage = storageService,
        _coins = coinManager;

  final StorageService _storage;
  final CoinManager _coins;

  final RxList<MissionStateItem> items = <MissionStateItem>[].obs;
  final RxInt claimableCount = 0.obs;

  int _totalCoinsCollected = 0;
  int _totalGamesPlayed = 0;
  int _totalScore = 0;
  int _bestScore = 0;
  int _unlockedNonDefaultBirds = 0;
  int _totalPlaySeconds = 0;
  final Set<String> _claimedIds = {};
  bool _dirtyState = false;
  bool _dirtyScore = false;
  bool _dirtyPlaySeconds = false;

  Future<void> initialize({
    required int unlockedNonDefaultBirds,
    required int totalGamesPlayed,
  }) async {
    await _storage.init();
    _totalGamesPlayed = math.max(totalGamesPlayed, _storage.getTotalGamesPlayed());
    _totalScore = _storage.getTotalScoreAccumulated();
    _bestScore = _storage.getBestScore();
    _totalPlaySeconds = _storage.getTotalPlaySeconds();
    _unlockedNonDefaultBirds = unlockedNonDefaultBirds;

    final map = _storage.getJsonMap(AppConstants.keyMissionsState);
    if (map.isNotEmpty) {
      _totalCoinsCollected =
          math.max(0, (map['totalCoinsCollected'] as num?)?.toInt() ?? 0);
      _bestScore = math.max(
        _bestScore,
        (map['bestScore'] as num?)?.toInt() ?? 0,
      );
      final claimed = map['claimedIds'];
      if (claimed is List) {
        _claimedIds
          ..clear()
          ..addAll(claimed.map((e) => e.toString()));
      }
    }

    _rebuildItems();
  }

  Future<void> recordCoinsCollected(
    int amount, {
    bool deferPersist = false,
  }) async {
    if (amount <= 0) return;
    _totalCoinsCollected += amount;
    if (deferPersist) {
      _dirtyState = true;
      return;
    }
    _rebuildItems();
    await _persist();
  }

  Future<void> recordPointScored({
    int currentRunScore = 0,
    bool deferPersist = false,
  }) async {
    _totalScore += 1;
    if (currentRunScore > _bestScore) {
      _bestScore = currentRunScore;
      _dirtyState = true;
    }
    if (deferPersist) {
      _dirtyScore = true;
      return;
    }
    _rebuildItems();
    await _storage.setTotalScoreAccumulated(_totalScore);
  }

  Future<void> recordGameCompleted({int runScore = 0}) async {
    _totalGamesPlayed += 1;
    if (runScore > _bestScore) {
      _bestScore = runScore;
    }
    await flush();
  }

  Future<void> recordBirdUnlocked(int nonDefaultOwnedCount) async {
    _unlockedNonDefaultBirds =
        math.max(_unlockedNonDefaultBirds, nonDefaultOwnedCount);
    _rebuildItems();
    await _persist();
  }

  Future<void> recordPlaySeconds(
    int seconds, {
    bool deferPersist = false,
  }) async {
    if (seconds <= 0) return;
    _totalPlaySeconds += seconds;
    if (deferPersist) {
      _dirtyPlaySeconds = true;
      return;
    }
    _rebuildItems();
    await _storage.setTotalPlaySeconds(_totalPlaySeconds);
  }

  /// Syncs mission UI items and flushes any deferred counters to disk.
  Future<void> flush() async {
    final anyDirty = _dirtyState || _dirtyScore || _dirtyPlaySeconds;
    _rebuildItems();
    if (_dirtyScore) {
      _dirtyScore = false;
      await _storage.setTotalScoreAccumulated(_totalScore);
    }
    if (_dirtyPlaySeconds) {
      _dirtyPlaySeconds = false;
      await _storage.setTotalPlaySeconds(_totalPlaySeconds);
    }
    if (_dirtyState || anyDirty) {
      _dirtyState = false;
      await _persist();
    }
  }

  Future<int> claimMissionReward(String missionId) async {
    final idx = items.indexWhere((i) => i.definition.id == missionId);
    if (idx < 0) return 0;
    final item = items[idx];
    if (!item.isClaimable) return 0;

    final reward = item.definition.rewardCoins;
    final tx = await _coins.grantBonusCoins(
      amount: reward,
      transactionId: 'mission_$missionId',
      sourceLabel: missionId,
    );
    if (!tx.success && !tx.wasDuplicate) return 0;

    _claimedIds.add(missionId);
    _rebuildItems();
    await _persist();
    return reward;
  }

  int _progressFor(MissionType type) {
    switch (type) {
      case MissionType.collectCoins:
        return _totalCoinsCollected;
      case MissionType.playGames:
        return _totalGamesPlayed;
      case MissionType.totalScore:
        return _totalScore;
      case MissionType.bestScore:
        return _bestScore;
      case MissionType.unlockBird:
        return _unlockedNonDefaultBirds;
      case MissionType.playMinutes:
        return _totalPlaySeconds ~/ 60;
    }
  }

  void _rebuildItems() {
    final next = <MissionStateItem>[];
    var claimable = 0;
    for (final def in MissionCatalog.allMissions) {
      final claimed = _claimedIds.contains(def.id);
      final prog = _progressFor(def.type);
      final stateItem = MissionStateItem(
        definition: def,
        progress: prog,
        claimed: claimed,
      );
      if (stateItem.isClaimable) {
        claimable++;
      }
      next.add(stateItem);
    }
    items.assignAll(next);
    claimableCount.value = claimable;
  }

  Future<void> _persist() async {
    await _storage.setJsonMap(AppConstants.keyMissionsState, <String, dynamic>{
      'totalCoinsCollected': _totalCoinsCollected,
      'bestScore': _bestScore,
      'claimedIds': _claimedIds.toList(growable: false),
    });
  }
}
