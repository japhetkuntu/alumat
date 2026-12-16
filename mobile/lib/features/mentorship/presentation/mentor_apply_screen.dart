import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/pick_field.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/mentorship/domain/mentorship_models.dart';
import 'package:alumunion_app/features/mentorship/presentation/mentorship_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Applies to mentor, or sends a declined application again with its details filled in.
class MentorApplyScreen extends ConsumerStatefulWidget {
  const MentorApplyScreen({super.key});

  @override
  ConsumerState<MentorApplyScreen> createState() => _MentorApplyScreenState();
}

class _MentorApplyScreenState extends ConsumerState<MentorApplyScreen> {
  late final MentorProfile? _previous = ref.read(myMentorProfileProvider).value;
  late final _area = TextEditingController(text: _previous?.area ?? '');
  late final _bio = TextEditingController(text: _previous?.bio ?? '');
  late final _linkedIn = TextEditingController(text: _previous?.contactLinkedInUrl ?? '');
  late final _phone = TextEditingController(text: _previous?.contactPhoneNumber ?? '');
  late int _max = _previous?.maxMentees ?? 3;
  bool _tried = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_area, _bio, _linkedIn, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _areaError {
    final n = _area.text.trim().length;
    return n < mentorAreaMin || n > mentorAreaMax
        ? 'Say what you can help with, in a few words'
        : null;
  }

  /// A bare "linkedin.com/in/…" gets https:// in front.
  String get _linkToSend {
    final raw = _linkedIn.text.trim();
    if (raw.isEmpty) return '';
    return RegExp('^https?://', caseSensitive: false).hasMatch(raw) ? raw : 'https://$raw';
  }

  String? get _linkError {
    final link = _linkToSend;
    if (link.isEmpty) return null;
    final uri = Uri.tryParse(link);
    return uri != null && uri.host.contains('.')
        ? null
        : 'Enter a web link, for example linkedin.com/in/your-name';
  }

  Future<void> _send() async {
    setState(() => _tried = true);
    if (_areaError != null || _linkError != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref
          .read(mentorshipActionsProvider)
          .apply(
            area: _area.text,
            bio: _bio.text,
            maxMentees: _max,
            linkedInUrl: _linkToSend,
            phone: _phone.text,
          );
      router.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: ToastContent("Sent for review. You'll be told once it's approved."),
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
    final again = _previous?.isRejected ?? false;
    return FormPage(
      guard: [_area, _bio, _linkedIn, _phone],
      title: again ? 'Update your mentor profile' : 'Become a mentor',
      subtitle: again
          ? 'Your last application was not approved. Change what you need and send it again.'
          : 'Tell members what you can help with. An administrator reviews your profile before it goes live.',
      children: [
        TextField(
          controller: _area,
          maxLength: mentorAreaMax,
          textCapitalization: TextCapitalization.sentences,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: 'Area you can help with',
            hintText: 'For example, mine planning, or starting a business',
            errorText: _tried ? _areaError : null,
          ),
        ),
        TextField(
          controller: _bio,
          minLines: 4,
          maxLines: 8,
          maxLength: mentorTextMax,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'About you (optional)',
            hintText: 'Your experience, and the kind of help you can give.',
            alignLabelWithHint: true,
          ),
        ),
        PickField<int>(
          label: 'Most mentees at a time',
          sheetTitle: 'Most mentees at a time',
          value: '$_max',
          selected: _max,
          options: [for (var i = 1; i <= mentorMaxMenteesLimit; i++) PickOption(i, '$i')],
          onPicked: (v) => setState(() => _max = v ?? _max),
        ),
        const SizedBox(height: Gap.lg),
        Text(
          'Contact details go only to mentees you accept.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _linkedIn,
          keyboardType: TextInputType.url,
          autocorrect: false,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: 'LinkedIn profile (optional)',
            hintText: 'linkedin.com/in/your-name',
            errorText: _tried ? _linkError : null,
          ),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Phone number (optional)'),
        ),
        const SizedBox(height: Gap.lg),
        FormError(_error),
        BusyButton(label: again ? 'Send again' : 'Send for review', busy: _busy, onPressed: _send),
      ],
    );
  }
}
