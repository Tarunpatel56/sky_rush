import 'package:sky_rush/services/ad_service.dart';

export 'package:sky_rush/services/ad_service.dart'
    show AdBackend, AdBannerPlacement, AdConfig, AdService, AdShowResult, GoogleMobileAdsBackend;

/// Backward-compatible alias/controller delegating to the centralized [AdService].
class AdManager extends AdService {
  AdManager({
    required super.storageService,
    required super.analyticsManager,
    super.audioManager,
    super.backend,
    super.clock,
    super.isGameplayActiveChecker,
    super.isPreloadDeferredChecker,
  });
}
