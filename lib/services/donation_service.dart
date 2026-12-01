import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:gymply/services/build_config.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:logger/logger.dart';
import 'package:signals/signals_flutter.dart';

class DonationService {
  // Singleton pattern.
  factory DonationService() {
    return _instance;
  }
  DonationService._internal();
  static final DonationService _instance = DonationService._internal();

  final Logger _logger = Logger();
  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  // Product IDs for App Store and Google Play Console.
  static const String idMonthly = 'support_monthly';
  static const String idYearly = 'support_yearly';

  // Subscription IDs.
  static const Set<String> _kIds = <String>{idMonthly, idYearly};

  // Signals for state management.
  final Signal<bool> sIsAvailable = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsAvailable'),
  );
  final Signal<bool> sIsLoading = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsLoading'),
  );
  final Signal<List<ProductDetails>> sProducts = Signal<List<ProductDetails>>(
    <ProductDetails>[],
    options: const SignalOptions<List<ProductDetails>>(name: 'sProducts'),
  );
  final Signal<bool> sIsSupporter = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsSupporter'),
  );
  // True once the store has authoritatively verified supporter status in this
  // session (Google Play Billing on Android; StoreKit / local init on iOS).
  // Cloud Sync waits for this flag so stale cached `isSupporter` values can
  // never trigger background reconnects for expired supporters.
  final Signal<bool> sIsEntitlementVerified = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsEntitlementVerified'),
  );

  // Initialize the service.
  Future<void> initialize() async {
    sIsSupporter.value = settingsService.isSupporter;

    if (kIsWeb || kIsGithubRelease) {
      sIsAvailable.value = false;
      sIsEntitlementVerified.value = true;
      _logger.i(
        'DonationService: Skipping store IAP initialization '
        '(Web or GitHub Release build).',
      );
      return;
    }

    final Stream<List<PurchaseDetails>> purchaseUpdated = _iap.purchaseStream;
    _subscription = purchaseUpdated.listen(
      _onPurchaseUpdate,
      onDone: () async {
        await _subscription?.cancel();
      },
      onError: (Object error) {
        // Log error.
        _logger.e('DonationService: Purchase stream error: $error');

        // Show toast to user.
        ToastService.showError(
          title: 'Error',
          subtitle: 'Failed to process purchase: $error',
        );
      },
    );
    await _checkAvailability();

    // Restore past purchases silently on Android. On iOS, calling
    // restorePurchases() at launch can trigger an Apple ID sign-in prompt,
    // which violates App Store Review Guidelines; iOS users restore explicitly
    // via the Restore Purchases button.
    if (Platform.isIOS) {
      sIsEntitlementVerified.value = true;
    } else if (sIsAvailable.value) {
      try {
        await _iap.restorePurchases();
      } on Object catch (e) {
        _logger.w(
          'DonationService: Silent Play Billing verification skipped: $e',
        );
      }
    }
  }

  Future<void> _checkAvailability() async {
    if (kIsWeb || kIsGithubRelease) {
      sIsAvailable.value = false;
      return;
    }
    sIsAvailable.value = await _iap.isAvailable();

    // Log success.
    _logger.i('DonationService: IAP Available: ${sIsAvailable.value}');

    if (sIsAvailable.value) {
      await fetchProducts();
    }
  }

  // Restore past purchases explicitly (required by App Store Guidelines).
  Future<void> restorePurchases() async {
    sIsLoading.value = true;
    try {
      await _iap.restorePurchases();
      _logger.i('DonationService: Restored purchases successfully.');
      ToastService.showSuccess(
        title: 'Restoring Purchases',
        subtitle: 'Checking store for past purchases...',
      );
    } on Exception catch (e) {
      _logger.e('DonationService: Error restoring purchases: $e');
      ToastService.showError(
        title: 'Error',
        subtitle: 'Failed to restore purchases: $e',
      );
    } finally {
      sIsLoading.value = false;
    }
  }

  // Fetch product details from App Store / Google Play.
  Future<void> fetchProducts() async {
    sIsLoading.value = true;
    try {
      final ProductDetailsResponse response = await _iap.queryProductDetails(
        _kIds,
      );

      if (response.notFoundIDs.isNotEmpty) {
        _logger.w(
          'DonationService: IDs not found: ${response.notFoundIDs.join(', ')}',
        );
      }

      // Sort products by price (cheapest first).
      final List<ProductDetails> sortedProducts =
          response.productDetails.toList()
            ..sort((ProductDetails a, ProductDetails b) {
              return a.rawPrice.compareTo(b.rawPrice);
            });

      sProducts.value = sortedProducts;
      _logger.i('DonationService: Fetched ${sProducts.value.length} products');
    } on Exception catch (e) {
      // Log error.
      _logger.e('DonationService: Error fetching products: $e');

      // Show toast to user.
      ToastService.showError(
        title: 'Error',
        subtitle: 'Failed to load products: $e',
      );
    } finally {
      sIsLoading.value = false;
    }
  }

  // Start a purchase. All remaining products are subscriptions.
  Future<void> buyProduct(ProductDetails product) async {
    if (kIsWeb) {
      ToastService.showWarning(
        title: 'Coming Soon',
        subtitle: 'Donations on Web will be available soon!',
      );
      return;
    }
    final PurchaseParam purchaseParam = PurchaseParam(productDetails: product);
    await _iap.buyNonConsumable(purchaseParam: purchaseParam);
  }

  // Handle purchase updates.
  Future<void> _onPurchaseUpdate(
    List<PurchaseDetails> purchaseDetailsList,
  ) async {
    if (!kIsWeb && Platform.isIOS) {
      await _onIOSPurchaseUpdate(purchaseDetailsList);
      return;
    }

    // Check if there's any active (purchased or restored) subscription in the
    // stream.
    final bool hasValidPurchase = purchaseDetailsList.any(
      (PurchaseDetails p) =>
          p.status == PurchaseStatus.purchased ||
          p.status == PurchaseStatus.restored,
    );

    for (final PurchaseDetails purchase in purchaseDetailsList) {
      if (purchase.status == PurchaseStatus.pending) {
        _logger.i(
          'DonationService: Purchase pending for ${purchase.productID}',
        );
        ToastService.showWarning(
          title: 'Purchase Pending',
          subtitle: 'Your transaction is being processed by the store.',
        );
      } else if (purchase.status == PurchaseStatus.error) {
        _logger.e('DonationService: Purchase error: ${purchase.error}');
        ToastService.showError(
          title: 'Purchase Failed',
          subtitle: purchase.error?.message ?? 'Unknown error',
        );
      } else if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        if (purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
      }
    }

    // Sync the signal and Hive if the status has changed.
    if (hasValidPurchase != sIsSupporter.value) {
      sIsSupporter.value = hasValidPurchase;
      await settingsService.updateIsSupporter(value: hasValidPurchase);

      if (hasValidPurchase) {
        ToastService.showSuccess(
          title: 'Thank You!',
          subtitle: 'Your support keeps GYMPLY. alive and free.',
        );
      } else {
        // Reset themes/fonts if the subscription expired.
        settingsService.verifySupporterPerks();
        _logger.i('DonationService: Supporter status revoked (expired).');
      }
    }

    sIsEntitlementVerified.value = true;
  }

  // iOS-specific purchase handler: completes canceled/errored StoreKit
  // transactions cleanly without falsely revoking an active supporter status.
  Future<void> _onIOSPurchaseUpdate(
    List<PurchaseDetails> purchaseDetailsList,
  ) async {
    bool grantedSupporter = false;

    for (final PurchaseDetails purchase in purchaseDetailsList) {
      if (purchase.status == PurchaseStatus.pending) {
        _logger.i(
          'DonationService (iOS): Purchase pending for ${purchase.productID}',
        );
        ToastService.showWarning(
          title: 'Purchase Pending',
          subtitle: 'Your transaction is being processed by the App Store.',
        );
      } else if (purchase.status == PurchaseStatus.canceled) {
        _logger.i(
          'DonationService (iOS): Purchase canceled for ${purchase.productID}',
        );
        if (purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
      } else if (purchase.status == PurchaseStatus.error) {
        _logger.e('DonationService (iOS): Purchase error: ${purchase.error}');
        if (purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
        ToastService.showError(
          title: 'Purchase Failed',
          subtitle: purchase.error?.message ?? 'Unknown error',
        );
      } else if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        grantedSupporter = true;
        if (purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
      }
    }

    if (grantedSupporter && !sIsSupporter.value) {
      sIsSupporter.value = true;
      sIsEntitlementVerified.value = true;
      await settingsService.updateIsSupporter(value: true);
      ToastService.showSuccess(
        title: 'Thank You!',
        subtitle: 'Your support keeps GYMPLY. alive and free.',
      );
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
  }
}

final DonationService donationService = DonationService();
