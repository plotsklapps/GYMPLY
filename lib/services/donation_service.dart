import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gymply/services/build_config.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:logger/logger.dart';
import 'package:signals/signals_flutter.dart';
import 'package:toastification/toastification.dart';

/// Manages optional paid Supporter subscriptions (`support_monthly` and
/// `support_yearly`) across Google Play Billing (Android) and StoreKit (iOS),
/// plus the local honor-system perk unlock for standalone GitHub APK builds.
///
/// Entitlement verification is strictly silent at startup:
/// - **Android:** queries Google Play Billing via `restorePurchases()` (backed
///   by Play Store's local cache; never triggers Google Sign-In).
/// - **iOS:** queries native StoreKit 2 `Transaction.currentEntitlements` via
///   [MethodChannel] (works offline; never triggers an Apple ID password
///   prompt).
class DonationService {
  /// Returns the singleton [DonationService] instance.
  factory DonationService() => _instance;
  DonationService._internal();
  static final DonationService _instance = DonationService._internal();

  final Logger _logger = Logger();
  // Lazily resolve InAppPurchase.instance so Web, GitHub APK, and tests never
  // eagerly open a Google Play Billing / StoreKit connection before needed.
  InAppPurchase get _iap => InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  Completer<bool>? _restoreCompleter;
  bool _isRestoringExplicitly = false;
  bool _restoredViaStream = false;

  /// Subscription product IDs configured in App Store Connect and Play Console.
  static const String idMonthly = 'support_monthly';

  /// Annual subscription product ID configured in App Store Connect and Play
  /// Console.
  static const String idYearly = 'support_yearly';

  static const Set<String> _kIds = <String>{idMonthly, idYearly};

  /// Native iOS StoreKit 2 channel for silent, offline-capable entitlement
  /// checks without ever showing an Apple ID sign-in prompt.
  static const MethodChannel _storeKitChannel = MethodChannel(
    'dev.plotsklapps.gymply/storekit',
  );

