import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:sky_rush/data/models/coin_package_data.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/services/purchase_service.dart';
import 'package:sky_rush/services/transaction_manager.dart';

/// GetX controller managing real-money Google Play Billing products, live prices,
/// purchase status transitions, verified delivery, and Remove Ads restoration.
class PurchaseController extends GetxController {
  PurchaseController({
    required TransactionManager transactionManager,
    required CoinManager coinManager,
    required AdManager adManager,
    required AudioManager audioManager,
    PurchaseVerifier? verifier,
    IapBackend? backend,
    PurchaseService? purchaseService,
  })  : _tx = transactionManager,
        _coins = coinManager,
        _ads = adManager,
        _audio = audioManager,
        _service = purchaseService ??
            PurchaseService(
              backend: backend,
              verifier: verifier,
            );

  final TransactionManager _tx;
  final CoinManager _coins;
  final AdManager _ads;
  final AudioManager _audio;
  final PurchaseService _service;

  final RxBool storeAvailable = false.obs;
  final RxBool isLoadingProducts = false.obs;
  final RxBool isPurchasePending = false.obs;
  final RxString activePurchasingProductId = ''.obs;
  final RxSet<String> pendingProductIds = <String>{}.obs;
  final RxSet<String> notFoundProductIds = <String>{}.obs;
  final RxMap<String, String> productErrors = <String, String>{}.obs;
  final RxString lastPurchasedProductId = ''.obs;
  final RxString storeQueryError = ''.obs;
  final RxString billingUnavailableReason = ''.obs;
  final RxString lastStatusMessage = ''.obs;
  final RxBool lastPurchaseWasError = false.obs;
  final RxMap<String, StoreProductItem> storeProducts =
      <String, StoreProductItem>{}.obs;

  StreamSubscription<List<StorePurchaseUpdate>>? _purchaseSub;
  Future<void>? _refreshInFlight;
  bool _initialized = false;
  bool _didStartupRestore = false;

  bool get hasAnyProductsLoaded => storeProducts.isNotEmpty;

  Future<void> initialize() async {
    if (!_initialized) {
      _initialized = true;
      try {
        _purchaseSub = _service.purchaseStream.listen(
          _handlePurchaseUpdates,
          onError: (Object err) {
            debugPrint('IAP stream error: $err');
          },
        );
      } catch (e) {
        debugPrint('IAP purchaseStream unavailable: $e');
      }
    }
    await refreshStoreProducts();
  }

  /// Ensures products are queried if the shop opens while store items are incomplete.
  Future<void> ensureProductsLoaded() async {
    if (isLoadingProducts.value) return;
    if (storeAvailable.value &&
        storeProducts.length == ShopCatalog.allProductIds.length) {
      return;
    }
    await refreshStoreProducts();
  }

  Future<void> refreshStoreProducts() {
    return _refreshInFlight ??= _runRefreshStoreProducts();
  }

