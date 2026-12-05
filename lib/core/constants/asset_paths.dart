/// Centralized asset paths for images and audio.
class AssetPaths {
  AssetPaths._();

  // Classic Flame image relative paths (under assets/images/)
  static const String birdUp = 'bird_up.png';
  static const String birdMid = 'bird_mid.png';
  static const String birdDown = 'bird_down.png';
  static const String birdHit = 'bird_hit.png';

  static const String pipeBody = 'pipe_body.png';
  static const String pipeCap = 'pipe_cap.png';

  static const String cloud1 = 'cloud_1.png';
  static const String cloud2 = 'cloud_2.png';
  static const String cloud3 = 'cloud_3.png';

  static const String bgHillsFar = 'bg_hills_far.png';
  static const String bgHillsNear = 'bg_hills_near.png';
  static const String groundTile = 'ground_tile.png';
  static const String sunGlow = 'sun_glow.png';

  // Coin animation frames (Flame relative under assets/images/)
  static const List<String> coinFrames = [
    'coins/coin_0.png',
    'coins/coin_1.png',
    'coins/coin_2.png',
    'coins/coin_3.png',
    'coins/coin_4.png',
    'coins/coin_5.png',
  ];

  // Full Flutter widget asset paths
  static const String coinFull = 'assets/images/coins/coin_0.png';
  static const String birdUpFull = 'assets/images/bird_up.png';
  static const String birdMidFull = 'assets/images/bird_mid.png';
  static const String birdDownFull = 'assets/images/bird_down.png';
  static const String birdHitFull = 'assets/images/bird_hit.png';

  static const String cloud1Full = 'assets/images/cloud_1.png';
  static const String cloud2Full = 'assets/images/cloud_2.png';
  static const String cloud3Full = 'assets/images/cloud_3.png';
  static const String sunGlowFull = 'assets/images/sun_glow.png';
  static const String bgHillsNearFull = 'assets/images/bg_hills_near.png';
  static const String groundTileFull = 'assets/images/ground_tile.png';

  static const String medalBronzeFull = 'assets/images/medal_bronze.png';
  static const String medalSilverFull = 'assets/images/medal_silver.png';
  static const String medalGoldFull = 'assets/images/medal_gold.png';
  static const String medalPlatinumFull = 'assets/images/medal_platinum.png';

  // Audio asset paths for audioplayers AssetSource (relative to assets/)
  static const String audioFlap = 'audio/flap.wav';
  static const String audioScore = 'audio/score.wav';
  static const String audioHit = 'audio/hit.wav';
  static const String audioClick = 'audio/click.wav';
  static const String audioGameOver = 'audio/game_over.wav';
  static const String audioNewRecord = 'audio/new_record.wav';
  static const String audioBgm = 'audio/bgm.wav';
  static const String audioCoin = 'audio/coin.wav';
  static const String audioPurchase = 'audio/purchase.wav';
  static const String audioReward = 'audio/reward.wav';
  static const String audioRevive = 'audio/revive.wav';
}
