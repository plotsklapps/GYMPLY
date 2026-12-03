import 'dart:async';

import 'package:gymply/models/bodymetrics_model.dart';
import 'package:gymply/models/routine_model.dart';
import 'package:gymply/models/settings_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:logger/logger.dart';

/// Central provider for GYMPLY's 4 user-data Hive boxes (`workouts`,
/// `routines`, `settings`, `bodymetrics`).
///
/// Device-local operational boxes (such as `cloud_sync_meta` and
/// `ios_interval_state`) are managed by their respective services so backup
/// exports/restores can safely close and replace user data without disrupting
/// sync metadata or active background timers.
class HiveService {
  /// Returns the singleton [HiveService] instance.
  factory HiveService() => _instance;

  HiveService._internal();
  static final HiveService _instance = HiveService._internal();

  final Logger _logger = Logger();

  static const String _workoutBoxName = 'workouts';
  static const String _routineBoxName = 'routines';
  static const String _settingsBoxName = 'settings';
  static const String _bodyMetricsBoxName = 'bodymetrics';

  late Box<Workout> _workoutBox;
  late Box<Routine> _routineBox;
  late Box<Settings> _settingsBox;
  late Box<BodyMetric> _bodyMetricsBox;

  final StreamController<void> _userDataChangedController =
      StreamController<void>.broadcast();
  final List<StreamSubscription<BoxEvent>> _boxWatchSubscriptions =
      <StreamSubscription<BoxEvent>>[];

  /// Fires whenever any entry in the 4 synced user-data Hive boxes (`workouts`,
  /// `routines`, `settings`, `bodymetrics`) is written or deleted.
  Stream<void> get onUserDataChanged => _userDataChangedController.stream;

  /// Hive box storing completed and active [Workout] records keyed by date.
  Box<Workout> get workoutBox => _workoutBox;

  /// Hive box storing reusable [Routine] templates.
  Box<Routine> get routineBox => _routineBox;

  /// Hive box storing app preferences and Supporter settings.
  Box<Settings> get settingsBox => _settingsBox;

  /// Hive box storing historical [BodyMetric] snapshots.
  Box<BodyMetric> get bodyMetricsBox => _bodyMetricsBox;

  /// Opens all 4 user-data Hive boxes and attaches change watchers so
  /// Cloud Sync reacts automatically to every local write or deletion.
  Future<void> init() async {
    try {
      _workoutBox = await Hive.openBox<Workout>(_workoutBoxName);
      _routineBox = await Hive.openBox<Routine>(_routineBoxName);
      _settingsBox = await Hive.openBox<Settings>(_settingsBoxName);
      _bodyMetricsBox = await Hive.openBox<BodyMetric>(_bodyMetricsBoxName);

      // Re-attach box watchers (init() is also called after backup restores).
      await _detachBoxWatchers();
      void notify(BoxEvent _) {
        if (!_userDataChangedController.isClosed) {
          _userDataChangedController.add(null);
        }
      }

      _boxWatchSubscriptions.addAll(<StreamSubscription<BoxEvent>>[
        _workoutBox.watch().listen(notify),
        _routineBox.watch().listen(notify),
        _settingsBox.watch().listen(notify),
        _bodyMetricsBox.watch().listen(notify),
      ]);

      _logger.i('HiveService: All boxes initialized successfully');
    } catch (e, stackTrace) {
      _logger.e(
        'HiveService: Failed to initialize Hive boxes',
        error: e,
        stackTrace: stackTrace,
      );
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
    await _detachBoxWatchers();
    await Future.wait<void>(<Future<void>>[
      if (_workoutBox.isOpen) _workoutBox.close(),
      if (_routineBox.isOpen) _routineBox.close(),
      if (_settingsBox.isOpen) _settingsBox.close(),
      if (_bodyMetricsBox.isOpen) _bodyMetricsBox.close(),
    ]);
  }

  /// Cancels active box watch subscriptions before closing or reopening boxes.
  Future<void> _detachBoxWatchers() async {
    for (final StreamSubscription<BoxEvent> sub in _boxWatchSubscriptions) {
      await sub.cancel();
    }
    _boxWatchSubscriptions.clear();
  }
}

/// Global singleton instance of [HiveService].
final HiveService hiveService = HiveService();
