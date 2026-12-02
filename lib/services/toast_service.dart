import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toastification/toastification.dart';

// Instead of Snackbars, GYMPLY uses toastification package.
// These are toasts with a consistent look & feel.
class ToastService {
  static void showSuccess({required String title, required String subtitle}) {
    toastification.show(
      type: ToastificationType.success,
      style: ToastificationStyle.flatColored,
      autoCloseDuration: const Duration(seconds: 5),
      title: Text(title),
      description: Text(subtitle),
      alignment: Alignment.topRight,
      direction: TextDirection.ltr,
      animationDuration: const Duration(milliseconds: 400),
      icon: const Icon(IconUtils.check),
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

  static void showWarning({required String title, required String subtitle}) {
    toastification.show(
      type: ToastificationType.warning,
      style: ToastificationStyle.flatColored,
      autoCloseDuration: const Duration(seconds: 5),
      title: Text(title),
      description: Text(subtitle),
      alignment: Alignment.topRight,
      direction: TextDirection.ltr,
      animationDuration: const Duration(milliseconds: 300),
      icon: const Icon(IconUtils.warning),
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

  static void showError({required String title, required String subtitle}) {
    toastification.show(
      type: ToastificationType.error,
      style: ToastificationStyle.flatColored,
      autoCloseDuration: const Duration(seconds: 5),
      title: Text(title),
      description: Text(subtitle),
      alignment: Alignment.topRight,
      direction: TextDirection.ltr,
      animationDuration: const Duration(milliseconds: 300),
      icon: const Icon(IconUtils.error),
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

  /// Shows a persistent info toast with an indeterminate progress bar while a
  /// cloud backup transfer is actively running. Dismiss via [dismiss].
  static ToastificationItem showSyncProgress({
    required String title,
    required String subtitle,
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
      icon: const Icon(IconUtils.cloudSync),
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

  static void dismiss(ToastificationItem? item) {
    if (item != null) {
      toastification.dismiss(item);
    }
  }
}
