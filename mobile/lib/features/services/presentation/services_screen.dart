import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/text/plain_text.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/services/domain/service_models.dart';
import 'package:alumunion_app/features/services/presentation/services_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Documents and other things the institution does on request: transcripts, letters, verifications.
class ServicesScreen extends ConsumerWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final services = ref.watch(serviceTypesProvider);
    Future<void> refresh() async {
      ref.invalidate(serviceTypesProvider);
      await ref.read(serviceTypesProvider.future);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Services'),
        actions: [
          TextButton(
            onPressed: () => context.push(Routes.serviceRequests),
            child: const Text('Your requests'),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (services) {
          AsyncValue(:final value?) when value.items.isEmpty => ListView(
            children: const [
              EmptyState(
                icon: Icons.description_outlined,
                title: 'No services yet',
                message: 'When your institution offers services such as transcripts or letters, you can request and pay for them here.',
              ),
            ],
          ),
          AsyncValue(:final value?) => ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xl),
            children: [
              Text(
                'Fill in a short form, pay, and follow each step until it is done.',
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
              const SizedBox(height: Gap.lg),
              PanelList(
                children: [
                  for (final s in value.items)
                    _ServiceTile(service: s, onTap: () => context.push(Routes.service(s.id))),
                ],
              ),
              LoadMoreFooter(
                list: value,
                onLoadMore: () => ref.read(serviceTypesProvider.notifier).loadMore(),
              ),
            ],
          ),
          AsyncValue(:final error?) => ListView(
            children: [ErrorState(error: error, onRetry: refresh, title: "Services couldn't load")],
          ),
          _ => ListView(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xs),
            physics: const NeverScrollableScrollPhysics(),
            children: const [
              SkeletonScope(
                label: 'Loading services',
                child: PanelList(
                  children: [
                    SkeletonRow(leadingSize: 56),
                    SkeletonRow(leadingSize: 56),
                    SkeletonRow(leadingSize: 56),
                  ],
                ),
              ),
            ],
          ),
        },
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service, required this.onTap});

  final ServiceType service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = plainText(service.description);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(dimension: 56, child: ServiceImage(url: service.imageUrl)),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(service.name, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    Format.money(service.price),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: Gap.xs),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: Gap.sm),
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.chevron_right, color: AppColors.mutedForeground),
            ),
          ],
        ),
      ),
    );
  }
}

/// A service's photo, or a plain document mark when it has none.
class ServiceImage extends StatelessWidget {
  const ServiceImage({required this.url, super.key});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final mark = ColoredBox(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
      child: Center(
        child: Icon(Icons.description_outlined, color: Theme.of(context).colorScheme.primary),
      ),
    );
    if (url == null || url!.isEmpty) return mark;
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
      errorWidget: (_, _, _) => mark,
    );
  }
}
