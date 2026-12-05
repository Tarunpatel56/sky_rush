import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:sky_rush/services/transaction_manager.dart';

/// UI lifecycle state for each real-money store product in the Coin Shop.
enum StoreProductUiState {
  loading,
  available,
  purchasing,
  pending,
  purchased,
  unavailable,
  error,
}

/// Connection diagnostic result returned when probing Google Play Billing.
class BillingAvailabilityResult {
  const BillingAvailabilityResult({
    required this.available,
    this.reason,
  });

  final bool available;
  final String? reason;
}

/// Normalized store product metadata retrieved from Google Play Billing.
class StoreProductItem {
  const StoreProductItem({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    this.rawPrice,
    this.currencyCode,
    this.rawDetails,
  });

  final String id;
  final String title;
  final String description;
  final String price;
  final double? rawPrice;
  final String? currencyCode;
  final ProductDetails? rawDetails;
}

class StoreQueryOutput {
  const StoreQueryOutput({
    required this.products,
    required this.notFoundIds,
    this.errorMessage,
    this.errorCode,
  });

  final List<StoreProductItem> products;
  final List<String> notFoundIds;
  final String? errorMessage;
  final String? errorCode;
}

class StorePurchaseUpdate {
  const StorePurchaseUpdate({
    required this.productId,
    required this.purchaseId,
    required this.status,
    required this.verificationData,
    required this.pendingCompletePurchase,
    this.errorMessage,
    this.errorCode,
    this.rawDetails,
  });

  final String productId;
  final String purchaseId;
  final PurchaseStatus status;
  final String verificationData;
  final bool pendingCompletePurchase;
  final String? errorMessage;
  final String? errorCode;
  final PurchaseDetails? rawDetails;
}

/// Pluggable Billing backend wrapping `in_app_purchase` for production & tests.
abstract class IapBackend {
  Stream<List<StorePurchaseUpdate>> get purchaseStream;
  Future<bool> isAvailable();

  Future<BillingAvailabilityResult> checkAvailability() async {
    final available = await isAvailable();
    return BillingAvailabilityResult(
      available: available,
      reason: available
          ? null
          : 'Google Play Billing is unavailable on this device. Sign into Google Play Store and install via Play testing.',
    );
  }

  Future<StoreQueryOutput> queryProducts(Set<String> productIds);
  Future<bool> buyConsumable(StoreProductItem product);
  Future<bool> buyNonConsumable(StoreProductItem product);
  Future<void> completePurchase(StorePurchaseUpdate purchase);
  Future<void> restorePurchases();
  void dispose();
}

/// Live Google Play Billing backend backed by `package:in_app_purchase`.
class GooglePlayIapBackend extends IapBackend {
  GooglePlayIapBackend({InAppPurchase? instance})
      : _iap = instance ?? InAppPurchase.instance;

  final InAppPurchase _iap;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  final StreamController<List<StorePurchaseUpdate>> _controller =
      StreamController<List<StorePurchaseUpdate>>.broadcast();

  bool _listening = false;

  @override
  Stream<List<StorePurchaseUpdate>> get purchaseStream {
    if (!_listening) {
      _listening = true;
      _sub = _iap.purchaseStream.listen(
        (list) {
          _controller.add(
            list
                .map(
                  (d) => StorePurchaseUpdate(
                    productId: d.productID,
                    purchaseId: d.purchaseID ?? '',
                    status: d.status,
                    verificationData:
                        d.verificationData.serverVerificationData.isNotEmpty
                            ? d.verificationData.serverVerificationData
                            : d.verificationData.localVerificationData,
                    pendingCompletePurchase: d.pendingCompletePurchase,
                    errorMessage: d.error?.message,
                    errorCode: d.error?.code,
                    rawDetails: d,
                  ),
                )
                .toList(growable: false),
          );
        },
        onError: (Object err) {
          debugPrint('Google Play purchaseStream error: $err');
        },
      );
    }
    return _controller.stream;
  }

  @override
  Future<bool> isAvailable() async {
    final res = await checkAvailability();
    return res.available;
  }

