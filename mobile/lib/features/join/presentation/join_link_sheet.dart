import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/features/join/data/community_directory.dart';
import 'package:alumunion_app/features/join/join_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for an institution's sign-up link and opens its sign-up. For communities that aren't
/// listed in the app's search, and until universal links open the app by themselves.
void showJoinLinkSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _JoinLinkSheet(onOpen: (location) => context.push(location)),
);

class _JoinLinkSheet extends ConsumerStatefulWidget {
  const _JoinLinkSheet({required this.onOpen});

  final void Function(String location) onOpen;

  @override
  ConsumerState<_JoinLinkSheet> createState() => _JoinLinkSheetState();
}

class _JoinLinkSheetState extends ConsumerState<_JoinLinkSheet> {
  final _link = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    if (!mounted || text == null || text.isEmpty) return;
    _link.text = text;
    setState(() => _error = null);
  }

  Future<void> _open() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    final String? location;
    try {
      location = await findAppLocationForText(
        _link.text,
        ref.read(appConfigProvider),
        ref.read(domainOwnerProvider),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
    if (!mounted) return;
    if (location == null || !location.startsWith('/join/')) {
      setState(
        () =>
            _error = "That isn't a sign-up link we know. Copy the whole link from your community.",
      );
      return;
    }
    Navigator.pop(context);
    widget.onOpen(location);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Joining a community', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text(
              'Use the sign-up link your community shared with you, in an email, a message, on '
              'its website or at an event. Open it on this phone, or copy it and paste it here.',
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _link,
              enabled: !_checking,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _open(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: 'Sign-up link',
                fillColor: AppColors.muted,
                suffixIcon: TextButton(onPressed: _paste, child: const Text('Paste')),
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _checking ? null : _open,
              child: Text(_checking ? 'Checking the link' : 'Continue'),
            ),
          ],
        ),
      ),
    ),
  );
}
