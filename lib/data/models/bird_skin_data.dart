import 'package:flutter/material.dart';

/// Rarity categories displayed in the Bird Shop and skin preview cards.
enum SkinRarity {
  common('COMMON', Color(0xFF5D7B9D)),
  rare('RARE', Color(0xFF2896F0)),
  epic('EPIC', Color(0xFF8C54FF)),
  legendary('LEGENDARY', Color(0xFFFF8F1F));

  const SkinRarity(this.label, this.color);
  final String label;
  final Color color;
}

/// Trail & animation signature rendered behind each bird skin during flight.
enum BirdTrailStyle {
  airPuff,
  crimsonFeather,
  cobaltSpark,
  goldShimmer,
  neonPulse,
  fireEmber,
  iceCrystal,
  robotJet,
  rainbowPrism,
  shadowWisp,
  galaxyDust,
  dragonFlame,
  lightningArc,
  diamondGleam,
  crystalShard,
  piratePowder,
  ninjaSmoke,
  cyberPulse,
  lavaMagma,
  phoenixBlaze,
}

/// Configurable skin prices keyed by skin ID so balance adjustments require
/// changing only this map.
class BirdSkinEconomyConfig {
  BirdSkinEconomyConfig._();

  static const Map<String, int> skinPrices = {
    'classic': 0,
    'red': 1000,
    'blue': 1500,
    'golden': 3000,
    'neon': 4000,
    'fire': 5000,
    'ice': 6000,
    'robot': 8000,
    'rainbow': 10000,
    'shadow': 12000,
    'galaxy': 15000,
    'dragon': 20000,
    'lightning': 25000,
    'diamond': 30000,
    'crystal': 35000,
    'pirate': 40000,
    'ninja': 45000,
    'cyberpunk': 50000,
    'lava': 60000,
    'phoenix': 100000,
  };

  static int priceFor(String skinId, {int fallback = 1000}) =>
      skinPrices[skinId] ?? fallback;
}

/// Immutable definition for an unlockable Sky Rush bird skin.
class BirdSkinData {
  const BirdSkinData({
    required this.id,
    required this.name,
    required this.tagline,
    required this.rarity,
    required this.price,
    required this.accentColor,
    required this.secondaryColor,
    required this.trailStyle,
    this.wingBeatMultiplier = 1.0,
    this.hasLegendAura = false,
  });

  final String id;
  final String name;
  final String tagline;
  final SkinRarity rarity;
  final int price;
  final Color accentColor;
  final Color secondaryColor;
  final BirdTrailStyle trailStyle;
  final double wingBeatMultiplier;
  final bool hasLegendAura;

  bool get isFree => price <= 0;

  // Flame-relative image paths (assets/images/ prefix added by Flame)
  String get flameUp => 'skins/${id}_up.png';
  String get flameMid => 'skins/${id}_mid.png';
  String get flameDown => 'skins/${id}_down.png';
  String get flameHit => 'skins/${id}_hit.png';

  // Flutter Image.asset paths
  String get fullUp => 'assets/images/skins/${id}_up.png';
  String get fullMid => 'assets/images/skins/${id}_mid.png';
  String get fullDown => 'assets/images/skins/${id}_down.png';
  String get fullHit => 'assets/images/skins/${id}_hit.png';
}

/// Centralized catalog of all 20 Sky Rush bird skins.
class BirdSkinCatalog {
  BirdSkinCatalog._();

  static const String defaultSkinId = 'classic';

