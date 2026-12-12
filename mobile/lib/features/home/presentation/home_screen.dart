import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Phase 0 home: proves who is signed in, and where. The dashboard arrives in phase 1.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).value?.current;
    if (session == null) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            InstitutionMark(institution: session.institution, size: 32),
            const SizedBox(width: 12),
            Expanded(child: Text(session.institution.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hello, ${session.member.firstName}', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'Your dashboard, dues and events will show here in the next update.',
            style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
          ),
        ],
      ),
    );
  }
}
