import 'package:gymply/modals/resttimer_modal.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/notification_service.dart';
import 'package:gymply/services/resttimer_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

class RestTimerWidget extends SignalWidget {
  const RestTimerWidget({super.key});

  @override
  Widget build(BuildContext context) {
    // Initialize RestTimer singleton.
    final RestTimer restTimer = RestTimer();
    final ThemeData theme = Theme.of(context);

    // Watch Signals.
    final int elapsedRestTime = RestTimer.sElapsedRestTime.value;
    final bool isRestTimerRunning = RestTimer.sRestTimerRunning.value;

    // Create readable time String.
    final String formattedTime = elapsedRestTime.formatMSS();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('REST', style: theme.textTheme.bodyLarge),
        TextButton(
          onPressed: () async {
            await ModalService.showModal(
              context: context,
              child: const RestTimerModal(),
            );
          },
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formattedTime,
              maxLines: 1,
              style: theme.textTheme.displayLarge?.copyWith(
                color: theme.colorScheme.secondary,
                fontWeight: FontWeight.bold,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            InkWell(
              onLongPress: () async {
                await restTimer.resetTimer();
              },
              child: FloatingActionButton(
                heroTag: 'RestTimerWidgetFAB',
                elevation: 0,
                onPressed: () async {
                  if (isRestTimerRunning) {
                    await restTimer.pauseTimer();
                  } else {
                    await notificationService.requestPermissionWithModal(
                      context,
                    );
                    await restTimer.startTimer();
                  }
                },
                child: Icon(
                  isRestTimerRunning ? IconUtils.pause : IconUtils.play,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
