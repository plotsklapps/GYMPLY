import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

class ReportContentModal extends StatefulWidget {
  const ReportContentModal({
    required this.eventId,
    required this.authorPubkey,
    required this.authorName,
    this.contentLabel = 'post',
    super.key,
  });

  final String eventId;
  final String authorPubkey;
  final String authorName;
  final String contentLabel;

  @override
  State<ReportContentModal> createState() => _ReportContentModalState();
}

class _ReportContentModalState extends State<ReportContentModal> {
  // Standard NIP-56 report reason tags paired with readable labels.
  static const List<(String, String)> _reasons = <(String, String)>[
    ('spam', 'Spam or promotional content'),
    ('nudity', 'Inappropriate or explicit content'),
    ('profanity', 'Harassment, hate speech, or abuse'),
    ('illegal', 'Illegal or harmful content'),
    ('other', 'Other objectionable content'),
  ];

  String _selectedReason = 'spam';
  bool _alsoBlockUser = true;
  bool _isSubmitting = false;

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
    });

    try {
      await nostrService.reportContent(
        eventId: widget.eventId,
        authorPubkey: widget.authorPubkey,
        reason: _selectedReason,
        authorName: widget.authorName,
        alsoBlockAuthor: _alsoBlockUser,
      );
      if (mounted) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // --- FIXED HEADER ---
        Row(
          children: <Widget>[
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'REPORT ${widget.contentLabel.toUpperCase()}',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () {
                Navigator.pop(context);
              },
              icon: const Icon(IconUtils.close),
            ),
          ],
        ),
        const Divider(),

        // --- SCROLLABLE BODY ---
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Why are you reporting this ${widget.contentLabel} from '
                  '${widget.authorName}?',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                RadioGroup<String>(
                  groupValue: _selectedReason,
                  onChanged: (String? value) {
                    if (value != null) {
                      setState(() {
                        _selectedReason = value;
                      });
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: _reasons.map(((String, String) item) {
                      return RadioListTile<String>(
                        value: item.$1,
                        title: Text(item.$2, style: theme.textTheme.bodyMedium),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      );
                    }).toList(),
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  value: _alsoBlockUser,
                  onChanged: (bool value) {
                    setState(() {
                      _alsoBlockUser = value;
                    });
                  },
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Also block ${widget.authorName}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    'Immediately hides all posts and comments from this user.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isSubmitting
                            ? null
                            : () {
                                Navigator.pop(context);
                              },
                        child: const Text('CANCEL'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isSubmitting ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          foregroundColor: theme.colorScheme.onError,
                        ),
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(IconUtils.flag),
                        label: const Text('REPORT'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
