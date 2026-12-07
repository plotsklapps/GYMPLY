import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toastification/toastification.dart';

/// Displays consistent, context-free toast notifications across GYMPLY
/// using the `toastification` package instead of Material `SnackBar`s.
class ToastService {
  /// Controls whether standard toasts are displayed.
  ///
  /// Always `true` in production; headless unit tests without a mounted
  /// [ToastificationWrapper] can set this to `false`.
  @visibleForTesting
  static bool enabled = true;

  /// Shows a green success toast that auto-closes after 5 seconds.
  static void showSuccess({required String title, required String subtitle}) {
    _show(
      type: ToastificationType.success,
      icon: IconUtils.check,
      title: title,
      subtitle: subtitle,
      animationDuration: const Duration(milliseconds: 400),
    );
  }

  /// Shows an amber warning toast that auto-closes after 5 seconds.
  static void showWarning({required String title, required String subtitle}) {
    _show(
      type: ToastificationType.warning,
      icon: IconUtils.warning,
      title: title,
      subtitle: subtitle,
      animationDuration: const Duration(milliseconds: 300),
    );
  }

  /// Shows a red error toast that auto-closes after 5 seconds.
  static void showError({required String title, required String subtitle}) {
    _show(
      type: ToastificationType.error,
      icon: IconUtils.error,
      title: title,
      subtitle: subtitle,
      animationDuration: const Duration(milliseconds: 300),
    );
  }

  /// Shows a persistent info toast with an indeterminate progress bar for
  /// user-initiated blocking operations (such as restoring store purchases).
  ///
  /// Always dismiss the returned [ToastificationItem] via [dismiss] in a
  /// `finally` block so the toast can never get stuck on screen.
  static ToastificationItem showProgress({
    required String title,
    required String subtitle,
    IconData icon = IconUtils.sync,
  }) {
    return toastification.show(
      type: ToastificationType.info,
      style: ToastificationStyle.flatColored,
      title: Text(title),
      description: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(subtitle),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: const LinearProgressIndicator(minHeight: 4),
          ),
        ],
      ),
      alignment: Alignment.topRight,
      direction: TextDirection.ltr,
      animationDuration: const Duration(milliseconds: 300),
      icon: Icon(icon),
      showIcon: true,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(12),
      showProgressBar: false,
      closeOnClick: false,
      pauseOnHover: false,
      dragToClose: false,
      applyBlurEffect: false,
    );
  }

  /// Dismisses a previously shown persistent toast, ignoring `null` items.
  static void dismiss(ToastificationItem? item) {
    if (item != null) {
      toastification.dismiss(item);
    }
  }

  /// Shared toast builder for standard auto-closing notifications so layout,
  /// padding, and interaction settings stay consistent across all severities.
  static void _show({
    required ToastificationType type,
    required IconData icon,
    required String title,
    required String subtitle,
    required Duration animationDuration,
  }) {
    if (!enabled) return;
    toastification.show(
      type: type,
      style: ToastificationStyle.flatColored,
      autoCloseDuration: const Duration(seconds: 5),
      title: Text(title),
      description: Text(subtitle),
      alignment: Alignment.topRight,
      direction: TextDirection.ltr,
      animationDuration: animationDuration,
      icon: Icon(icon),
      showIcon: true,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(12),
      showProgressBar: true,
      closeOnClick: false,
      pauseOnHover: true,
      dragToClose: true,
      applyBlurEffect: false,
    );
  }
}
