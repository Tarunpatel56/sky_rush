import 'package:flutter/foundation.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';

/// Optional backend adapter (e.g., FirebaseAnalytics) plugged in when configured.
abstract interface class AnalyticsBackend {
  Future<void> logEvent(String name, Map<String, Object?> parameters);
}

/// Tracks core non-PII monetization & gameplay events locally and optionally
/// forwards to a configured analytics backend (such as Firebase Analytics).
class AnalyticsManager {
  AnalyticsManager({
    required StorageService storageService,
    this.backend,
  }) : _storage = storageService;

  final StorageService _storage;
  final AnalyticsBackend? backend;

  final Map<String, int> _eventCounts = {};
  final List<String> _recentEvents = [];
  bool _dirty = false;

  Map<String, int> get eventCounts => Map.unmodifiable(_eventCounts);
  List<String> get recentEvents => List.unmodifiable(_recentEvents);

  Future<void> load() async {
    await _storage.init();
    final saved = _storage.getJsonMap(AppConstants.keyAnalyticsSummary);
    _eventCounts.clear();
    saved.forEach((key, value) {
      if (value is int) {
        _eventCounts[key] = value;
      } else if (value is num) {
        _eventCounts[key] = value.toInt();
      }
    });
  }

  Future<void> logGameSessionStart() => _track('game_session_start');

  Future<void> logGameStart({required String skinId}) =>
      _track('game_start', params: {'skin_id': skinId}, deferPersist: true);

  Future<void> logGameOver({
    required int score,
    required int coinsCollected,
    required String skinId,
  }) =>
      _track(
        'game_over',
        params: {
          'score': score,
          'coins_collected': coinsCollected,
          'skin_id': skinId,
        },
        deferPersist: true,
      );

  Future<void> logCoinCollection({required int amount, required String source}) =>
      _track(
        'coin_collection',
        params: {'amount': amount, 'source': source},
        deferPersist: true,
      );

  Future<void> logBirdSelected({required String skinId}) =>
      _track('bird_selection', params: {'skin_id': skinId});

  Future<void> logSkinPurchase({required String skinId, required int price}) =>
      _track('skin_purchase', params: {'skin_id': skinId, 'price': price});

  Future<void> logRewardedAdCompleted({required String placement}) =>
      _track(
        'rewarded_ad_completed',
        params: {'placement': placement},
        deferPersist: true,
      );

  Future<void> logInterstitialImpression({required int runNumber}) =>
      _track(
        'interstitial_impression',
        params: {'run_number': runNumber},
        deferPersist: true,
      );

  Future<void> logCoinPackPurchase({
    required String productId,
    required int coins,
  }) =>
      _track(
        'coin_pack_purchase',
        params: {'product_id': productId, 'coins': coins},
      );

  Future<void> logDailyRewardClaim({required int day, required int coins}) =>
      _track('daily_reward_claim', params: {'day': day, 'coins': coins});

  /// Flushes batched analytics counters to SharedPreferences outside active transitions.
  Future<void> flush() async {
    if (!_dirty) return;
    _dirty = false;
    await _storage.setJsonMap(
      AppConstants.keyAnalyticsSummary,
      _eventCounts,
    );
  }

  Future<void> _track(
    String name, {
    Map<String, Object?> params = const <String, Object?>{},
    bool deferPersist = false,
  }) async {
    _eventCounts[name] = (_eventCounts[name] ?? 0) + 1;
    _recentEvents.add(name);
    if (_recentEvents.length > 50) {
      _recentEvents.removeAt(0);
    }

    try {
      await backend?.logEvent(name, params);
    } catch (e) {
      debugPrint('Analytics backend log ignored ($name): $e');
    }

    if (deferPersist) {
      _dirty = true;
      return;
    }
    _dirty = false;
    await _storage.setJsonMap(
      AppConstants.keyAnalyticsSummary,
      _eventCounts,
    );
  }
}
