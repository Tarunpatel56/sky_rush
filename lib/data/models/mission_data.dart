/// Types of tracked player missions and milestone achievements.
enum MissionType {
  collectCoins,
  playGames,
  totalScore,
  bestScore,
  unlockBird,
  playMinutes,
}

/// Static mission or achievement reward definition.
class MissionDefinition {
  const MissionDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.target,
    required this.rewardCoins,
    required this.type,
    this.isAchievement = false,
  });

  final String id;
  final String title;
  final String description;
  final int target;
  final int rewardCoins;
  final MissionType type;
  final bool isAchievement;
}

/// Runtime mission state combining definition + persisted progress.
class MissionStateItem {
  const MissionStateItem({
    required this.definition,
    required this.progress,
    required this.claimed,
  });

  final MissionDefinition definition;
  final int progress;
  final bool claimed;

  int get clampedProgress => progress.clamp(0, definition.target);
  bool get isCompleted => progress >= definition.target;
  bool get isClaimable => isCompleted && !claimed;
  double get ratio =>
      definition.target <= 0 ? 1.0 : (clampedProgress / definition.target);
}

/// Configurable Sky Rush missions & achievements catalog balanced for unlocking
/// all 20 birds through skill & progression.
class MissionCatalog {
  MissionCatalog._();

  static const List<MissionDefinition> allMissions = [
    // Core Repeatable-Style Progression Missions
    MissionDefinition(
      id: 'mission_coins_50',
      title: 'Coin Gatherer',
      description: 'Collect 50 coins across your flights',
      target: 50,
      rewardCoins: 60,
      type: MissionType.collectCoins,
    ),
    MissionDefinition(
      id: 'mission_coins_100',
      title: 'Sky Treasure Hunter',
      description: 'Collect 100 coins across your flights',
      target: 100,
      rewardCoins: 200,
      type: MissionType.collectCoins,
    ),
    MissionDefinition(
      id: 'mission_play_3',
      title: 'Frequent Flyer',
      description: 'Complete 3 flights in Sky Rush',
      target: 3,
      rewardCoins: 100,
      type: MissionType.playGames,
    ),
    MissionDefinition(
      id: 'mission_score_100',
      title: 'Century Soarer',
      description: 'Accumulate 100 total obstacle points',
      target: 100,
      rewardCoins: 300,
      type: MissionType.totalScore,
    ),
    MissionDefinition(
      id: 'mission_score_200',
      title: 'Sky Legend',
      description: 'Accumulate 200 total obstacle points',
      target: 200,
      rewardCoins: 500,
      type: MissionType.totalScore,
    ),
    MissionDefinition(
      id: 'mission_unlock_bird',
      title: 'Fashion Flyer',
      description: 'Unlock your first bird skin in the Bird Shop',
      target: 1,
      rewardCoins: 250,
      type: MissionType.unlockBird,
    ),
    MissionDefinition(
      id: 'mission_play_10m',
      title: 'Wing Endurance',
      description: 'Play actively for 10 minutes (600 seconds)',
      target: 10,
      rewardCoins: 400,
      type: MissionType.playMinutes,
    ),

    // Milestone Achievements
    MissionDefinition(
      id: 'ach_score_25_best',
      title: 'Cloud Breaker',
      description: 'Reach a best score of 25 in a single flight',
      target: 25,
      rewardCoins: 500,
      type: MissionType.bestScore,
      isAchievement: true,
    ),
    MissionDefinition(
      id: 'ach_score_50_best',
      title: 'Storm Chaser',
      description: 'Reach a best score of 50 in a single flight',
      target: 50,
      rewardCoins: 1500,
      type: MissionType.bestScore,
      isAchievement: true,
    ),
    MissionDefinition(
      id: 'ach_score_100_best',
      title: 'Sky Monarch',
      description: 'Reach a best score of 100 in a single flight',
      target: 100,
      rewardCoins: 4000,
      type: MissionType.bestScore,
      isAchievement: true,
    ),
    MissionDefinition(
      id: 'ach_coins_500',
      title: 'Golden Nest',
      description: 'Collect 500 total coins in flight',
      target: 500,
      rewardCoins: 600,
      type: MissionType.collectCoins,
      isAchievement: true,
    ),
    MissionDefinition(
      id: 'ach_coins_2500',
      title: 'Sky Vault',
      description: 'Collect 2,500 total coins in flight',
      target: 2500,
      rewardCoins: 2500,
      type: MissionType.collectCoins,
      isAchievement: true,
    ),
    MissionDefinition(
      id: 'ach_play_25',
      title: 'Ace Pilot',
      description: 'Complete 25 flights in Sky Rush',
      target: 25,
      rewardCoins: 800,
      type: MissionType.playGames,
      isAchievement: true,
    ),
    MissionDefinition(
      id: 'ach_birds_5',
      title: 'Flock Builder',
      description: 'Unlock 5 unique birds in the Bird Shop',
      target: 5,
      rewardCoins: 1500,
      type: MissionType.unlockBird,
      isAchievement: true,
    ),
    MissionDefinition(
      id: 'ach_birds_10',
      title: 'Grand Aviary',
      description: 'Unlock 10 unique birds in the Bird Shop',
      target: 10,
      rewardCoins: 5000,
      type: MissionType.unlockBird,
      isAchievement: true,
    ),
  ];
}
