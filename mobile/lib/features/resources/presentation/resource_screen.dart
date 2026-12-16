import 'dart:async';

import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/link_target.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/resources/data/resources_repository.dart';
import 'package:alumunion_app/features/resources/domain/resource_models.dart';
import 'package:alumunion_app/features/resources/presentation/resource_tile.dart';
import 'package:alumunion_app/features/resources/presentation/resources_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ResourceScreen extends ConsumerWidget {
  const ResourceScreen({required this.resourceId, super.key});

  final String resourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resource = ref.watch(resourceProvider(resourceId));
    final loaded = resource.value;
    return Scaffold(
      appBar: AppBar(),
      body: switch (resource) {
        AsyncValue(:final value?) => _ResourceView(resource: value),
        AsyncValue(:final error?) => ErrorState(
          error: error,
          title: error is ApiException && error.statusCode == 404
              ? 'This resource is no longer here'
              : "This resource couldn't load",
          onRetry: () => ref.invalidate(resourceProvider(resourceId)),
        ),
        _ => const _ResourceSkeleton(),
      },
      bottomNavigationBar: loaded == null ? null : _OpenBar(resource: loaded),
    );
  }
}

class _ResourceView extends StatelessWidget {
  const _ResourceView({required this.resource});

  final Resource resource;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = resource;
    final description = r.description?.trim() ?? '';
    final usage = usageOf(r);
    final banner = r.bannerImageUrl ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            if (r.category.isNotEmpty) Tag(r.category),
            if ((r.communityName ?? '').isNotEmpty) Tag(r.communityName!, tone: TagTone.brand),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Text(r.title, style: theme.textTheme.headlineSmall),
        if (banner.isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: CachedNetworkImage(
              imageUrl: banner,
              fit: BoxFit.cover,
              placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
              errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
            ),
          ),
        ],
        const SizedBox(height: Gap.lg),
        _Fact(icon: r.kind.icon, text: r.kind.label),
        _Fact(icon: Icons.calendar_today_outlined, text: 'Added ${Format.date(r.createdAt)}'),
        if (usage != null) _Fact(icon: Icons.bar_chart, text: usage),
        if ((r.communityName ?? '').isNotEmpty)
          _Fact(
            icon: Icons.lock_outline,
            text: 'Shared in ${r.communityName}. Only its members can see it.',
          ),
        if (r.uri != null) _Fact(icon: Icons.public, text: r.uri!.host),
        const SizedBox(height: Gap.lg),
        Semantics(
          header: true,
          child: Text('About this resource', style: theme.textTheme.titleMedium),
        ),
        const SizedBox(height: Gap.sm),
        if (description.isEmpty)
          Text(
            'No description was added.',
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
          )
        else if (description.contains('<'))
          HtmlBody(description)
        else
          Text(description, style: theme.textTheme.bodyLarge),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.mutedForeground),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}

/// Opens the file or link in the browser and counts it, the way the web does.
class _OpenBar extends ConsumerWidget {
  const _OpenBar({required this.resource});

  final Resource resource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uri = resource.uri;
    final content = uri == null
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.sm),
            child: Text(
              'There is nothing to open yet. Ask your community office.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.mutedForeground),
            ),
          )
        : FilledButton.icon(
            onPressed: () {
              // Only a count: the member still gets the file if it fails.
              unawaited(
                ref.read(resourcesRepositoryProvider).countOpen(resource.id).catchError((_) {}),
              );
              openLink(
                context,
                uri,
                title: resource.title,
                kind: switch (resource.kind) {
                  ResourceKind.pdf => LinkKind.pdf,
                  ResourceKind.image => LinkKind.image,
                  _ => null,
                },
              );
            },
            icon: Icon(resource.kind.icon, size: 18),
            label: Text(resource.kind.action),
          );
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

class _ResourceSkeleton extends StatelessWidget {
  const _ResourceSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(Gap.page),
    child: SkeletonScope(
      caption: LoadingCaption(Loading.resource),
      label: 'Loading resource',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(width: 80, height: 18),
          SizedBox(height: Gap.md),
          Skeleton(width: 300, height: 26),
          SizedBox(height: Gap.xl),
          Skeleton(height: 180),
          SizedBox(height: Gap.xl),
          Skeleton(width: 200),
          SizedBox(height: Gap.sm),
          Skeleton(),
          SizedBox(height: Gap.sm),
          Skeleton(width: 240),
        ],
      ),
    ),
  );
}
