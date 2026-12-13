import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/jobs/domain/job_models.dart';
import 'package:material_ui/material_ui.dart';

/// When a job closes, in plain words, and how urgent that is.
({String text, TagTone tone})? closingOf(Job job, {DateTime? now}) {
  final days = job.daysLeft(now: now);
  if (days == null) return null;
  if (days < 0) return (text: 'Closed', tone: TagTone.danger);
  if (days == 0) return (text: 'Closes today', tone: TagTone.danger);
  if (days <= 7) {
    return (text: 'Closes in $days ${days == 1 ? 'day' : 'days'}', tone: TagTone.warning);
  }
  return (text: 'Closes ${Format.date(job.deadline!, now: now)}', tone: TagTone.neutral);
}

/// One opening in the board: what it is, who offers it, where, and when it closes.
class JobTile extends StatelessWidget {
  const JobTile({required this.job, required this.onTap, super.key});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final closing = closingOf(job);
    final tags = [
      if (job.type.isNotEmpty) Tag(job.type),
      if ((job.communityName ?? '').isNotEmpty) Tag(job.communityName!, tone: TagTone.brand),
      if (closing != null && closing.tone != TagTone.neutral) Tag(closing.text, tone: closing.tone),
    ];
    final where = [
      if (job.company.isNotEmpty) job.company,
      if (job.location.isNotEmpty) job.location,
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tags.isNotEmpty) ...[
              Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: tags),
              const SizedBox(height: Gap.xs),
            ],
            Text(job.title, style: theme.textTheme.titleSmall),
            if (where.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                where,
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
            ],
            if (job.excerpt.isNotEmpty) ...[
              const SizedBox(height: Gap.xs),
              Text(
                job.excerpt,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: Gap.xs),
            Text(
              [
                'Posted ${Format.ago(job.createdAt)}',
                if (closing != null && closing.tone == TagTone.neutral) closing.text,
              ].join(' · '),
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
