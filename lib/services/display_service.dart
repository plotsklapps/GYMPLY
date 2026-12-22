import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Orientation tier applied dynamically on Android as display metrics change
/// (e.g. folding or unfolding a Samsung Galaxy Z Fold or Pixel Fold).
enum _AndroidOrientationPolicy {
  /// Slab phones and folded foldable cover screens (`shortestSide < 530dp`).
  portraitOnly,

  /// Compact 8.7" tablets (`530dp <= shortestSide < 600dp`, e.g. Tab A11)
  /// that need landscape to hit the 600dp split-pane breakpoint.
  landscapeOnly,

  /// Unfolded foldables and full tablets (`shortestSide >= 600dp`) where both
  /// portrait and landscape comfortably fit the split-pane layout.
  allOrientations,
}

/// Centralizes system UI chrome (edge-to-edge overlay styling), adaptive
/// Android orientation handling for phones/foldables/tablets, and foldable
/// `MediaQuery` normalization for centered modal sheets.
class DisplayService with WidgetsBindingObserver {
  /// Returns the singleton [DisplayService] instance.
  factory DisplayService() => _instance;

  DisplayService._internal();
  static final DisplayService _instance = DisplayService._internal();

  static const double _compactTabletMinDp = 530;

  /// Width threshold (dp/pt) separating compact phone/cover screens from
  /// unfolded foldables (iPhone Duo 669pt, Z Fold 673–924dp), tablets
  /// (iPad Mini 744pt+), and desktop/PWA windows.
  static const double tabletBreakpoint = 600;

  /// Minimum portrait aspect ratio (`width / height`) identifying a short,
  /// wide "passport" foldable cover screen (e.g. Samsung Galaxy Z Fold 8 at
  /// 10:16 = 0.625, closed iPhone Duo at ~0.68–0.75) while keeping all
  /// standard slab phones (0.39–0.56, including iPhone SE at 0.562) on the
  /// classic bottom-bar phone layout.
  static const double _passportAspectRatioMin = 0.60;

  /// Asymmetric right safe-area inset (e.g. closed iPhone Duo's right-edge
  /// vertical sidebar / camera cutout strip) that also signals a passport
  /// cover screen.
  static const double rightRailInsetThreshold = 30;

  /// Returns `true` when the viewport is a compact (`width < 600dp`)
  /// passport-style cover screen (such as a closed iPhone Duo or Samsung
  /// Galaxy Z Fold 8) where moving the bottom action bar to a vertical right
  /// rail reclaims vertical height and aligns with the hardware right strip.
  static bool isPassportCoverScreen(Size size, EdgeInsets padding) {
    if (size.width >= tabletBreakpoint || size.height <= 0) return false;
    final double aspectRatio = size.width / size.height;
    return aspectRatio >= _passportAspectRatioMin ||
        padding.right >= rightRailInsetThreshold;
  }

  bool _isObserverRegistered = false;
  _AndroidOrientationPolicy? _lastPolicy;

  /// Configures edge-to-edge system chrome and, on Android, registers a live
  /// display-metrics observer so folding/unfolding updates allowed
  /// orientations automatically without restarting the app.
  Future<void> init() async {
    // Set edge-to-edge UI.
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    // Transparent system bars with dark/light icon contrast.
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        statusBarColor: Colors.transparent,
        statusBarBrightness: Brightness.dark,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    // On iOS/iPadOS, Info.plist enables dynamic resizing (UIRequiresFullScreen
    // = false) and landscape + portrait orientations so unfolded iPhone Duo
    // and iPad expand edge-to-edge without letterboxing, while HomeScreen's
    // LayoutBuilder adapts at width >= 600pt. On Android, observe display
    // metrics dynamically for live fold/unfold transitions.
    if (!kIsWeb && Platform.isAndroid) {
      await _syncAndroidOrientation();
      if (!_isObserverRegistered) {
        WidgetsBinding.instance.addObserver(this);
        _isObserverRegistered = true;
      }
    }
  }

  @override
  void didChangeMetrics() {
    unawaited(_syncAndroidOrientation());
  }

  Future<void> _syncAndroidOrientation() async {
    final FlutterView? view =
        WidgetsBinding.instance.platformDispatcher.views.isNotEmpty
        ? WidgetsBinding.instance.platformDispatcher.views.first
        : null;
    final double dpr = view?.display.devicePixelRatio ?? 0;
    if (view == null || dpr <= 0) return;

    final double shortestSide = (view.display.size / dpr).shortestSide;
    final _AndroidOrientationPolicy policy;
    if (shortestSide >= tabletBreakpoint) {
      policy = _AndroidOrientationPolicy.allOrientations;
    } else if (shortestSide >= _compactTabletMinDp) {
      policy = _AndroidOrientationPolicy.landscapeOnly;
    } else {
      policy = _AndroidOrientationPolicy.portraitOnly;
    }

    // Skip redundant platform channel calls (e.g. keyboard open/close).
    if (policy == _lastPolicy) return;
    _lastPolicy = policy;

    await SystemChrome.setPreferredOrientations(switch (policy) {
      _AndroidOrientationPolicy.portraitOnly => const <DeviceOrientation>[
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ],
      _AndroidOrientationPolicy.landscapeOnly => const <DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      _AndroidOrientationPolicy.allOrientations => const <DeviceOrientation>[
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
    });
  }

  /// Strips fold and hinge display features while keeping camera cutouts
  /// intact so `showModalBottomSheet` and `showDialog` center cleanly across
  /// continuous unfolded OLED displays (Pixel Fold, Samsung Fold, iPhone Duo)
  /// just like on iPad and Web.
  static MediaQueryData normalizeFoldableMediaQuery(MediaQueryData data) {
    if (data.displayFeatures.isEmpty) return data;
    final List<DisplayFeature> nonFoldFeatures = data.displayFeatures
        .where(
          (DisplayFeature f) =>
              f.type != DisplayFeatureType.fold &&
              f.type != DisplayFeatureType.hinge,
        )
        .toList();
    if (nonFoldFeatures.length == data.displayFeatures.length) {
      return data;
    }
    return data.copyWith(displayFeatures: nonFoldFeatures);
  }

  /// Drop-in `MaterialApp.builder` that applies [normalizeFoldableMediaQuery].
  static Widget wrapFoldableMediaQuery(BuildContext context, Widget? child) {
    final MediaQueryData mediaQuery = MediaQuery.of(context);
    return MediaQuery(
      data: normalizeFoldableMediaQuery(mediaQuery),
      child: child ?? const SizedBox.shrink(),
    );
  }
}

/// Global [DisplayService] singleton.
final DisplayService displayService = DisplayService();
