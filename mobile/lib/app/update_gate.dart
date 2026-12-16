import 'dart:async';
import 'dart:io';

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/brand_mark.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// An update the member has to install before the app can be used.
@immutable
class RequiredUpdate {
  const RequiredUpdate({this.storeUrl});

  final Uri? storeUrl;
}

/// Whether [installed] is an older version than [minimum]. Versions are dotted numbers; anything
/// that can't be read as one is never "older", so a typo on the server locks nobody out.
bool isOlderVersion(String installed, String minimum) {
  List<int>? parts(String v) {
    final out = v.split('+').first.split('.').map(int.tryParse).toList();
    return out.contains(null) ? null : out.cast<int>();
  }

  final a = parts(installed);
  final b = parts(minimum);
  if (a == null || b == null) return false;
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}

/// Asks the server whether this build is too old. Null means carry on, including when offline or
/// when anything about the check fails.
final updateCheckProvider = Provider<Future<RequiredUpdate?> Function()>((ref) {
  return () async {
    try {
      final installed = (await PackageInfo.fromPlatform()).version;
      final data = await apiCall(
        () => ref
            .read(platformClientProvider)
            .get<dynamic>(
              'app/version',
              queryParameters: {'platform': Platform.isIOS ? 'ios' : 'android'},
            ),
        asMap,
      );
      final minimum = data['minimumVersion'];
      if (minimum is! String || !isOlderVersion(installed, minimum)) return null;
      final url = data['storeUrl'];
      return RequiredUpdate(storeUrl: url is String ? Uri.tryParse(url) : null);
    } on Object {
      return null;
    }
  };
});

/// Covers the app with an update screen when the server says this version no longer works. Checked
/// on launch and each time the app comes back to the front.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> {
  late final AppLifecycleListener _lifecycle;
  RequiredUpdate? _required;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    unawaited(_check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final result = await ref.read(updateCheckProvider)();
    if (mounted) setState(() => _required = result);
  }

  @override
  Widget build(BuildContext context) {
    final update = _required;
    return update == null ? widget.child : UpdateScreen(update: update);
  }
}

class UpdateScreen extends StatelessWidget {
  const UpdateScreen({required this.update, super.key});

  final RequiredUpdate update;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = update.storeUrl;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.page),
            child: Column(
              children: [
                BrandMark(size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: Gap.xl),
                Text(
                  'Time to update AlumUnion',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: Gap.sm),
                Text(
                  url == null
                      ? 'This version no longer works. Update the app from your app store to carry on.'
                      : 'This version no longer works. It takes a minute, and you will stay signed in.',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                if (url != null) ...[
                  const SizedBox(height: Gap.xl),
                  FilledButton(
                    onPressed: () =>
                        unawaited(launchUrl(url, mode: LaunchMode.externalApplication)),
                    child: const Text('Update'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
