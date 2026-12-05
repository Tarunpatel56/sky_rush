import 'package:sky_rush/controllers/purchase_controller.dart';

export 'package:sky_rush/controllers/purchase_controller.dart'
    show PurchaseController;
export 'package:sky_rush/services/purchase_service.dart'
    show
        BillingAvailabilityResult,
        GooglePlayIapBackend,
        IapBackend,
        PurchaseService,
        StoreProductItem,
        StoreProductUiState,
        StorePurchaseUpdate,
        StoreQueryOutput;

/// Backward-compatible alias delegating Google Play Billing to [PurchaseController].
class IAPManager extends PurchaseController {
  IAPManager({
    required super.transactionManager,
    required super.coinManager,
    required super.adManager,
    required super.audioManager,
    super.verifier,
    super.backend,
    super.purchaseService,
  });
}
