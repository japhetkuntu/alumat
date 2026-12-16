import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/auth_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class PendingScreen extends StatelessWidget {
  const PendingScreen({required this.institution, super.key});

  final InstitutionSummary institution;

  @override
  Widget build(BuildContext context) => Theme(
    data: buildAppTheme(primaryColorHex: institution.primaryColorHex),
    child: AuthPage(
      mark: InstitutionMark(institution: institution, size: 68),
      title: 'Waiting for approval',
      subtitle:
          '${institution.name} is reviewing your membership. '
          "We'll email you when you're approved, then you can sign in here.",
      action: FilledButton(onPressed: () => context.go(Routes.welcome), child: const Text('Done')),
      children: const [
        Panel(
          padding: EdgeInsets.fromLTRB(Gap.lg, 20, Gap.lg, 20),
          child: Column(
            children: [
              _Stage(_At.done, 'Your details are in', 'Nothing more to fill in.'),
              _Stage(_At.now, 'Your community checks them', 'Someone there confirms you belong.'),
              _Stage(
                _At.later,
                'You get an email',
                'Then sign in here and you are in.',
                last: true,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

enum _At { done, now, later }

/// One line of what happens next, joined to the one after it.
class _Stage extends StatelessWidget {
  const _Stage(this.at, this.title, this.detail, {this.last = false});

  final _At at;
  final String title;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (at) {
                    _At.done => primary,
                    _At.now => primary.withValues(alpha: 0.12),
                    _At.later => AppColors.muted,
                  },
                ),
                child: Icon(
                  switch (at) {
                    _At.done => Icons.check_rounded,
                    _At.now => Icons.hourglass_top_rounded,
                    _At.later => Icons.mail_outline_rounded,
                  },
                  size: 17,
                  color: switch (at) {
                    _At.done => theme.colorScheme.onPrimary,
                    _At.now => primary,
                    _At.later => AppColors.mutedForeground,
                  },
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: at == _At.done ? primary : AppColors.border,
                  ),
                ),
            ],
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 0 : Gap.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(detail, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
