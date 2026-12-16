import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/reports/presentation/report_sheet.dart';
import 'package:alumunion_app/features/spotlights/domain/spotlight_models.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlight_card.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlights_providers.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlights_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// One story, in full.
class SpotlightScreen extends ConsumerWidget {
  const SpotlightScreen({required this.spotlightId, super.key});

  final String spotlightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spotlight = ref.watch(spotlightProvider(spotlightId));
    final me = ref.watch(sessionControllerProvider).value?.current?.member.id;
    final loaded = spotlight.value;
    // Only published stories by someone else can be reported; the member's own are theirs to keep.
    final canReport =
        loaded != null && loaded.isPublished && !loaded.isBirthday && loaded.memberId != me;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (canReport)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_horiz),
              onSelected: (_) => showReportSheet(
                context,
                heading: 'Report this story',
                target: (type: 'Spotlight', id: loaded.id, title: loaded.title),
              ),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'report', child: Text('Report story')),
              ],
            ),
        ],
      ),
      body: switch (spotlight) {
        AsyncValue(:final value?) => _SpotlightView(spotlight: value, mine: value.memberId == me),
        AsyncValue(:final error?) => ErrorState(
          error: error,
          title: error is ApiException && error.statusCode == 404
              ? 'This story is no longer here'
              : "This story couldn't load",
          onRetry: () => ref.invalidate(spotlightProvider(spotlightId)),
        ),
        _ => const _StorySkeleton(),
      },
    );
  }
}

class _SpotlightView extends StatelessWidget {
  const _SpotlightView({required this.spotlight, required this.mine});

  final Spotlight spotlight;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = spotlight.imageUrl;
    final month = spotlight.featuredMonth;
    final (label, tone, note) = spotlightStatus(spotlight);
    return ListView(
      padding: const EdgeInsets.only(bottom: Gap.xxl),
      children: [
        if (mine && !spotlight.isPublished)
          Container(
            margin: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
            padding: const EdgeInsets.all(Gap.md),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              color: AppColors.surface,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tag(label, tone: tone),
                const SizedBox(height: Gap.sm),
                Text(note, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        if (image != null && image.isNotEmpty)
          Semantics(
            button: true,
            label: 'See the photo',
            child: SpotlightPhoto(
              url: image,
              onTap: () => openGallery(context, [GalleryPhoto(image)], title: spotlight.title),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.xs,
                children: [
                  if (spotlight.isBirthday) const Tag('Birthday', tone: TagTone.brand),
                  if (spotlight.isFeatured) const Tag('Featured', tone: TagTone.brand),
                  if (month != null) Tag('Spotlight for ${featuredMonthLabel(month)}'),
                ],
              ),
              if (spotlight.isBirthday || spotlight.isFeatured || month != null)
                const SizedBox(height: Gap.sm),
              Text(spotlight.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: Gap.lg),
              SpotlightPeople(spotlight: spotlight, size: 44),
              if (spotlight.coCelebrants.isNotEmpty) ...[
                const SizedBox(height: Gap.sm),
                Text(
                  spotlight.people.map((p) => p.name).join(', '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: Gap.lg),
              for (final p in spotlight.paragraphs) ...[
                SelectableText(p, style: theme.textTheme.bodyLarge),
                const SizedBox(height: Gap.md),
              ],
              Text('Shared ${Format.date(spotlight.createdAt)}', style: theme.textTheme.labelSmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _StorySkeleton extends StatelessWidget {
  const _StorySkeleton();

  @override
  Widget build(BuildContext context) => SkeletonScope(
    caption: const LoadingCaption(Loading.story),
    label: 'Loading story',
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Skeleton(height: double.infinity),
        ),
        Padding(
          padding: EdgeInsets.all(Gap.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Skeleton(width: 260, height: 24),
              SizedBox(height: Gap.lg),
              Skeleton(width: 160),
              SizedBox(height: Gap.lg),
              Skeleton(),
              SizedBox(height: Gap.xs),
              Skeleton(),
              SizedBox(height: Gap.xs),
              Skeleton(width: 220),
            ],
          ),
        ),
      ],
    ),
  );
}
