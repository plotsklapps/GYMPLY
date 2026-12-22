import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

/// Shared set-card tile rendered for both Cardio and Stretch logged sets.
///
/// Displays the set number badge, duration headline, wrapped metadata +
/// intensity flame icons (safe against horizontal overflow on narrow cover
/// screens), and an `Add Stats` / `Delete Set` overflow menu.
class TimedSetTile extends StatelessWidget {
  /// Creates a [TimedSetTile].
  const TimedSetTile({
    required this.displayIndex,
    required this.title,
    required this.subtitleText,
    required this.intensity,
    required this.onAddStats,
    required this.onDelete,
    super.key,
  });

  /// 1-based set index shown inside the leading [CircleAvatar].
  final int displayIndex;

  /// Bold headline showing total or interval/rest durations.
  final String title;

  /// Summary string combining mode, distance/calories/reps metadata.
  final String subtitleText;

  /// Intensity level (`0`, `1`, or `2`) rendered as 1–3 flame icons.
  final int intensity;

  /// Invoked when the user selects `Add Stats` from the overflow menu.
  final VoidCallback onAddStats;

  /// Invoked when the user selects `Delete Set` from the overflow menu.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Text(displayIndex.toString()),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 2,
          children: <Widget>[
            Text(subtitleText),
            // Flame icons for intensity kept together on one line.
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List<Widget>.generate(intensity + 1, (int i) {
                return Icon(
                  IconUtils.fire,
                  size: 18,
                  color: intensity == 2
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                );
              }),
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(IconUtils.more),
          onSelected: (String value) {
            if (value == 'deleteSet') {
              onDelete();
            } else if (value == 'addStats') {
              onAddStats();
            }
          },
          itemBuilder: (BuildContext context) {
            return <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'addStats',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text('Add Stats'),
                    SizedBox(width: 4),
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(child: Icon(IconUtils.add)),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'deleteSet',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text('Delete Set'),
                    const SizedBox(width: 4),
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
  }
}
