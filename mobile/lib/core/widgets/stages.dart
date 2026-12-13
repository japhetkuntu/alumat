import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:material_ui/material_ui.dart';

/// The steps an order or request goes through, with the ones done ticked. [current] is -1 before any.
class StageList extends StatelessWidget {
  const StageList({required this.stages, required this.current, super.key});

  final List<String> stages;
  final int current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < stages.length; i++)
          Semantics(
            container: true,
            label: [
              'Step ${i + 1} of ${stages.length}: ${stages[i]}',
              if (i < current || (i == current && i == stages.length - 1)) 'done',
              if (i == current && i < stages.length - 1) 'now',
            ].join(', '),
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i <= current ? primary : AppColors.surface,
                      border: Border.all(color: i <= current ? primary : AppColors.borderEmphasis),
                    ),
                    child: i < current || (i == current && i == stages.length - 1)
                        ? Icon(Icons.check, size: 14, color: foregroundOn(primary))
                        : Text(
                            '${i + 1}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: i == current
                                  ? foregroundOn(primary)
                                  : AppColors.mutedForeground,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      stages[i],
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: i == current ? FontWeight.w600 : null,
                        color: i > current ? AppColors.mutedForeground : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One entry in what the institution has done: the step or "Update", when, their note, who, and any file.
class UpdateRow extends StatelessWidget {
  const UpdateRow({
    required this.title,
    required this.when,
    this.note,
    this.by,
    this.attachment,
    super.key,
  });

  final String title;
  final DateTime when;
  final String? note;
  final String? by;
  final String? attachment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(
                  text: '  ${Format.date(when)}',
                  style: const TextStyle(color: AppColors.mutedForeground),
                ),
              ],
            ),
            style: theme.textTheme.bodyMedium,
          ),
          if (note != null && note!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(note!, style: theme.textTheme.bodyMedium),
            ),
          if (by != null && by!.isNotEmpty) Text(by!, style: theme.textTheme.bodySmall),
          if (attachment != null && attachment!.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
              onPressed: () => openLink(context, Uri.parse(attachment!), title: title),
              child: const Text('View attachment'),
            ),
        ],
      ),
    );
  }
}