  Future<void> _runRefreshStoreProducts() async {
    isLoadingProducts.value = true;
    storeQueryError.value = '';
    try {
      final avail = await _service.checkAvailability();
      storeAvailable.value = avail.available;
      if (!avail.available) {
        storeProducts.clear();
        notFoundProductIds.assignAll(ShopCatalog.allProductIds);
        final reason = avail.reason ??
            'Google Play Billing is unavailable on this device.';
        billingUnavailableReason.value = reason;
        lastStatusMessage.value = reason;
        lastPurchaseWasError.value = true;
        return;
      }

      billingUnavailableReason.value = '';
      final output = await _service.queryProducts(ShopCatalog.allProductIds);
      final map = <String, StoreProductItem>{};
      for (final p in output.products) {
        map[p.id] = p;
        productErrors.remove(p.id);
      }
      storeProducts.assignAll(map);
      notFoundProductIds.assignAll(output.notFoundIds);

      if (output.errorMessage != null && output.errorMessage!.isNotEmpty) {
        storeQueryError.value = output.errorMessage!;
        lastStatusMessage.value = output.errorMessage!;
        lastPurchaseWasError.value = true;
      } else if (output.notFoundIds.isNotEmpty) {
        final missingList = output.notFoundIds.join(', ');
        lastStatusMessage.value = output.products.isEmpty
            ? 'No active Play products returned (not found: $missingList). Upload an AAB to Play Internal Testing and activate these product IDs.'
            : 'Some products are not active in Play Console yet ($missingList).';
        lastPurchaseWasError.value = output.products.isEmpty;
      } else {
        lastStatusMessage.value = '';
        lastPurchaseWasError.value = false;
      }

      // Silently restore owned non-consumables once per session after fresh install.
      if (!_didStartupRestore && !_ads.adsRemoved.value) {
        _didStartupRestore = true;
        unawaited(_restoreOnStartupQuietly());
      }
    } catch (e) {
      storeAvailable.value = false;
      final reason = 'Failed to connect to Google Play Billing: $e';
      storeQueryError.value = reason;
      billingUnavailableReason.value = reason;
      lastStatusMessage.value = reason;
      lastPurchaseWasError.value = true;
    } finally {
      isLoadingProducts.value = false;
      _refreshInFlight = null;
    }
  }

  Future<void> _restoreOnStartupQuietly() async {
    try {
      await _service.restorePurchases();
    } catch (e) {
      debugPrint('Background purchase restore skipped: $e');
    }
  }

  /// Returns exact localized price fetched from Google Play, or null if unavailable.
  String? localizedPriceFor(String productId) => storeProducts[productId]?.price;

  /// Returns localized Google Play title if fetched, otherwise null.
  String? storeTitleFor(String productId) => storeProducts[productId]?.title;

  bool isProductReady(String productId) =>
      storeAvailable.value && storeProducts.containsKey(productId);

  /// Computes the explicit UI state for any catalog product (never `STORE N/A`).
  StoreProductUiState stateForProduct(
    String productId, {
    required bool isConsumable,
  }) {
    if (!isConsumable && _ads.adsRemoved.value) {
      return StoreProductUiState.purchased;
    }
    if (pendingProductIds.contains(productId)) {
      return StoreProductUiState.pending;
    }
    if (activePurchasingProductId.value == productId) {
      return StoreProductUiState.purchasing;
    }
    if (isLoadingProducts.value && !storeProducts.containsKey(productId)) {
      return StoreProductUiState.loading;
    }
    if (productErrors.containsKey(productId)) {
      return StoreProductUiState.error;
    }
    if (storeAvailable.value && storeProducts.containsKey(productId)) {
      return StoreProductUiState.available;
    }
    if (storeQueryError.value.isNotEmpty) {
      return StoreProductUiState.error;
    }
    return StoreProductUiState.unavailable;
  }

  /// Human-readable reason for a specific unavailable or errored product.
  String? reasonForProduct(String productId) {
    final skuErr = productErrors[productId];
    if (skuErr != null && skuErr.isNotEmpty) return skuErr;
    if (storeQueryError.value.isNotEmpty) return storeQueryError.value;
    if (!storeAvailable.value && billingUnavailableReason.value.isNotEmpty) {
      return billingUnavailableReason.value;
    }
    if (notFoundProductIds.contains(productId)) {
      return 'Product "$productId" not found or inactive in Google Play Console.';
    }
    return null;
  }

  Future<bool> purchaseCoinPackage(CoinPackageData package) async {
    return _startPurchase(package.productId, isConsumable: true);
  }

  Future<bool> purchaseRemoveAds() async {
    if (_ads.adsRemoved.value) {
      lastStatusMessage.value = 'Remove Ads is already purchased and active!';
      lastPurchaseWasError.value = false;
      return false;
    }
    return _startPurchase(ShopCatalog.removeAdsProductId, isConsumable: false);
  }

