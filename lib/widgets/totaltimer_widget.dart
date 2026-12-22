import 'package:gymply/services/notification_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/services/totaltimer_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

class TotalTimerWidget extends SignalWidget {
  const TotalTimerWidget({super.key});

  @override
  Widget build(BuildContext context) {
    // Initialize TotalTimer singleton.
    final TotalTimer totalTimer = TotalTimer();
    final ThemeData theme = Theme.of(context);

    // Watch Signals.
    final int elapsedTotalTime = TotalTimer.sElapsedTotalTime.value;
    final bool isTotalTimerRunning = TotalTimer.sTotalTimerRunning.value;

    // Use formatting extension.
    final String formattedTime = elapsedTotalTime.formatHMMSS();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('TOTAL', style: theme.textTheme.bodyLarge),
        TextButton(
          onPressed: () async {
            // Unrestricted for now.
          },
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formattedTime,
              maxLines: 1,
              style: theme.textTheme.displayLarge?.copyWith(
                fontWeight: FontWeight.bold,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            // Press to pause/play, long press to reset.
            InkWell(
              onLongPress: () async {
                await totalTimer.resetTimer();
              },
              child: FloatingActionButton(
                heroTag: 'TotalTimerWidgetFAB',
                elevation: 0,
                onPressed: () async {
                  if (isTotalTimerRunning) {
                    await totalTimer.pauseTimer();
                  } else {
                    // Before starting the total timer, ensure foreground
                    // service permissions are handled so the tracker stays
                    // alive.
                    await notificationService.requestPermissionWithModal(
                      context,
                    );
                    await totalTimer.startTimer();
                  }
                },
                child: Icon(
                  isTotalTimerRunning ? IconUtils.pause : IconUtils.play,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
