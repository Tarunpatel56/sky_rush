import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:sky_rush/services/ad_service.dart';

/// Safe, self-contained AdMob banner container for Main Menu & Shop screens only.
///
/// Automatically waits for single MobileAds initialization, hides/disposes cleanly
/// when Remove Ads is owned or offline, and never overlaps interactive buttons.
class SkyBannerAdWidget extends StatefulWidget {
  const SkyBannerAdWidget({
    super.key,
    this.placement = AdBannerPlacement.homeMenu,
  });

  final AdBannerPlacement placement;

  @override
  State<SkyBannerAdWidget> createState() => _SkyBannerAdWidgetState();
}

class _SkyBannerAdWidgetState extends State<SkyBannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _isLoading = false;
  bool _isRouteCurrent = true;
  Worker? _sdkWorker;
  Worker? _removeAdsWorker;

  AdService? _resolveAdService() {
    if (Get.isRegistered<AdService>()) return Get.find<AdService>();
    return null;
  }

  @override
  void initState() {
    super.initState();
    final ads = _resolveAdService();
    if (ads == null) return;

    _sdkWorker = ever<bool>(ads.isSdkReady, (ready) {
      if (ready && mounted && _isRouteCurrent) {
        _maybeLoadBanner();
      }
    });
    _removeAdsWorker = ever<bool>(ads.adsRemoved, (removed) {
      if (removed) {
        _disposeBanner(notify: true);
      } else if (mounted && _isRouteCurrent) {
        _maybeLoadBanner();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current != _isRouteCurrent) {
      _isRouteCurrent = current;
      if (!_isRouteCurrent) {
        // Release hidden Android WebView banner while covered by GameplayScreen so
        // auto-refreshes and Chromium rendering never steal CPU/GPU frames.
        _disposeBanner(notify: false);
      } else {
        _maybeLoadBanner();
      }
    } else if (_isRouteCurrent) {
      _maybeLoadBanner();
    }
  }

  void _disposeBanner({bool notify = true}) {
    _bannerAd?.dispose();
    _bannerAd = null;
    if (notify && mounted && _isLoaded) {
      setState(() => _isLoaded = false);
    } else {
      _isLoaded = false;
    }
    _isLoading = false;
  }

  void _maybeLoadBanner() {
    if (!_isRouteCurrent) return;
    final ads = _resolveAdService();
    if (ads == null || _isLoading || _isLoaded) return;
    if (!ads.canShowBannerFor(widget.placement)) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    _isLoading = true;
    final banner = BannerAd(
      adUnitId: AdConfig.bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          _isLoading = false;
          if (!mounted || !_isRouteCurrent || ads.adsRemoved.value) {
            ad.dispose();
            return;
          }
          debugPrint('AdMob BannerAd loaded (${AdConfig.bannerAdUnitId})');
          setState(() => _isLoaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          _isLoading = false;
          ad.dispose();
          debugPrint('AdMob BannerAd load failed: $error');
          if (mounted) {
            setState(() {
              _bannerAd = null;
              _isLoaded = false;
            });
          }
        },
      ),
    );
    _bannerAd = banner;
    banner.load();
  }

  @override
  void dispose() {
    _sdkWorker?.dispose();
    _removeAdsWorker?.dispose();
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ads = _resolveAdService();
    if (ads == null) {
      return const SizedBox.shrink();
    }

    return Obx(() {
      if (ads.adsRemoved.value || !_isLoaded || _bannerAd == null) {
        return const SizedBox.shrink();
      }
      return SafeArea(
        top: false,
        child: Container(
          color: const Color(0x22000000),
          width: double.infinity,
          height: _bannerAd!.size.height.toDouble(),
          alignment: Alignment.center,
          child: SizedBox(
            width: _bannerAd!.size.width.toDouble(),
            height: _bannerAd!.size.height.toDouble(),
            child: AdWidget(ad: _bannerAd!),
          ),
        ),
      );
    });
  }
}
