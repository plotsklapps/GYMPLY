import 'package:gymply/models/bodymetrics_model.dart';
import 'package:gymply/models/routine_model.dart';
import 'package:gymply/models/settings_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:logger/logger.dart';

// Central provider for Hive database access. It knows where the data is
// stored.
//
// init(): Opens workouts, settings and bodymetrics boxes.
// getters: workoutBox, settingsBox, bodyMetricsBox provide Hive box
//          instances to all other services.

class HiveService {
  // Singleton pattern.
  factory HiveService() {
    return _instance;
  }

  HiveService._internal();
  static final HiveService _instance = HiveService._internal();

  final Logger _logger = Logger();

  // Hive boxes.
  late Box<Workout> _workoutBox;
  late Box<Routine> _routineBox;
  late Box<Settings> _settingsBox;
  late Box<BodyMetric> _bodyMetricsBox;

  // Box names.
  static const String _workoutBoxName = 'workouts';
  static const String _routineBoxName = 'routines';
  static const String _settingsBoxName = 'settings';
  static const String _bodyMetricsBoxName = 'bodymetrics';

  // Getters for boxes.
  Box<Workout> get workoutBox {
    return _workoutBox;
  }

  Box<Routine> get routineBox {
    return _routineBox;
  }

  Box<Settings> get settingsBox {
    return _settingsBox;
  }

  Box<BodyMetric> get bodyMetricsBox {
    return _bodyMetricsBox;
  }

  // Initialize Hive Boxes.
  Future<void> init() async {
    try {
      // Open or create Hive boxes.
      _workoutBox = await Hive.openBox<Workout>(_workoutBoxName);
      _routineBox = await Hive.openBox<Routine>(_routineBoxName);
      _settingsBox = await Hive.openBox<Settings>(_settingsBoxName);
      _bodyMetricsBox = await Hive.openBox<BodyMetric>(_bodyMetricsBoxName);

      // Log success.
      _logger.i('HiveService: All boxes initialized successfully');
    } catch (e, stackTrace) {
      // Log error.
      _logger.e(
        'HiveService: Failed to initialize Hive boxes',
        error: e,
        stackTrace: stackTrace,
      );

      // Show toast to user.
      ToastService.showError(
        title: 'Storage Error',
        subtitle: 'Failed to load app data. Please restart the app.',
      );

      rethrow;
    }
  }

  /// Closes only the 4 user-data boxes (`workouts`, `routines`, `settings`,
  /// `bodymetrics`), leaving device-local boxes (`cloud_sync_meta`,
  /// `ios_interval_state`) open and untouched.
  Future<void> closeUserBoxes() async {
    await Future.wait<void>(<Future<void>>[
      if (_workoutBox.isOpen) _workoutBox.close(),
      if (_routineBox.isOpen) _routineBox.close(),
      if (_settingsBox.isOpen) _settingsBox.close(),
      if (_bodyMetricsBox.isOpen) _bodyMetricsBox.close(),
    ]);
  }
}

// Globalize HiveService.
final HiveService hiveService = HiveService();
