import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/lock/app_lock.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/profile/data/profile_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institution = ref.watch(sessionControllerProvider).value?.current?.institution;
    void openWeb(String path, String title) {
      if (institution == null) return;
      openLink(
        context,
        ref.read(appConfigProvider).institutionWebUrl(institution.slug, path),
        title: title,
      );
    }

    Widget row(String title, VoidCallback onTap, {String? subtitle}) => ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
        children: [
          PanelList(
            children: [
              row('Notifications', () => context.push(Routes.notificationSettings)),
              row('Change password', () => context.push(Routes.changePassword)),
              row('Blocked members', () => context.push(Routes.blockedMembers)),
            ],
          ),
          const _AppLockRow(),
          const SizedBox(height: Gap.xl),
          PanelList(
            children: [
              row('Terms of use', () => openWeb('terms', 'Terms of use')),
              row('Privacy policy', () => openWeb('privacy', 'Privacy policy')),
            ],
          ),
          const SizedBox(height: Gap.xl),
          PanelList(
            children: [
              ListTile(
                title: const Text('Delete account', style: TextStyle(color: AppColors.destructive)),
                subtitle: institution == null ? null : Text('Your account in ${institution.name}'),
                onTap: () => context.push(Routes.deleteAccount),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The switch for the app lock. Left out on a phone with no Face ID, fingerprint or passcode.
class _AppLockRow extends ConsumerWidget {
  const _AppLockRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final method = ref.watch(appLockMethodProvider).value;
    if (method == null) return const SizedBox.shrink();
    final enabled = ref.watch(appLockEnabledProvider).value ?? false;
    return Padding(
      padding: const EdgeInsets.only(top: Gap.xl),
      child: PanelList(
        children: [
          SwitchListTile.adaptive(
            title: const Text('App lock'),
            subtitle: Text('Ask for your $method when you open the app'),
            value: enabled,
            onChanged: (on) => ref.read(appLockEnabledProvider.notifier).change(enabled: on),
          ),
        ],
      ),
    );
  }
}

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final error = switch ((_current.text, _next.text, _again.text)) {
      ('', _, _) => 'Enter your current password.',
      (_, final n, _) when n.length < 8 => 'Use at least 8 characters for the new password.',
      (_, final n, final a) when n != a => "The new passwords don't match.",
      _ => null,
    };
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .changePassword(current: _current.text, next: _next.text);
      confirmHaptic();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: ToastContent('Password changed')));
        context.pop();
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = ApiException.messageFor(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final community = ref.watch(sessionControllerProvider).value?.current?.institution.name;
    InputDecoration label(String text) => InputDecoration(labelText: text);
    return FormPage(
      title: 'Change password',
      subtitle: community == null ? null : 'For your account in $community.',
      children: [
        TextField(
          controller: _current,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: label('Current password'),
        ),
        const SizedBox(height: Gap.lg),
        TextField(
          controller: _next,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: label('New password'),
        ),
        const SizedBox(height: Gap.lg),
        TextField(
          controller: _again,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: label('New password again'),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: Gap.lg),
          Text(_error!, style: const TextStyle(color: AppColors.destructive)),
        ],
        const SizedBox(height: Gap.xl),
        BusyButton(label: 'Change password', busy: _busy, onPressed: _submit),
      ],
    );
  }
}

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _confirm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).deleteAccount();
      await ref.read(sessionControllerProvider.notifier).signOutCurrent(remember: false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: ToastContent('Your account has been deleted.')));
        context.go(Routes.home);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = ApiException.messageFor(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final community =
        ref.watch(sessionControllerProvider).value?.current?.institution.name ?? 'this community';
    final ready = _confirm.text.trim() == 'DELETE';
    Widget point(String text) => Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 9, right: Gap.md),
            child: SizedBox.square(dimension: 4, child: ColoredBox(color: AppColors.foreground)),
          ),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );

    return FormPage(
      title: 'Delete your account',
      subtitle: 'This closes your account in $community. It cannot be undone.',
      children: [
        point('Your profile, photo and contact details are removed.'),
        point('You leave the directory, and any monthly gift stops.'),
        point('Forum posts and class notes you wrote stay, shown as from a former member.'),
        point(
          'Records of payments you made are kept for the community’s accounts, '
          'without your name or contact details.',
        ),
        point('Your accounts in other communities are not affected.'),
        const SizedBox(height: Gap.xl),
        TextField(
          controller: _confirm,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
        ),
        if (_error != null) ...[
          const SizedBox(height: Gap.lg),
          Text(_error!, style: const TextStyle(color: AppColors.destructive)),
        ],
        const SizedBox(height: Gap.xl),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.destructive,
            foregroundColor: Colors.white,
          ),
          onPressed: ready && !_busy ? _delete : null,
          child: _busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Delete my account'),
        ),
      ],
    );
  }
}
