/// Application-wide constants for Sky Rush.
class AppConstants {
  AppConstants._();

  static const String appName = 'Sky Rush';
  static const String appVersion = '1.0.2';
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

  // Google Play Games Services v2 configuration & Global Leaderboard keys
  static const String playGamesProjectId = '473559285315';
  static const String playGamesLeaderboardName = 'SkyRush Global';
  static const String playGamesGlobalLeaderboardId = 'Cgklw_zUkuQNEAIQAQ';
  static const String keyPlayerDisplayName = 'sky_rush_player_display_name_v1';
  static const String keyNameSetupCompleted = 'sky_rush_name_setup_done_v1';
  static const String keyGpgsPlayerId = 'sky_rush_gpgs_player_id_v1';
  static const String keyGpgsDisplayName = 'sky_rush_gpgs_display_name_v1';
  static const String keyGpgsManualSignOut = 'sky_rush_gpgs_manual_signout_v1';

  // Environment & visual preferences
  static const String keyDynamicDayNightEnabled = 'sky_rush_dynamic_day_night_v1';
  static const String keyWeatherEffectsEnabled = 'sky_rush_weather_effects_v1';
  static const String keyPendingLeaderboardScore =
      'sky_rush_pending_lb_score_v1';
  static const String keySubmittedBestLeaderboardScore =
      'sky_rush_submitted_lb_best_v1';
  static const String keySubmittedDailyDate = 'sky_rush_submitted_daily_date_v1';
  static const String keySubmittedDailyScore =
      'sky_rush_submitted_daily_best_v1';

  // Splash duration
  static const Duration splashDelay = Duration(milliseconds: 1900);

  // Medal thresholds
  static const int bronzeScore = 10;
  static const int silverScore = 25;
  static const int goldScore = 50;
  static const int platinumScore = 100;
}