  /// Whether the native store billing service is available on this build.
  final Signal<bool> sIsAvailable = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsAvailable'),
  );

  /// True while fetching products or running an explicit restore request.
  final Signal<bool> sIsLoading = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsLoading'),
  );

  /// Available subscription products sorted from lowest to highest price.
  final Signal<List<ProductDetails>> sProducts = Signal<List<ProductDetails>>(
    <ProductDetails>[],
    options: const SignalOptions<List<ProductDetails>>(name: 'sProducts'),
  );

  /// Whether the user currently holds an active Supporter status.
  final Signal<bool> sIsSupporter = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsSupporter'),
  );

  /// True once the native store (Google Play Billing on Android, StoreKit 2 on
  /// iOS) has verified supporter status in the current app session.
  ///
  /// Cloud Sync waits for this flag so a stale cached `isSupporter` value can
  /// never trigger background cloud operations for an expired supporter.
  final Signal<bool> sIsEntitlementVerified = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sIsEntitlementVerified'),
  );

  /// Reactive convenience getter returning `true` only once this session has
  /// verified an active Supporter entitlement.
  bool get hasVerifiedSupporter =>
      sIsEntitlementVerified.value && sIsSupporter.value;

  /// Starts the purchase listener, queries store products, and silently
  /// verifies whether the current device holds an active subscription.
  Future<void> initialize() async {
    // Seed immediately from local Hive so UI renders without flicker while
    // native store verification completes in the background.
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

    _subscription = _iap.purchaseStream.listen(
      _onPurchaseUpdate,
      onDone: () async {
        await _subscription?.cancel();
      },
      onError: (Object error) {
        _logger.e('DonationService: Purchase stream error: $error');
        ToastService.showError(
          title: 'Error',
          subtitle: 'Failed to process purchase: $error',
        );
      },
    );

    // Check store availability and preload subscription pricing.
    sIsAvailable.value = await _iap.isAvailable();
    _logger.i('DonationService: IAP Available: ${sIsAvailable.value}');
    if (sIsAvailable.value) {
      await fetchProducts();
    }

    // Perform silent startup entitlement verification.
    if (Platform.isIOS) {
      await _verifyIOSEntitlement();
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

  /// Calls StoreKit 2 `Transaction.currentEntitlements` on iOS to verify
  /// active subscriptions silently and offline. Returns the verified status,
  /// or `null` if the native check could not be completed.
  Future<bool?> _verifyIOSEntitlement() async {
    try {
      final bool? active = await _storeKitChannel.invokeMethod<bool>(
        'hasActiveEntitlement',
        <String, Object>{'productIds': _kIds.toList()},
      );
      if (active == null) return null;
      await _applyVerifiedSupporterStatus(isSupporter: active);
      return active;
    } on Object catch (e) {
      _logger.w(
        'DonationService (iOS): StoreKit 2 entitlement check failed: $e',
      );
      return null;
    }
  }

  /// Applies an authoritative store entitlement result to reactive signals and
  /// local settings, activating or resetting Supporter themes/fonts as needed.
  Future<void> _applyVerifiedSupporterStatus({
    required bool isSupporter,
    bool showThankYouToast = false,
  }) async {
    final bool changed = isSupporter != sIsSupporter.value;
    sIsSupporter.value = isSupporter;
    await settingsService.updateIsSupporter(value: isSupporter);

    if (changed) {
      if (isSupporter) {
        settingsService.loadSettings();
        if (showThankYouToast) {
          ToastService.showSuccess(
            title: 'Thank You!',
            subtitle: 'Your support keeps GYMPLY. alive and free.',
          );
        }
      } else {
        settingsService.verifySupporterPerks();
        _logger.i('DonationService: Supporter status revoked (expired).');
      }
    }

    sIsEntitlementVerified.value = true;
  }

  /// Explicitly restores past purchases (user-initiated from `DonationModal`;
  /// required by Apple App Store Guidelines) and shows a clear outcome toast:
  /// - **Success** if an active Supporter subscription is found and restored.
  /// - **Warning** if no active subscription is found for the signed-in store
  ///   account or if the store is currently unreachable.
  Future<void> restorePurchases() async {
    if (sIsLoading.value) return;

    sIsLoading.value = true;
    _isRestoringExplicitly = true;
    _restoredViaStream = false;

    ToastificationItem? checkingToast;
    try {
      if (!sIsAvailable.value) {
        sIsAvailable.value = await _iap.isAvailable();
      }
      if (!sIsAvailable.value) {
        ToastService.showWarning(
          title: 'Store Unavailable',
          subtitle:
              'Could not connect to the store. Please check your connection '
              'and try again.',
        );
        return;
      }

      checkingToast = ToastService.showProgress(
        title: 'Restoring Purchases',
        subtitle: 'Checking store for past purchases...',
      );

      final bool found;
      if (!kIsWeb && Platform.isIOS) {
        // Trigger StoreKit sync, then check authoritative StoreKit 2 state.
        await _iap.restorePurchases();
        final bool? iosActive = await _verifyIOSEntitlement();
        found = (iosActive ?? false) || _restoredViaStream;
      } else {
        // Play Billing emits the complete active purchase list on the stream.
        final Completer<bool> completer = Completer<bool>();
        _restoreCompleter = completer;
        await _iap.restorePurchases();
        found = await completer.future.timeout(
          const Duration(seconds: 5),
          onTimeout: () => sIsSupporter.value,
        );
      }

      ToastService.dismiss(checkingToast);
      checkingToast = null;

      if (found) {
        _logger.i('DonationService: Active supporter subscription restored.');
        ToastService.showSuccess(
          title: 'Purchases Restored',
          subtitle: 'Your active Supporter subscription has been restored.',
        );
      } else {
        _logger.i('DonationService: No active purchases found for account.');
        ToastService.showWarning(
          title: 'No Purchases Found',
          subtitle:
              'No active Supporter subscription was found for this account.',
        );
      }
    } on Object catch (e) {
      ToastService.dismiss(checkingToast);
      checkingToast = null;
      _logger.e('DonationService: Error restoring purchases: $e');
      ToastService.showError(
        title: 'Restore Failed',
        subtitle: 'Could not check past purchases: $e',
      );
    } finally {
      ToastService.dismiss(checkingToast);
      _restoreCompleter = null;
      _isRestoringExplicitly = false;
      _restoredViaStream = false;
      sIsLoading.value = false;
    }
  }

  /// Queries App Store / Google Play for subscription metadata and pricing.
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

      final List<ProductDetails> sortedProducts =
          response.productDetails.toList()..sort(
            (ProductDetails a, ProductDetails b) =>
                a.rawPrice.compareTo(b.rawPrice),
          );

      sProducts.value = sortedProducts;
      _logger.i('DonationService: Fetched ${sProducts.value.length} products');
    } on Exception catch (e) {
      _logger.e('DonationService: Error fetching products: $e');
      ToastService.showError(
        title: 'Error',
        subtitle: 'Failed to load products: $e',
      );
    } finally {
      sIsLoading.value = false;
    }
  }

  /// Unlocks Supporter themes and fonts locally on the honor system for
  /// standalone GitHub Releases APK builds (no store billing or Cloud Sync).
  Future<void> unlockGithubSponsorPerks() async {
    if (!kIsGithubRelease) return;
    await _applyVerifiedSupporterStatus(
      isSupporter: true,
      showThankYouToast: true,
    );
  }

  /// Initiates a native store purchase flow for the selected [product].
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

  /// Processes incoming purchase stream updates on both Android and iOS.
  ///
  /// - On **Android**, `restorePurchases()` emits the full active purchase
  ///   list, so an empty result revokes expired subscriptions.
  /// - On **iOS**, StoreKit 1 emits individual transaction events, so canceled
  ///   or failed attempts only complete the transaction without revoking an
  ///   active supporter (StoreKit 2 handles expiry verification at startup).
  Future<void> _onPurchaseUpdate(
    List<PurchaseDetails> purchaseDetailsList,
  ) async {
    final bool isIOS = !kIsWeb && Platform.isIOS;
    bool hasValidSubscription = false;

    for (final PurchaseDetails purchase in purchaseDetailsList) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _logger.i(
            'DonationService: Purchase pending for ${purchase.productID}',
          );
          ToastService.showWarning(
            title: 'Purchase Pending',
            subtitle: 'Your transaction is being processed by the store.',
          );
        case PurchaseStatus.canceled:
          _logger.i(
            'DonationService: Purchase canceled for ${purchase.productID}',
          );
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
        case PurchaseStatus.error:
          _logger.e('DonationService: Purchase error: ${purchase.error}');
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          ToastService.showError(
            title: 'Purchase Failed',
            subtitle: purchase.error?.message ?? 'Unknown error',
          );
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (_kIds.contains(purchase.productID)) {
            hasValidSubscription = true;
          }
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
      }
    }

    if (_isRestoringExplicitly && hasValidSubscription) {
      _restoredViaStream = true;
    }

    // Avoid duplicating toasts during explicit Restore Purchases (which shows
    // its own "Purchases Restored" toast upon completion).
    final bool showToast = !_isRestoringExplicitly && hasValidSubscription;
    if (isIOS) {
      if (hasValidSubscription) {
        await _applyVerifiedSupporterStatus(
          isSupporter: true,
          showThankYouToast: showToast,
        );
      }
    } else {
      await _applyVerifiedSupporterStatus(
        isSupporter: hasValidSubscription,
        showThankYouToast: showToast,
      );
    }

    final Completer<bool>? completer = _restoreCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(hasValidSubscription);
    }
  }

  /// Cancels the active store purchase stream subscription.
  Future<void> dispose() async {
    await _subscription?.cancel();
  }
}

/// Global singleton instance of [DonationService].
final DonationService donationService = DonationService();
