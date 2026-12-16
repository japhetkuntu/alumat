import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/pick_field.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/forum/data/forum_repository.dart';
import 'package:alumunion_app/features/forum/domain/forum_models.dart';
import 'package:alumunion_app/features/forum/presentation/forum_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class NewThreadScreen extends ConsumerStatefulWidget {
  const NewThreadScreen({this.categoryId, this.communityId, super.key});

  /// The category the member was looking at, to start in.
  final String? categoryId;

  /// The group the thread is for, when started from a group's page. Only its members see it.
  final String? communityId;

  @override
  ConsumerState<NewThreadScreen> createState() => _NewThreadScreenState();
}

class _NewThreadScreenState extends ConsumerState<NewThreadScreen> {
  static const _maxTitle = 150;

  final _title = TextEditingController();
  final _details = TextEditingController();
  late String? _categoryId = widget.categoryId;
  bool _busy = false;
  String? _error;
  bool _tried = false;

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  String? get _titleError =>
      _title.text.trim().length < 3 ? 'Give it a title of at least 3 characters' : null;
  String? get _detailsError => _details.text.trim().length < 3 ? 'Add a few words of detail' : null;

  Future<void> _post(List<ForumCategory> categories) async {
    setState(() => _tried = true);
    if (_titleError != null || _detailsError != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      final thread = await ref
          .read(forumRepositoryProvider)
          .createThread(
            title: _title.text,
            content: _details.text,
            categoryId: _categoryId ?? categories.firstOrNull?.id,
            communityId: widget.communityId,
          );
      ref.invalidate(threadListProvider);
      unawaited(router.pushReplacement(Routes.forumThread(thread.id)));
      messenger.showSnackBar(const SnackBar(content: ToastContent('Thread posted.')));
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
    final categories = ref.watch(forumCategoriesProvider).value ?? const [];
    final selected =
        categories.where((c) => c.id == _categoryId).firstOrNull ?? categories.firstOrNull;

    return FormPage(
      guard: [_title, _details],
      title: widget.communityId == null ? 'Start a thread' : 'Start a discussion',
      subtitle: widget.communityId == null
          ? 'Ask a question or start a conversation with your community.'
          : 'Only members of this group see it.',
      children: [
        Text('Not sure how to begin?', style: theme.textTheme.labelMedium),
        const SizedBox(height: Gap.sm),
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.sm,
          children: [
            for (final s in threadStarters)
              ActionChip(
                label: Text(s.label),
                onPressed: () {
                  // Only into an empty title: never over what the member wrote.
                  if (_title.text.trim().isNotEmpty) return;
                  _title
                    ..text = s.title
                    ..selection = TextSelection.collapsed(offset: s.title.length);
                  setState(() {});
                },
              ),
          ],
        ),
        const SizedBox(height: Gap.xl),
        if (categories.isNotEmpty)
          PickField<String>(
            label: 'Category',
            sheetTitle: 'Category',
            value: selected?.name,
            selected: selected?.id,
            options: [for (final c in categories) PickOption(c.id, c.name)],
            onPicked: (id) => setState(() => _categoryId = id),
          ),
        TextField(
          controller: _title,
          maxLength: _maxTitle,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Title',
            hintText: 'What would you like to discuss?',
            errorText: _tried ? _titleError : null,
          ),
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _details,
          minLines: 6,
          maxLines: 14,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Details',
            hintText: 'Share the details, and what kind of answer would help.',
            alignLabelWithHint: true,
            errorText: _tried ? _detailsError : null,
          ),
        ),
        const SizedBox(height: Gap.xl),
        FormError(_error),
        BusyButton(label: 'Post thread', busy: _busy, onPressed: () => _post(categories)),
      ],
    );
  }
}