  static final List<BirdSkinData> allSkins = [
    BirdSkinData(
      id: 'classic',
      name: 'Classic Bird',
      tagline: 'Sunny golden flyer with sky-blue tail',
      rarity: SkinRarity.common,
      price: BirdSkinEconomyConfig.priceFor('classic'),
      accentColor: const Color(0xFFFFB228),
      secondaryColor: const Color(0xFF30B6F4),
      trailStyle: BirdTrailStyle.airPuff,
    ),
    BirdSkinData(
      id: 'red',
      name: 'Red Bird',
      tagline: 'Crimson cardinal with bold crest & mask',
      rarity: SkinRarity.common,
      price: BirdSkinEconomyConfig.priceFor('red'),
      accentColor: const Color(0xFFE42C38),
      secondaryColor: const Color(0xFFFF8282),
      trailStyle: BirdTrailStyle.crimsonFeather,
    ),
    BirdSkinData(
      id: 'blue',
      name: 'Blue Bird',
      tagline: 'Swift cobalt bluejay with crisp white bars',
      rarity: SkinRarity.common,
      price: BirdSkinEconomyConfig.priceFor('blue'),
      accentColor: const Color(0xFF2488EC),
      secondaryColor: const Color(0xFF82C8FF),
      trailStyle: BirdTrailStyle.cobaltSpark,
      wingBeatMultiplier: 1.06,
    ),
    BirdSkinData(
      id: 'golden',
      name: 'Golden Bird',
      tagline: 'Royal 24k crowned monarch of the clouds',
      rarity: SkinRarity.rare,
      price: BirdSkinEconomyConfig.priceFor('golden'),
      accentColor: const Color(0xFFFFCA28),
      secondaryColor: const Color(0xFFFFF29C),
      trailStyle: BirdTrailStyle.goldShimmer,
    ),
    BirdSkinData(
      id: 'neon',
      name: 'Neon Bird',
      tagline: 'Cyber glider with glowing cyan & magenta visor',
      rarity: SkinRarity.rare,
      price: BirdSkinEconomyConfig.priceFor('neon'),
      accentColor: const Color(0xFF00F5E6),
      secondaryColor: const Color(0xFFFF3AD6),
      trailStyle: BirdTrailStyle.neonPulse,
      wingBeatMultiplier: 1.12,
    ),
    BirdSkinData(
      id: 'fire',
      name: 'Fire Bird',
      tagline: 'Blazing phoenixkin leaving glowing embers',
      rarity: SkinRarity.rare,
      price: BirdSkinEconomyConfig.priceFor('fire'),
      accentColor: const Color(0xFFFF5722),
      secondaryColor: const Color(0xFFFFC107),
      trailStyle: BirdTrailStyle.fireEmber,
      wingBeatMultiplier: 1.08,
    ),
    BirdSkinData(
      id: 'ice',
      name: 'Ice Bird',
      tagline: 'Crystalline frost crown & snowflake trail',
      rarity: SkinRarity.rare,
      price: BirdSkinEconomyConfig.priceFor('ice'),
      accentColor: const Color(0xFF76D6FF),
      secondaryColor: const Color(0xFFE4F8FF),
      trailStyle: BirdTrailStyle.iceCrystal,
      wingBeatMultiplier: 0.96,
    ),
    BirdSkinData(
      id: 'robot',
      name: 'Robot Bird',
      tagline: 'Armored mecha flyer with LED visor & thruster',
      rarity: SkinRarity.epic,
      price: BirdSkinEconomyConfig.priceFor('robot'),
      accentColor: const Color(0xFF8DA2B8),
      secondaryColor: const Color(0xFF4AF6D6),
      trailStyle: BirdTrailStyle.robotJet,
    ),
    BirdSkinData(
      id: 'rainbow',
      name: 'Rainbow Bird',
      tagline: 'Prismatic sky spirit with rainbow burst',
      rarity: SkinRarity.epic,
      price: BirdSkinEconomyConfig.priceFor('rainbow'),
      accentColor: const Color(0xFFFF7EB6),
      secondaryColor: const Color(0xFF70D6FF),
      trailStyle: BirdTrailStyle.rainbowPrism,
      wingBeatMultiplier: 1.10,
    ),
    BirdSkinData(
      id: 'shadow',
      name: 'Shadow Bird',
      tagline: 'Phantom nightwing with mystic violet aura',
      rarity: SkinRarity.epic,
      price: BirdSkinEconomyConfig.priceFor('shadow'),
      accentColor: const Color(0xFF7A42F4),
      secondaryColor: const Color(0xFFC06CFF),
      trailStyle: BirdTrailStyle.shadowWisp,
      wingBeatMultiplier: 0.94,
    ),
    BirdSkinData(
      id: 'galaxy',
      name: 'Galaxy Bird',
      tagline: 'Cosmic stardust voyager with orbiting halo ring',
      rarity: SkinRarity.epic,
      price: BirdSkinEconomyConfig.priceFor('galaxy'),
      accentColor: const Color(0xFF5C36B2),
      secondaryColor: const Color(0xFF76EAFF),
      trailStyle: BirdTrailStyle.galaxyDust,
      wingBeatMultiplier: 0.95,
      hasLegendAura: true,
    ),
    BirdSkinData(
      id: 'dragon',
      name: 'Dragon Bird',
      tagline: 'Horned emerald wyrm with crimson battle wings',
      rarity: SkinRarity.epic,
      price: BirdSkinEconomyConfig.priceFor('dragon'),
      accentColor: const Color(0xFF229C56),
      secondaryColor: const Color(0xFFC62A34),
      trailStyle: BirdTrailStyle.dragonFlame,
      wingBeatMultiplier: 0.88,
    ),
    BirdSkinData(
      id: 'lightning',
      name: 'Lightning Bird',
      tagline: 'Turbocharged storm flyer crackling with bolts',
      rarity: SkinRarity.epic,
      price: BirdSkinEconomyConfig.priceFor('lightning'),
      accentColor: const Color(0xFFFFD422),
      secondaryColor: const Color(0xFF00ECFF),
      trailStyle: BirdTrailStyle.lightningArc,
      wingBeatMultiplier: 1.28,
      hasLegendAura: true,
    ),
    BirdSkinData(
      id: 'diamond',
      name: 'Diamond Bird',
      tagline: 'Faceted celestial gem glistening at every flap',
      rarity: SkinRarity.legendary,
      price: BirdSkinEconomyConfig.priceFor('diamond'),
      accentColor: const Color(0xFF82D9FF),
      secondaryColor: const Color(0xFFFFFFFF),
      trailStyle: BirdTrailStyle.diamondGleam,
      wingBeatMultiplier: 1.05,
      hasLegendAura: true,
    ),
    BirdSkinData(
      id: 'crystal',
      name: 'Crystal Bird',
      tagline: 'Amethyst & aqua quartz guardian of high skies',
      rarity: SkinRarity.legendary,
      price: BirdSkinEconomyConfig.priceFor('crystal'),
      accentColor: const Color(0xFFA448E8),
      secondaryColor: const Color(0xFF72EEF6),
      trailStyle: BirdTrailStyle.crystalShard,
      hasLegendAura: true,
    ),
    BirdSkinData(
      id: 'pirate',
      name: 'Pirate Bird',
      tagline: 'Sky buccaneer in skull hat, eyepatch & gold hoop',
      rarity: SkinRarity.legendary,
      price: BirdSkinEconomyConfig.priceFor('pirate'),
      accentColor: const Color(0xFFA86C42),
      secondaryColor: const Color(0xFFD62E36),
      trailStyle: BirdTrailStyle.piratePowder,
      wingBeatMultiplier: 0.96,
    ),
    BirdSkinData(
      id: 'ninja',
      name: 'Ninja Bird',
      tagline: 'Stealth shinobi with scarlet sash & shuriken wing',
      rarity: SkinRarity.legendary,
      price: BirdSkinEconomyConfig.priceFor('ninja'),
      accentColor: const Color(0xFF2E344A),
      secondaryColor: const Color(0xFFE02C3A),
      trailStyle: BirdTrailStyle.ninjaSmoke,
      wingBeatMultiplier: 1.22,
    ),
    BirdSkinData(
      id: 'cyberpunk',
      name: 'Cyberpunk Bird',
      tagline: 'Overclocked chrome racer with dual plasma pods',
      rarity: SkinRarity.legendary,
      price: BirdSkinEconomyConfig.priceFor('cyberpunk'),
      accentColor: const Color(0xFF302454),
      secondaryColor: const Color(0xFFFF2AA8),
      trailStyle: BirdTrailStyle.cyberPulse,
      wingBeatMultiplier: 1.18,
      hasLegendAura: true,
    ),
    BirdSkinData(
      id: 'lava',
      name: 'Lava Bird',
      tagline: 'Obsidian titan cracked with blazing molten veins',
      rarity: SkinRarity.legendary,
      price: BirdSkinEconomyConfig.priceFor('lava'),
      accentColor: const Color(0xFF362222),
      secondaryColor: const Color(0xFFFF8C1A),
      trailStyle: BirdTrailStyle.lavaMagma,
      wingBeatMultiplier: 0.90,
      hasLegendAura: true,
    ),
    BirdSkinData(
      id: 'phoenix',
      name: 'Legendary Phoenix',
      tagline: 'Immortal sunfire sovereign of endless skies',
      rarity: SkinRarity.legendary,
      price: BirdSkinEconomyConfig.priceFor('phoenix'),
      accentColor: const Color(0xFFEC2E24),
      secondaryColor: const Color(0xFFFFD630),
      trailStyle: BirdTrailStyle.phoenixBlaze,
      wingBeatMultiplier: 1.25,
      hasLegendAura: true,
    ),
  ];

  static BirdSkinData byId(String id) {
    for (final skin in allSkins) {
      if (skin.id == id) return skin;
    }
    return allSkins.first;
  }
}