  @override
  Future<BillingAvailabilityResult> checkAvailability() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const BillingAvailabilityResult(
        available: false,
        reason: 'Google Play Billing is only supported on Android devices.',
      );
    }
    try {
      final ok = await _iap.isAvailable();
      if (ok) {
        return const BillingAvailabilityResult(available: true);
      }
      return const BillingAvailabilityResult(
        available: false,
        reason:
            'Google Play Billing is unavailable. Sign into Play Store and ensure Play Services is updated.',
      );
    } on PlatformException catch (e) {
      return BillingAvailabilityResult(
        available: false,
        reason:
            'Google Play Billing error (${e.code}): ${e.message ?? 'Service unavailable'}',
      );
    } catch (e) {
      return BillingAvailabilityResult(
        available: false,
        reason: 'Unable to reach Google Play Billing: $e',
      );
    }
  }

  @override
  Future<StoreQueryOutput> queryProducts(Set<String> productIds) async {
    try {
      final resp = await _iap.queryProductDetails(productIds);
      final errMsg = resp.error == null
          ? null
          : '${resp.error!.message} (${resp.error!.code})';
      return StoreQueryOutput(
        products: resp.productDetails
            .map(
              (d) => StoreProductItem(
                id: d.id,
                title: d.title,
                description: d.description,
                price: d.price,
                rawPrice: d.rawPrice,
                currencyCode: d.currencyCode,
                rawDetails: d,
              ),
            )
            .toList(growable: false),
        notFoundIds: resp.notFoundIDs,
        errorMessage: errMsg,
        errorCode: resp.error?.code,
      );
    } on PlatformException catch (e) {
      return StoreQueryOutput(
        products: const [],
        notFoundIds: productIds.toList(),
        errorMessage:
            'Google Play query failed (${e.code}): ${e.message ?? 'Unknown error'}',
        errorCode: e.code,
      );
    } catch (e) {
      return StoreQueryOutput(
        products: const [],
        notFoundIds: productIds.toList(),
        errorMessage: 'Unable to load Google Play products: $e',
      );
    }
  }

  @override
  Future<bool> buyConsumable(StoreProductItem product) async {
    final raw = product.rawDetails;
    if (raw == null) return false;
    return _iap.buyConsumable(
      purchaseParam: PurchaseParam(productDetails: raw),
      autoConsume: true,
    );
  }

  @override
  Future<bool> buyNonConsumable(StoreProductItem product) async {
    final raw = product.rawDetails;
    if (raw == null) return false;
    return _iap.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: raw),
    );
  }

  @override
  Future<void> completePurchase(StorePurchaseUpdate purchase) async {
    final raw = purchase.rawDetails;
    if (raw != null && purchase.pendingCompletePurchase) {
      await _iap.completePurchase(raw);
    }
  }

  @override
  Future<void> restorePurchases() => _iap.restorePurchases();

  @override
  void dispose() {
    _sub?.cancel();
    _controller.close();
  }
}

/// Low-level Google Play Billing gateway coordinating availability checks,
/// SKU queries, checkout launches, transaction verification, and completion.
class PurchaseService {
  PurchaseService({
    IapBackend? backend,
    PurchaseVerifier? verifier,
  })  : _backend = backend ?? GooglePlayIapBackend(),
        _verifier = verifier ?? const StructuralPurchaseVerifier();

  final IapBackend _backend;
  final PurchaseVerifier _verifier;

  Stream<List<StorePurchaseUpdate>> get purchaseStream =>
      _backend.purchaseStream;

  Future<BillingAvailabilityResult> checkAvailability() =>
      _backend.checkAvailability().timeout(
            const Duration(seconds: 10),
            onTimeout: () => const BillingAvailabilityResult(
              available: false,
              reason:
                  'Timed out connecting to Google Play Billing. Check internet connection & Play Store sign-in.',
            ),
          );

  Future<StoreQueryOutput> queryProducts(Set<String> productIds) =>
      _backend.queryProducts(productIds).timeout(
            const Duration(seconds: 15),
            onTimeout: () => StoreQueryOutput(
              products: const [],
              notFoundIds: productIds.toList(),
              errorMessage:
                  'Timed out loading products from Google Play Store.',
              errorCode: 'timeout',
            ),
          );

  Future<bool> startPurchase(
    StoreProductItem product, {
    required bool isConsumable,
  }) =>
      isConsumable
          ? _backend.buyConsumable(product)
          : _backend.buyNonConsumable(product);

  Future<bool> verifyPurchase(StorePurchaseUpdate update) =>
      _verifier.verifyPurchase(
        PurchaseVerificationRequest(
          productId: update.productId,
          purchaseId: update.purchaseId,
          verificationData: update.verificationData,
        ),
      );

  Future<void> completePurchase(StorePurchaseUpdate update) =>
      _backend.completePurchase(update);

  Future<void> restorePurchases() => _backend.restorePurchases();

  void dispose() => _backend.dispose();
}
