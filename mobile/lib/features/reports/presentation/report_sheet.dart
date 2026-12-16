import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/reports/data/reports_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Sends a report somewhere other than the shared reports endpoint, such as a private conversation's own.
typedef ReportSender = Future<void> Function(String reason, String details);

/// Asks why, then sends the report to the community's admins. [heading] says what is reported, e.g.
/// "Report this thread". Give [send] instead of [target] for things with their own report endpoint.
Future<void> showReportSheet(
  BuildContext context, {
  required String heading,
  ReportTarget? target,
  ReportSender? send,
  String? note,
}) {
  assert(target != null || send != null, 'Say what is reported, or how to send it.');
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReportSheet(heading: heading, target: target, send: send, note: note),
  );
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.heading, this.target, this.send, this.note});

  final String heading;
  final ReportTarget? target;
  final ReportSender? send;

  /// Replaces the line under the heading, to say what the admins will see.
  final String? note;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _details = TextEditingController();
  String? _reason;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) {
      setState(() => _error = 'Choose a reason.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final send = widget.send;
      if (send != null) {
        await send(reason, _details.text.trim());
      } else {
        await ref
            .read(reportsRepositoryProvider)
            .report(widget.target!, reason: reason, details: _details.text);
      }
      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: ToastContent('Thank you. Your report has been sent to the administrators.'),
        ),
      );
    } on Object catch (e, stack) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ApiException.messageFor(e, stack);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.heading, style: theme.textTheme.titleLarge),
              const SizedBox(height: Gap.xs),
              Text(
                widget.note ?? "The community's administrators will review it within 24 hours. The author isn't told who reported it.",
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
              const SizedBox(height: Gap.md),
              for (final reason in reportReasons)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(reason),
                  selected: _reason == reason,
                  leading: Icon(
                    _reason == reason ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  ),
                  onTap: () => setState(() {
                    _reason = reason;
                    _error = null;
                  }),
                ),
              const SizedBox(height: Gap.sm),
              TextField(
                controller: _details,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Anything else they should know (optional)',
                ),
              ),
              const SizedBox(height: Gap.md),
              if (_error != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: const TextStyle(color: AppColors.destructive)),
                ),
                const SizedBox(height: Gap.sm),
              ],
              FilledButton(
                onPressed: _busy ? null : _send,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Send report'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