  Future<bool> _startPurchase(
    String productId, {
    required bool isConsumable,
  }) async {
    if (!storeAvailable.value) {
      final reason = billingUnavailableReason.value.isNotEmpty
          ? billingUnavailableReason.value
          : 'Google Play Billing is unavailable on this device.';
      lastStatusMessage.value = reason;
      lastPurchaseWasError.value = true;
      return false;
    }

    final product = storeProducts[productId];
    if (product == null) {
      final reason = storeQueryError.value.isNotEmpty
          ? storeQueryError.value
          : 'Product "$productId" is not active in Google Play Console yet.';
      lastStatusMessage.value = reason;
      lastPurchaseWasError.value = true;
      return false;
    }

    if (pendingProductIds.contains(productId)) {
      lastStatusMessage.value =
          'A Google Play payment for "$productId" is already pending.';
      lastPurchaseWasError.value = false;
      return false;
    }

    if (activePurchasingProductId.value.isNotEmpty) {
      return false;
    }

    productErrors.remove(productId);
    activePurchasingProductId.value = productId;
    isPurchasePending.value = true;
    lastStatusMessage.value = '';
    lastPurchaseWasError.value = false;

    try {
      final launched = await _service.startPurchase(
        product,
        isConsumable: isConsumable,
      );
      if (!launched) {
        isPurchasePending.value = pendingProductIds.isNotEmpty;
        activePurchasingProductId.value = '';
        const msg = 'Google Play checkout could not be started.';
        productErrors[productId] = msg;
        lastStatusMessage.value = msg;
        lastPurchaseWasError.value = true;
      }
      return launched;
    } on PlatformException catch (e) {
      isPurchasePending.value = pendingProductIds.isNotEmpty;
      activePurchasingProductId.value = '';
      final msg = 'Checkout error (${e.code}): ${e.message ?? 'Unknown error'}';
      productErrors[productId] = msg;
      lastStatusMessage.value = msg;
      lastPurchaseWasError.value = true;
      return false;
    } catch (e) {
      isPurchasePending.value = pendingProductIds.isNotEmpty;
      activePurchasingProductId.value = '';
      final msg = 'Checkout failed: $e';
      productErrors[productId] = msg;
      lastStatusMessage.value = msg;
      lastPurchaseWasError.value = true;
      return false;
    }
  }

  Future<void> restorePurchases() async {
    if (!storeAvailable.value) {
      await refreshStoreProducts();
      if (!storeAvailable.value) {
        lastStatusMessage.value = billingUnavailableReason.value.isNotEmpty
            ? billingUnavailableReason.value
            : 'Store unavailable for restore.';
        lastPurchaseWasError.value = true;
        return;
      }
    }
    isPurchasePending.value = true;
    lastStatusMessage.value = 'Checking Google Play for owned items...';
    lastPurchaseWasError.value = false;
    try {
      await _service.restorePurchases();
      if (lastStatusMessage.value == 'Checking Google Play for owned items...') {
        lastStatusMessage.value = _ads.adsRemoved.value
            ? 'Remove Ads entitlement is active.'
            : 'Restore check complete. No unredeemed Google Play purchases found.';
      }
    } catch (e) {
      lastStatusMessage.value = 'Failed to restore purchases: $e';
      lastPurchaseWasError.value = true;
    } finally {
      isPurchasePending.value = pendingProductIds.isNotEmpty;
    }
  }

