import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Centralized maximum-strength haptic feedback helper tuned per platform so
/// button taps remain unmistakably felt while lifting.
///
/// - **Android:** uses [HapticFeedback.vibrate]
///   (`HapticFeedbackConstants.LONG_PRESS`), which delivers a noticeably
///   stronger crisp thud than `heavyImpact()` (`CONTEXT_CLICK`) on Samsung
///   and Pixel linear actuators.
/// - **iOS:** uses [HapticFeedback.heavyImpact]
///   (`UIImpactFeedbackStyle.heavy`), delivering the strongest crisp Taptic
///   Engine impact without triggering the long `kSystemSoundID_Vibrate` alert
///   buzz.
/// - **Web / Desktop:** no-ops safely.
abstract final class HapticService {
  /// Fires the strongest crisp platform haptic pulse asynchronously so it
  /// never delays UI transitions or modal openings.
  static void heavy() {
    if (kIsWeb) return;
    if (Platform.isAndroid) {
      unawaited(HapticFeedback.vibrate());
    } else if (Platform.isIOS) {
      unawaited(HapticFeedback.heavyImpact());
    }
  }
}
