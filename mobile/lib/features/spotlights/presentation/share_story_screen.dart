import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/spotlights/data/spotlights_repository.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlights_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// A member sending in their own story. The institution's team reads it before anyone else can.
class ShareStoryScreen extends ConsumerStatefulWidget {
  const ShareStoryScreen({super.key});

  @override
  ConsumerState<ShareStoryScreen> createState() => _ShareStoryScreenState();
}

class _ShareStoryScreenState extends ConsumerState<ShareStoryScreen> {
  static const _minStory = 20;

  final _title = TextEditingController();
  final _story = TextEditingController();
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _story.dispose();
    super.dispose();
  }

  String? get _titleError => _title.text.trim().isEmpty ? 'Give your story a title' : null;

  String? get _storyError {
    final left = _minStory - _story.text.trim().length;
    return left > 0 ? 'Tell a little more: $left more characters at least' : null;
  }

  Future<void> _send() async {
    setState(() => _tried = true);
    if (_titleError != null || _storyError != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref.read(spotlightsRepositoryProvider).submit(title: _title.text, story: _story.text);
      ref.invalidate(mySpotlightsProvider);
      router.pop(true);
      messenger.showSnackBar(
        const SnackBar(
          content: ToastContent(
            'Thank you. The team will read it and let you know when it is published.',
          ),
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
      guard: [_title, _story],
      title: 'Share your story',
      subtitle:
          'A new job, an award, a business, community work: whatever you are proud of. '
          'The team reads every story before the community sees it.',
      children: [
        TextField(
          controller: _title,
          maxLength: 150,
          textCapitalization: TextCapitalization.sentences,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: 'Title',
            hintText: 'For example, From first job to founder',
            errorText: _tried ? _titleError : null,
          ),
        ),
        TextField(
          controller: _story,
          minLines: 8,
          maxLines: 20,
          maxLength: 5000,
          textCapitalization: TextCapitalization.sentences,
          keyboardType: TextInputType.multiline,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: 'Your story',
            hintText:
                'Where you started, what you do now, and who helped along the way. '
                'Leave a blank line between paragraphs.',
            alignLabelWithHint: true,
            errorText: _tried ? _storyError : null,
          ),
        ),
        const SizedBox(height: Gap.lg),
        FormError(_error),
        BusyButton(label: 'Send for review', busy: _busy, onPressed: _send),
      ],
    );
  }
}
