import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class PendingScreen extends StatelessWidget {
  const PendingScreen({required this.institution, super.key});

  final InstitutionSummary institution;

  @override
  Widget build(BuildContext context) => FormPage(
    leading: Align(
      alignment: Alignment.centerLeft,
      child: InstitutionMark(institution: institution, size: 56),
    ),
    title: 'Waiting for approval',
    subtitle:
        '${institution.name} is reviewing your membership. '
        "We'll email you when you're approved, then you can sign in here.",
    children: [
      OutlinedButton(onPressed: () => context.go(Routes.welcome), child: const Text('Done')),
    ],
  );
}
