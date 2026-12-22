import 'package:gymply/models/personalrecord_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/screens/exercisescreen/animatedset_list.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

class StrengthSetCard extends SignalWidget {
  const StrengthSetCard({required this.exercise, super.key});

  final StrengthExercise exercise;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Expanded(
      child: Builder(
        builder: (BuildContext context) {
          // Fetch historical PRs.
          final PersonalRecord historicalPR = workoutService.getPersonalRecords(
            exercise.id,
            includeActive: false,
          );

          // Determine session peaks.
          double sessionMaxWeight = 0;
          double sessionMaxVolume = 0;
          for (final StrengthSet strengthSet in exercise.sets) {
            if (strengthSet.weight > sessionMaxWeight) {
              sessionMaxWeight = strengthSet.weight;
            }
            final double sessionVolume = strengthSet.weight * strengthSet.reps;
            if (sessionVolume > sessionMaxVolume) {
              sessionMaxVolume = sessionVolume;
            }
          }

          // Find index of first set that achieved these peaks.
          final int weightPRIndex = (sessionMaxWeight > historicalPR.maxWeight)
              ? exercise.sets.indexWhere((StrengthSet s) {
                  return s.weight == sessionMaxWeight;
                })
              : -1;

          final int volumePRIndex =
              (sessionMaxVolume > historicalPR.maxSetVolume)
              ? exercise.sets.indexWhere((StrengthSet s) {
                  return (s.weight * s.reps) == sessionMaxVolume;
                })
              : -1;

          return AnimatedSetList<StrengthSet>(
            exerciseId: exercise.id,
            items: exercise.sets,
            itemBuilder:
                (
                  BuildContext context,
                  StrengthSet set,
                  int displayIndex,
                  int originalIndex,
                ) {

              // Logic to detect New PR
              final bool isWeightPR = originalIndex == weightPRIndex;
              final bool isVolumePR = originalIndex == volumePRIndex;
              final bool isNewPR = isWeightPR || isVolumePR;

              // PR Label text based on specifically what was broken.
              String prLabel = 'NEW PR!';
              final List<String> types = <String>[];
              if (isWeightPR) types.add('REP');
              if (isVolumePR) types.add('SET');

              if (types.length == 1) {
                prLabel = '${types.first} PR';
              } else if (types.length > 1) {
                prLabel = 'NEW PR!';
              }

              final String weight = set.weight.toStringAsFixed(0);
              final String reps = set.reps.toString();
              final double totalSetWeight = set.weight * set.reps;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                color: isNewPR ? theme.colorScheme.secondary : null,
                child: ListTile(
                  leading: CircleAvatar(
                    child: isNewPR
                        ? Icon(
                            IconUtils.medal,
                            color: theme.colorScheme.secondary,
                          )
                        : Text(
                            displayIndex.toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                  title: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Flexible(
                        child: (() {
                          final String weightUnit = sUseLbs.value
                              ? 'lbs'
                              : 'kg';
                          return Text(
                            '${totalSetWeight.toInt()} | $weight '
                            '$weightUnit x $reps reps',
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: isNewPR
                                  ? theme.colorScheme.onSecondary
                                  : null,
                            ),
                          );
                        })(),
                      ),
                      if (isNewPR) ...<Widget>[
                        const SizedBox(width: 8),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              prLabel,
                              maxLines: 1,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  trailing: PopupMenuButton<String>(
                    icon: Icon(
                      IconUtils.more,
                      color: isNewPR ? theme.colorScheme.onSecondary : null,
                    ),
                    onSelected: (String value) {
                      if (value == 'delete') {
                        workoutService.deleteStrengthSet(exercise, set);
                      }
                    },
                    itemBuilder: (BuildContext context) {
                      return <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              const Text('Delete'),
                              SizedBox(
                                width: 24,
                                height: 24,
                                child: Center(
                                  child: Icon(
                                    IconUtils.delete,
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ];
                    },
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
