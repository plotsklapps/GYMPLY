import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/hive_registrar.g.dart';
import 'package:gymply/services/bodymetrics_service.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/routine_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:gymply/services/totaltimer_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/selectedexercise_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toastification/toastification.dart';

bool _adaptersRegistered = false;
bool _fontsLoaded = false;

/// Sets up an isolated temporary Hive environment and stubs native OS channels
/// (`path_provider`, `wakelock_plus`) so tests run offline, fast, and without
/// touching real device storage or external Nostr/cloud servers.
Future<Directory> setUpTestEnvironment() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  final Directory tempDir = Directory.systemTemp.createTempSync('gymply_test_');

  // Redirect path_provider channels to our temporary test directory so
  // BackupService and ImageService stay completely sandboxed.
  const List<String> pathChannels = <String>[
    'plugins.flutter.io/path_provider',
    'plugins.flutter.io/path_provider_macos',
  ];
  for (final String channelName in pathChannels) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          MethodChannel(channelName),
          (MethodCall call) async => tempDir.path,
        );
  }

  // Silence wakelock_plus Pigeon channels (no native screen lock in VM tests).
  final ByteData? emptyPigeonReply = const StandardMessageCodec().encodeMessage(
    <Object?>[null],
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.'
        'WakelockPlusApi.toggle',
        (ByteData? message) async => emptyPigeonReply,
      );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.'
        'WakelockPlusApi.isEnabled',
        (ByteData? message) async => const StandardMessageCodec().encodeMessage(
          <Object?>[false],
        ),
      );

  // Initialize Hive CE inside the isolated temporary directory.
  Hive.init(tempDir.path);
  if (!_adaptersRegistered) {
    Hive.registerAdapters();
    _adaptersRegistered = true;
  }

  // Load GYMPLY's condensed Bebas Neue display font once so widget tests
  // measure phone-width layouts accurately instead of Flutter's wide Ahem font.
  if (!_fontsLoaded) {
    final File bebasFile = File('assets/fonts/bebasneue.ttf');
    if (bebasFile.existsSync()) {
      final Uint8List bytes = bebasFile.readAsBytesSync();
      final FontLoader loader = FontLoader('Bebas Neue')
        ..addFont(Future<ByteData>.syncValue(ByteData.sublistView(bytes)));
      await loader.load();
    }
    _fontsLoaded = true;
  }

  // Silence toast overlays by default in headless unit/widget tests.
  ToastService.enabled = false;

  // Reset reactive signals before initializing services so tests never leak
  // state into one another.
  await TotalTimer().pauseTimer();
  resetTestSignals();

  // Boot core local services in the same order as main.dart.
  await hiveService.init();
  settingsService.init();
  bodyMetricsService.init();
  await workoutService.init();
  await routineService.init();

  return tempDir;
}

/// Resets reactive app signals to clean defaults between widget tests without
/// tearing down Hive boxes inside Flutter's FakeAsync zone.
void resetTestSignals() {
  TotalTimer().syncTotalTime(0);
  TotalTimer.sTotalTimerRunning.value = false;
  sSelectedExercise.value = null;
  donationService.sIsSupporter.value = false;
  donationService.sIsEntitlementVerified.value = true;
  donationService.sIsAvailable.value = true;
  donationService.sIsLoading.value = false;
  cloudSyncService.sIsEnabled.value = false;
  cloudSyncService.sIsConnected.value = false;
  cloudSyncService.sIsSyncing.value = false;
  cloudSyncService.sShowSyncSpinner.value = false;
  nostrService.sNsec.value = false;
}

/// Closes all Hive boxes, resets timers, and deletes the temporary test folder.
Future<void> tearDownTestEnvironment(Directory tempDir) async {
  ToastService.enabled = true;
  await TotalTimer().pauseTimer();
  TotalTimer().syncTotalTime(0);
  await hiveService.closeUserBoxes();
  await Hive.close();
  if (tempDir.existsSync()) {
    tempDir.deleteSync(recursive: true);
  }
}

/// Wraps a widget under test in GYMPLY's [ToastificationWrapper] and themed
/// [MaterialApp] so modals, themes, and context-free toasts render cleanly.
Widget wrapTestApp(Widget child) {
  return ToastificationWrapper(
    child: MaterialApp(
      theme: cThemeData.value,
      home: Scaffold(body: child),
    ),
  );
}
