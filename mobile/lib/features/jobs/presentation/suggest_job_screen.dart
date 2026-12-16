import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/pick_field.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/jobs/data/jobs_repository.dart';
import 'package:alumunion_app/features/jobs/domain/job_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// A member suggesting a role, scholarship or opening. An administrator reviews it before anyone sees it.
class SuggestJobScreen extends ConsumerStatefulWidget {
  const SuggestJobScreen({super.key});

  @override
  ConsumerState<SuggestJobScreen> createState() => _SuggestJobScreenState();
}

class _SuggestJobScreenState extends ConsumerState<SuggestJobScreen> {
  final _title = TextEditingController();
  final _company = TextEditingController();
  final _location = TextEditingController();
  final _link = TextEditingController();
  final _details = TextEditingController();
  String _type = suggestTypes.first;
  DateTime? _deadline;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _company, _location, _link, _details]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _titleError {
    final n = _title.text.trim().length;
    return n < 3 || n > 120 ? 'Give it a title of 3 to 120 characters' : null;
  }

  String? get _companyError => _company.text.trim().length < 2 ? 'Say who is offering it' : null;

  /// The link as it will be sent: a bare "example.com/apply" gets https:// in front, as on the web.
  String? get _linkToSend {
    final raw = _link.text.trim();
    if (raw.isEmpty) return null;
    return RegExp('^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(raw)
        ? raw
        : 'https://$raw';
  }

  String? get _linkError {
    final link = _linkToSend;
    if (link == null) return null;
    final uri = Uri.tryParse(link);
    final ok =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.contains('.');
    return ok ? null : 'Enter a web link, for example https://example.com/apply';
  }

  Future<void> _pickDeadline() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? today.add(const Duration(days: 14)),
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 730)),
      helpText: 'Closing date',
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _send() async {
    setState(() => _tried = true);
    if (_titleError != null || _companyError != null || _linkError != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref
          .read(jobsRepositoryProvider)
          .suggest(
            title: _title.text,
            company: _company.text,
            type: _type,
            location: _location.text,
            applyUrl: _linkToSend,
            deadline: _deadline,
            description: _details.text,
          );
      router.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: ToastContent('Thank you. An administrator will review it before it is shared.'),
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
    void changed(String _) => setState(() {});
    return FormPage(
      guard: [_title, _company, _location, _link, _details],
      title: 'Suggest an opportunity',
      subtitle: 'Jobs, internships, scholarships, volunteering or business openings. An administrator reviews it before the community sees it.',
      children: [
        TextField(
          controller: _title,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          onChanged: changed,
          decoration: InputDecoration(labelText: 'Title', errorText: _tried ? _titleError : null),
        ),
        TextField(
          controller: _company,
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: 'Offered by',
            hintText: 'Company or organisation',
            errorText: _tried ? _companyError : null,
          ),
        ),
        PickField<String>(
          label: 'Type',
          sheetTitle: 'Type',
          value: _type,
          selected: _type,
          options: [for (final t in suggestTypes) PickOption(t, t)],
          onPicked: (t) => setState(() => _type = t ?? _type),
        ),
        TextField(
          controller: _location,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Where (optional)',
            hintText: 'City, or Remote',
          ),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _link,
          keyboardType: TextInputType.url,
          autocorrect: false,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: 'Link to apply or learn more (optional)',
            hintText: 'https://',
            errorText: _tried ? _linkError : null,
          ),
        ),
        const SizedBox(height: Gap.md),
        InkWell(
          onTap: _pickDeadline,
          child: InputDecorator(
            isEmpty: _deadline == null,
            decoration: InputDecoration(
              labelText: 'Closing date (optional)',
              suffixIcon: _deadline == null
                  ? const Icon(Icons.calendar_today_outlined)
                  : IconButton(
                      tooltip: 'Remove closing date',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _deadline = null),
                    ),
            ),
            child: _deadline == null ? null : Text(Format.date(_deadline!)),
          ),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _details,
          minLines: 4,
          maxLines: 10,
          maxLength: 4000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Details (optional)',
            hintText: 'What it involves, who it suits, how to apply.',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: Gap.lg),
        FormError(_error),
        BusyButton(label: 'Send for review', busy: _busy, onPressed: _send),
      ],
    );
  }
}
