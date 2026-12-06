import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';

/// Persists Sky Rush preferences, player stats, economy ledger, skins,
/// daily rewards, missions, and non-PII analytics aggregates via SharedPreferences.
class StorageService {
  SharedPreferences? _prefs;

  Future<void> init() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (e, st) {
      debugPrint('StorageService init failed: $e\n$st');
    }
  }

  Future<SharedPreferences?> _ensurePrefs() async {
    if (_prefs == null) {
      await init();
    }
    return _prefs;
  }

  int getBestScore() => _prefs?.getInt(AppConstants.keyBestScore) ?? 0;

  Future<void> setBestScore(int value) async {
    await _writeInt(AppConstants.keyBestScore, value);
  }

  bool getSoundEnabled() =>
      _prefs?.getBool(AppConstants.keySoundEnabled) ?? true;

  Future<void> setSoundEnabled(bool enabled) async {
    await _writeBool(AppConstants.keySoundEnabled, enabled);
  }

  bool getMusicEnabled() =>
      _prefs?.getBool(AppConstants.keyMusicEnabled) ?? true;

  Future<void> setMusicEnabled(bool enabled) async {
    await _writeBool(AppConstants.keyMusicEnabled, enabled);
  }

  bool getVibrationEnabled() =>
      _prefs?.getBool(AppConstants.keyVibrationEnabled) ?? true;

  Future<void> setVibrationEnabled(bool enabled) async {
    await _writeBool(AppConstants.keyVibrationEnabled, enabled);
  }

  int getTotalGamesPlayed() =>
      _prefs?.getInt(AppConstants.keyTotalGamesPlayed) ?? 0;

  Future<void> setTotalGamesPlayed(int count) async {
    await _writeInt(AppConstants.keyTotalGamesPlayed, count);
  }

  int getTotalScoreAccumulated() =>
      _prefs?.getInt(AppConstants.keyTotalScoreAccumulated) ?? 0;

  Future<void> setTotalScoreAccumulated(int value) async {
    await _writeInt(AppConstants.keyTotalScoreAccumulated, value);
  }

  int getTotalPlaySeconds() =>
      _prefs?.getInt(AppConstants.keyTotalPlaySeconds) ?? 0;

  Future<void> setTotalPlaySeconds(int value) async {
    await _writeInt(AppConstants.keyTotalPlaySeconds, value);
  }

  bool getRemoveAdsOwned() =>
      _prefs?.getBool(AppConstants.keyRemoveAdsOwned) ?? false;

  Future<void> setRemoveAdsOwned(bool owned) async {
    await _writeBool(AppConstants.keyRemoveAdsOwned, owned);
  }

  Set<String> getUnlockedSkins() {
    final list = _prefs?.getStringList(AppConstants.keyUnlockedSkins);
    final set = <String>{BirdSkinCatalog.defaultSkinId};
    if (list != null) {
      set.addAll(list);
    }
    return set;
  }

  Future<void> setUnlockedSkins(Set<String> skinIds) async {
    try {
      final prefs = await _ensurePrefs();
      final sanitized = <String>{
        BirdSkinCatalog.defaultSkinId,
        ...skinIds,
      }.toList(growable: false);
      await prefs?.setStringList(AppConstants.keyUnlockedSkins, sanitized);
    } catch (e) {
      debugPrint('Failed to persist unlocked skins: $e');
    }
  }

  String getSelectedSkinId() =>
      _prefs?.getString(AppConstants.keySelectedSkin) ??
      BirdSkinCatalog.defaultSkinId;

  Future<void> setSelectedSkinId(String skinId) async {
    try {
      final prefs = await _ensurePrefs();
      await prefs?.setString(AppConstants.keySelectedSkin, skinId);
    } catch (e) {
      debugPrint('Failed to persist selected skin: $e');
    }
  }

  Map<String, dynamic> getJsonMap(String key) {
    final raw = _prefs?.getString(key);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(k.toString(), v),
        );
      }
    } catch (e) {
      debugPrint('Corrupt JSON map ignored for $key: $e');
    }
    return <String, dynamic>{};
  }

  Future<void> setJsonMap(String key, Map<String, dynamic> data) async {
    try {
      final prefs = await _ensurePrefs();
      await prefs?.setString(key, jsonEncode(data));
    } catch (e) {
      debugPrint('Failed to persist JSON map for $key: $e');
    }
  }

  Future<void> _writeInt(String key, int value) async {
    try {
      final prefs = await _ensurePrefs();
      await prefs?.setInt(key, value);
    } catch (e) {
      debugPrint('Failed to persist int $key: $e');
    }
  }

  Future<void> _writeBool(String key, bool value) async {
    try {
      final prefs = await _ensurePrefs();
      await prefs?.setBool(key, value);
    } catch (e) {
      debugPrint('Failed to persist bool $key: $e');
    }
  }

  Future<void> _writeString(String key, String value) async {
    try {
      final prefs = await _ensurePrefs();
      await prefs?.setString(key, value);
    } catch (e) {
      debugPrint('Failed to persist string $key: $e');
    }
  }

  String getPlayerDisplayName() =>
      _prefs?.getString(AppConstants.keyPlayerDisplayName) ?? '';

  Future<void> setPlayerDisplayName(String value) =>
      _writeString(AppConstants.keyPlayerDisplayName, value);

  bool getNameSetupCompleted() =>
      _prefs?.getBool(AppConstants.keyNameSetupCompleted) ?? false;

  Future<void> setNameSetupCompleted(bool done) =>
      _writeBool(AppConstants.keyNameSetupCompleted, done);

  String getGpgsPlayerId() =>
      _prefs?.getString(AppConstants.keyGpgsPlayerId) ?? '';

  Future<void> setGpgsPlayerId(String playerId) =>
      _writeString(AppConstants.keyGpgsPlayerId, playerId);

  String getGpgsDisplayName() =>
      _prefs?.getString(AppConstants.keyGpgsDisplayName) ?? '';

  Future<void> setGpgsDisplayName(String displayName) =>
      _writeString(AppConstants.keyGpgsDisplayName, displayName);

  bool getGpgsManualSignOut() =>
      _prefs?.getBool(AppConstants.keyGpgsManualSignOut) ?? false;

  Future<void> setGpgsManualSignOut(bool signedOut) =>
      _writeBool(AppConstants.keyGpgsManualSignOut, signedOut);

  bool getDynamicDayNightEnabled() =>
      _prefs?.getBool(AppConstants.keyDynamicDayNightEnabled) ?? true;

  Future<void> setDynamicDayNightEnabled(bool enabled) =>
      _writeBool(AppConstants.keyDynamicDayNightEnabled, enabled);

  bool getWeatherEffectsEnabled() =>
      _prefs?.getBool(AppConstants.keyWeatherEffectsEnabled) ?? true;

  Future<void> setWeatherEffectsEnabled(bool enabled) =>
      _writeBool(AppConstants.keyWeatherEffectsEnabled, enabled);

  int getPendingLeaderboardScore() =>
      _prefs?.getInt(AppConstants.keyPendingLeaderboardScore) ?? 0;

  Future<void> setPendingLeaderboardScore(int value) =>
      _writeInt(AppConstants.keyPendingLeaderboardScore, value);

  int getSubmittedBestLeaderboardScore() =>
      _prefs?.getInt(AppConstants.keySubmittedBestLeaderboardScore) ?? 0;

  Future<void> setSubmittedBestLeaderboardScore(int value) =>
      _writeInt(AppConstants.keySubmittedBestLeaderboardScore, value);

  String getSubmittedDailyDate() =>
      _prefs?.getString(AppConstants.keySubmittedDailyDate) ?? '';

  int getSubmittedDailyScore() =>
      _prefs?.getInt(AppConstants.keySubmittedDailyScore) ?? 0;

  Future<void> setSubmittedDailyBest({
    required String dateKey,
    required int score,
  }) async {
    await _writeString(AppConstants.keySubmittedDailyDate, dateKey);
    await _writeInt(AppConstants.keySubmittedDailyScore, score);
  }
}
