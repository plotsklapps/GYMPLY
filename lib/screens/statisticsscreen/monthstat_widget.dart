import 'package:gymply/modals/monthstat_modal.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class MonthStat extends StatelessWidget {
  const MonthStat({
    required this.date,
    required this.workoutDateKeys,
    this.showYear = false,
    super.key,
  });

  final DateTime date;
  final Set<String> workoutDateKeys;

  /// When `true`, displays a compact `'YY` year suffix alongside the month
  /// abbreviation (used on the first month of each quarter so year transitions
  /// stay clear without adding extra vertical height).
  final bool showYear;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String monthName = DateFormat('MMM').format(date).capitalizeFirst();
    final String shortYear = "'${DateFormat('yy').format(date)}";

    // Calculate days in the month.
    final int daysInMonth = DateTime(date.year, date.month + 1, 0).day;

    // Calculate start day offset (Monday = 0, Sunday = 6).
    final int firstDayWeekday = DateTime(date.year, date.month).weekday;
    final int startOffset = firstDayWeekday - 1;

    return InkWell(
      onTap: () async {
        await ModalService.showModal(
          context: context,
          child: MonthStatModal(date: date),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          width: 80,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      monthName,
                      style: theme.textTheme.labelLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (showYear) ...<Widget>[
                    const SizedBox(width: 4),
                    Text(
                      shortYear,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.secondary,
                      ),
                      maxLines: 1,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              // 7-column Grid for aligned monthly dots (Mon-Sun).
              GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
                itemCount: startOffset + daysInMonth,
                itemBuilder: (BuildContext context, int index) {
                  if (index < startOffset) {
                    return const SizedBox.shrink();
                  }

                  final int day = index - startOffset + 1;

                  // Check if day number has a workout.
                  final String key = DateFormat(
                    'yyyyMMdd',
                  ).format(DateTime(date.year, date.month, day));
                  final bool hasWorkout = workoutDateKeys.contains(key);

                  return Center(
                    child: Container(
                      width: hasWorkout ? 6 : 4,
                      height: hasWorkout ? 6 : 4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: hasWorkout
                            ? theme.colorScheme.secondary
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
