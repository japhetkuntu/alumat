import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/jobs/domain/job_models.dart';
import 'package:alumunion_app/features/jobs/presentation/job_tile.dart';
import 'package:alumunion_app/features/jobs/presentation/jobs_providers.dart';
import 'package:alumunion_app/features/reports/presentation/report_sheet.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class JobScreen extends ConsumerWidget {
  const JobScreen({required this.jobId, super.key});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(jobProvider(jobId));
    final loaded = job.value;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (loaded != null)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_horiz),
              onSelected: (_) => showReportSheet(
                context,
                heading: 'Report this job',
                target: (type: 'Job', id: loaded.id, title: loaded.title),
              ),
              itemBuilder: (_) => const [PopupMenuItem(value: 'report', child: Text('Report job'))],
            ),
        ],
      ),
      body: switch (job) {
        AsyncValue(:final value?) => _JobView(job: value),
        AsyncValue(:final error?) => ErrorState(
          error: error,
          title: error is ApiException && error.statusCode == 404
              ? 'This job is no longer here'
              : "This job couldn't load",
          onRetry: () => ref.invalidate(jobProvider(jobId)),
        ),
        _ => const _JobSkeleton(),
      },
      bottomNavigationBar: loaded == null ? null : _ApplyBar(job: loaded),
    );
  }
}

class _JobView extends StatelessWidget {
  const _JobView({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final closing = closingOf(job);
    final description = job.description?.trim() ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            if (job.type.isNotEmpty) Tag(job.type),
            if ((job.communityName ?? '').isNotEmpty) Tag(job.communityName!, tone: TagTone.brand),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Text(job.title, style: theme.textTheme.headlineSmall),
        if (job.company.isNotEmpty) ...[
          const SizedBox(height: Gap.xs),
          Text(
            job.company,
            style: theme.textTheme.titleMedium?.copyWith(color: AppColors.mutedForeground),
          ),
        ],
        if (job.bannerImageUrl != null && job.bannerImageUrl!.isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: CachedNetworkImage(
              imageUrl: job.bannerImageUrl!,
              fit: BoxFit.cover,
              placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
              errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
            ),
          ),
        ],
        const SizedBox(height: Gap.lg),
        if (job.location.isNotEmpty) _Fact(icon: Icons.place_outlined, text: job.location),
        _Fact(icon: Icons.calendar_today_outlined, text: 'Posted ${Format.date(job.createdAt)}'),
        if (closing != null)
          _Fact(
            icon: Icons.schedule,
            text: closing.tone == TagTone.neutral
                ? closing.text
                : '${closing.text} · ${Format.date(job.deadline!)}',
            tone: closing.tone,
          ),
        const SizedBox(height: Gap.lg),
        Semantics(
          header: true,
          child: Text('About the opportunity', style: theme.textTheme.titleMedium),
        ),
        const SizedBox(height: Gap.sm),
        if (description.isEmpty)
          Text(
            'No details were added. Use the link to learn more, or ask your community office.',
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
          )
        else
          HtmlBody(description),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, this.tone = TagTone.neutral});

  final IconData icon;
  final String text;
  final TagTone tone;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      TagTone.danger => AppColors.destructive,
      TagTone.warning => AppColors.warningForeground,
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.mutedForeground),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: color,
                fontWeight: color == null ? FontWeight.w500 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Apply, or why the member can't from here.
class _ApplyBar extends StatelessWidget {
  const _ApplyBar({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    final closed = (job.daysLeft() ?? 0) < 0;
    final uri = job.applyUri;
    final Widget content;
    if (closed) {
      content = const _Note('Applications have closed.');
    } else if (uri != null) {
      content = FilledButton(
        onPressed: () => openLink(context, uri, title: 'Apply: ${job.title}'),
        child: const Text('Apply'),
      );
    } else {
      content = const _Note('No link to apply. Ask your community office for details.');
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.md),
          child: content,
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Gap.sm),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
    ),
  );
}

class _JobSkeleton extends StatelessWidget {
  const _JobSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(Gap.page),
    child: SkeletonScope(
      caption: LoadingCaption(Loading.job),
      label: 'Loading job',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(width: 80, height: 18),
          SizedBox(height: Gap.md),
          Skeleton(width: 300, height: 26),
          SizedBox(height: Gap.sm),
          Skeleton(width: 180, height: 18),
          SizedBox(height: Gap.xl),
          Skeleton(width: 220),
          SizedBox(height: Gap.sm),
          Skeleton(width: 200),
          SizedBox(height: Gap.xl),
          Skeleton(),
          SizedBox(height: Gap.sm),
          Skeleton(),
          SizedBox(height: Gap.sm),
          Skeleton(width: 240),
        ],
      ),
    ),
  );
}
