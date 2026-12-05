/// Application-wide constants for Sky Rush.
class AppConstants {
  AppConstants._();

  static const String appName = 'Sky Rush';
  static const String appVersion = '1.0.0';
  static const String appTagline = 'Soar Beyond the Clouds!';
  static const String packageId = 'com.skyrush.sky_rush';

  // SharedPreferences keys
  static const String keyBestScore = 'sky_rush_best_score';
  static const String keySoundEnabled = 'sky_rush_sound_enabled';
  static const String keyMusicEnabled = 'sky_rush_music_enabled';
  static const String keyVibrationEnabled = 'sky_rush_vibration_enabled';
  static const String keyTotalGamesPlayed = 'sky_rush_total_games_played';

  // Monetization & progression persistence keys (no credentials stored)
  static const String keyEconomyLedger = 'sky_rush_economy_ledger_v1';
  static const String keyUnlockedSkins = 'sky_rush_unlocked_skins_v1';
  static const String keySelectedSkin = 'sky_rush_selected_skin_v1';
  static const String keyRemoveAdsOwned = 'sky_rush_remove_ads_v1';
  static const String keyDailyRewardState = 'sky_rush_daily_reward_v1';
  static const String keyMissionsState = 'sky_rush_missions_v1';
  static const String keyAnalyticsSummary = 'sky_rush_analytics_v1';
  static const String keyTotalScoreAccumulated = 'sky_rush_total_score_v1';
  static const String keyTotalPlaySeconds = 'sky_rush_play_seconds_v1';

  // Splash duration
  static const Duration splashDelay = Duration(milliseconds: 1900);

  // Medal thresholds
  static const int bronzeScore = 10;
  static const int silverScore = 25;
  static const int goldScore = 50;
  static const int platinumScore = 100;
}
