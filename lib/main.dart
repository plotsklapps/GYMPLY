import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:gymply/hive_registrar.g.dart';
import 'package:gymply/screens/home_screen.dart';
import 'package:gymply/screens/onboarding_screen.dart';
import 'package:gymply/services/bodymetrics_service.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/connectivity_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/exercise_service.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/notification_service.dart';
import 'package:gymply/services/routine_service.dart';
import 'package:gymply/services/scroll_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/onboarding_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:hive_ce_flutter/adapters.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:toastification/toastification.dart';

void main() async {
  // Mandatory Flutter framework binding.
  WidgetsFlutterBinding.ensureInitialized();

  // Set edge-to-edge UI.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Set style.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  // On iOS/iPadOS, Info.plist natively locks iPhone to portrait and iPad to
  // landscape (UISupportedInterfaceOrientations~ipad), so avoid calling
  // setPreferredOrientations before the first frame where view.physicalSize
  // can still be Size.zero on Simulator. On Android, use display.size (always
  // populated at cold start) to lock phones to portrait and tablets (>= 600dp)
  // to landscape. On Web, the browser controls orientation and LayoutBuilder
  // adapts automatically.
  if (!kIsWeb && Platform.isAndroid) {
    final FlutterView? view =
        WidgetsBinding.instance.platformDispatcher.views.isNotEmpty
        ? WidgetsBinding.instance.platformDispatcher.views.first
        : null;
    final double dpr = view?.display.devicePixelRatio ?? 0;
    final double shortestSide = view != null && dpr > 0
        ? (view.display.size / dpr).shortestSide
        : 0;
    // Use 530dp threshold so compact 8.7" Android tablets (e.g. Samsung Tab
    // A11 at 800x1340, ~533–600dp depending on Screen Zoom) always lock to
    // landscape while all phones (<= 480dp) stay strictly portrait.
    final bool isTablet = shortestSide >= 530;

    await SystemChrome.setPreferredOrientations(
      isTablet
          ? <DeviceOrientation>[
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : <DeviceOrientation>[
              DeviceOrientation.portraitUp,
              DeviceOrientation.portraitDown,
            ],
    );
  }

  // Initialize Hive CE.
  await Hive.initFlutter();

  // Register Hive Adapters, when altered, run:
  // $ dart run build_runner build --delete-conflicting-outputs
  Hive.registerAdapters();

  // Initialize Hive service.
  await hiveService.init();

  // SettingsService loads all personal settings.
  settingsService.init();

  // BodyMetricsService loads all body metric data.
  bodyMetricsService.init();

  // ExerciseService loads raw image assets.
  await exerciseService.init();

  // WorkoutService loads active workout session and history.
  await workoutService.init();

  // RoutineService loads saved routine templates.
  await routineService.init();

  // ConnectivityService monitors internet status.
  await connectivityService.init();

  // NostrService loads keys from secure storage.
  await nostrService.init();

  // NotificationService initializes timer service channel and registers
  // task data callback for two-way service ↔ UI communication on Android.
  if (!kIsWeb && Platform.isAndroid) {
    FlutterForegroundTask.initCommunicationPort();
  }
  await notificationService.init();

  // Initialize billing and optional cloud sync in the background so slow or
  // unavailable StoreKit / iCloud connections (e.g. on a fresh Simulator)
  // never block the first frame on the splash screen.
  unawaited(donationService.initialize());
  unawaited(cloudSyncService.init());

  // Run the app.
  runApp(const MainEntry());
}

/// Root widget wrapping the app in [ToastificationWrapper] and routing new
/// users through [OnboardingScreen] before entering [HomeScreen].
class MainEntry extends SignalWidget {
  /// Creates the root [MainEntry] widget.
  const MainEntry({super.key});

  @override
  Widget build(BuildContext context) {
    // Wrapper for context-free toasts.
    return ToastificationWrapper(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'GYMPLY.',
        scrollBehavior: appScrollBehavior,
        // Theming fully done with flex_color_scheme package.
        theme: cThemeData.value,
        // First time users get an onboarding.
        home: sOnboardingCompleted.value
            ? const HomeScreen()
            : const OnboardingScreen(),
      ),
    );
  }
}