  Future<void> _handlePurchaseUpdates(List<StorePurchaseUpdate> updates) async {
    for (final update in updates) {
      switch (update.status) {
        case PurchaseStatus.pending:
          pendingProductIds.add(update.productId);
          productErrors.remove(update.productId);
          if (activePurchasingProductId.value == update.productId) {
            activePurchasingProductId.value = '';
          }
          isPurchasePending.value = true;
          lastStatusMessage.value =
              'Payment pending confirmation from Google Play. Items unlock automatically once settled.';
          lastPurchaseWasError.value = false;
          break;

        case PurchaseStatus.canceled:
          pendingProductIds.remove(update.productId);
          productErrors.remove(update.productId);
          if (activePurchasingProductId.value == update.productId ||
              updates.length == 1) {
            activePurchasingProductId.value = '';
          }
          isPurchasePending.value = pendingProductIds.isNotEmpty;
          lastStatusMessage.value = 'Purchase cancelled. No charges applied.';
          lastPurchaseWasError.value = false;
          if (update.pendingCompletePurchase) {
            await _service.completePurchase(update);
          }
          break;

        case PurchaseStatus.error:
          pendingProductIds.remove(update.productId);
          if (activePurchasingProductId.value == update.productId ||
              updates.length == 1) {
            activePurchasingProductId.value = '';
          }
          isPurchasePending.value = pendingProductIds.isNotEmpty;
          final msg = update.errorMessage?.isNotEmpty == true
              ? (update.errorCode?.isNotEmpty == true
                  ? '${update.errorMessage} (${update.errorCode})'
                  : update.errorMessage!)
              : 'Payment failed. No charges applied.';
          if (update.productId.isNotEmpty) {
            productErrors[update.productId] = msg;
          }
          lastStatusMessage.value = 'Payment error: $msg';
          lastPurchaseWasError.value = true;
          if (update.pendingCompletePurchase) {
            await _service.completePurchase(update);
          }
          break;

        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _processVerifiedDelivery(update);
          break;
      }
    }
  }

  Future<void> _processVerifiedDelivery(StorePurchaseUpdate update) async {
    try {
      final verified = await _service.verifyPurchase(update);

      if (!verified) {
        const msg = 'Purchase verification failed.';
        if (update.productId.isNotEmpty) {
          productErrors[update.productId] = msg;
        }
        lastStatusMessage.value = msg;
        lastPurchaseWasError.value = true;
        return;
      }

      if (update.productId == ShopCatalog.removeAdsProductId) {
        final alreadyOwnedBefore = _tx.isIapAlreadyProcessed(update.purchaseId) &&
            _ads.adsRemoved.value;
        if (!_tx.isIapAlreadyProcessed(update.purchaseId) ||
            !_ads.adsRemoved.value) {
          await _tx.markIapProcessed(update.purchaseId);
          await _ads.setRemoveAdsOwned(true);
          if (update.status == PurchaseStatus.purchased && !alreadyOwnedBefore) {
            await _audio.playPurchase();
          }
          lastPurchasedProductId.value = update.productId;
          lastStatusMessage.value = update.status == PurchaseStatus.restored
              ? 'Remove Ads restored! Banners & interstitials disabled.'
              : 'Purchased Remove Ads! Banners & interstitials disabled.';
          lastPurchaseWasError.value = false;
        }
      } else {
        final pkg = ShopCatalog.findCoinPackage(update.productId);
        if (pkg != null) {
          final txRes = await _coins.grantVerifiedPaidCoins(
            amount: pkg.coins,
            purchaseId: update.purchaseId,
            productId: pkg.productId,
          );
          if (txRes.success) {
            lastPurchasedProductId.value = pkg.productId;
            lastStatusMessage.value =
                'Purchased ${pkg.coins} Coins! Added to your wallet.';
            lastPurchaseWasError.value = false;
          } else if (txRes.wasDuplicate) {
            lastStatusMessage.value = 'Purchase already credited.';
            lastPurchaseWasError.value = false;
          }
        }
      }

      productErrors.remove(update.productId);
      if (update.pendingCompletePurchase) {
        await _service.completePurchase(update);
      }
    } finally {
      pendingProductIds.remove(update.productId);
      if (activePurchasingProductId.value == update.productId) {
        activePurchasingProductId.value = '';
      }
      isPurchasePending.value = pendingProductIds.isNotEmpty;
    }
  }

  @override
  void onClose() {
    _purchaseSub?.cancel();
    _service.dispose();
    super.onClose();
  }
}
