import 'package:flutter/material.dart';

/// Real-money Google Play Billing coin package configuration.
///
/// [suggestedConsolePrice] is strictly for Play Console documentation & tests;
/// runtime UI always renders localized prices fetched directly from Google Play.
class CoinPackageData {
  const CoinPackageData({
    required this.productId,
    required this.title,
    required this.coins,
    required this.suggestedConsolePrice,
    required this.accentColor,
    this.badge,
  });

  final String productId;
  final String title;
  final int coins;
  final String suggestedConsolePrice;
  final Color accentColor;
  final String? badge;
}

/// Google Play Billing product catalog matching Play Console In-app products.
class ShopCatalog {
  ShopCatalog._();

  static const String removeAdsProductId = 'remove_ads';
  static const String removeAdsSuggestedConsolePrice = '₹99';

  static const List<CoinPackageData> coinPackages = [
    CoinPackageData(
      productId: 'coins_500',
      title: 'Basic Pack',
      coins: 500,
      suggestedConsolePrice: '₹29',
      accentColor: Color(0xFF42B5FF),
    ),
    CoinPackageData(
      productId: 'coins_1200',
      title: 'Starter Pack',
      coins: 1200,
      suggestedConsolePrice: '₹59',
      accentColor: Color(0xFF2EE089),
    ),
    CoinPackageData(
      productId: 'coins_3000',
      title: 'Popular Pack',
      coins: 3000,
      suggestedConsolePrice: '₹129',
      accentColor: Color(0xFFFFAA1D),
      badge: 'POPULAR',
    ),
    CoinPackageData(
      productId: 'coins_7000',
      title: 'Premium Pack',
      coins: 7000,
      suggestedConsolePrice: '₹249',
      accentColor: Color(0xFF9C5BFF),
      badge: 'GREAT VALUE',
    ),
    CoinPackageData(
      productId: 'coins_15000',
      title: 'Mega Pack',
      coins: 15000,
      suggestedConsolePrice: '₹499',
      accentColor: Color(0xFFFF5263),
      badge: 'BEST DEAL',
    ),
  ];

  static Set<String> get allProductIds => {
        for (final pkg in coinPackages) pkg.productId,
        removeAdsProductId,
      };

  static CoinPackageData? findCoinPackage(String productId) {
    for (final pkg in coinPackages) {
      if (pkg.productId == productId) return pkg;
    }
    return null;
  }
}
