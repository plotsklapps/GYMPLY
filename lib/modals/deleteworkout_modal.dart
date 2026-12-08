import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

/// Reusable destructive confirmation bottom sheet.
///
/// Defaults to confirming workout deletion (`DELETE WORKOUT`), and can also be
/// customized via [title], [message], and [confirmLabel] (e.g. removing a
/// logged exercise from a superset).
class DeleteWorkoutModal extends StatelessWidget {
  /// Creates a [DeleteWorkoutModal].
  const DeleteWorkoutModal({
    this.title = 'DELETE WORKOUT',
    this.message =
        'Are you sure you want to delete this workout? '
        'This action cannot be undone.',
    this.confirmLabel = 'DELETE',
    super.key,
  });

  /// Header title shown at the top of the modal sheet.
  final String title;

  /// Confirmation body text describing what will be deleted.
  final String message;

  /// Label displayed on the destructive primary action button.
  final String confirmLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            // Empty SizedBox to balance Icon and Text.
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () {
                // Pop and return false.
                Navigator.pop(context, false);
              },
              icon: const Icon(IconUtils.close),
            ),
          ],
        ),
        const Divider(),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          // Pop and return true.
                          Navigator.pop(context, true);
                        },
                        child: Text(confirmLabel),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
