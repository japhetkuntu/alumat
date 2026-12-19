import 'dart:async';

import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/contact_button.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/photo_header.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/businesses/domain/business_models.dart';
import 'package:alumunion_app/features/businesses/presentation/business_widgets.dart';
import 'package:alumunion_app/features/businesses/presentation/businesses_providers.dart';
import 'package:alumunion_app/features/reports/presentation/report_sheet.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class BusinessScreen extends ConsumerWidget {
  const BusinessScreen({required this.businessId, super.key});

  final String businessId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(businessProvider(businessId))) {
        AsyncValue(:final value?) => _BusinessView(business: value),
        AsyncValue(:final error?) => Scaffold(
          appBar: AppBar(),
          body: ErrorState(
            error: error,
            title: error is ApiException && error.statusCode == 404
                ? 'This business is no longer listed'
                : "This business couldn't load",
            onRetry: () => ref.invalidate(businessProvider(businessId)),
          ),
        ),
        _ => Scaffold(
          appBar: AppBar(),
          body: const SkeletonScope(
            caption: LoadingCaption(Loading.business),
            label: 'Loading business',
            child: Padding(
              padding: EdgeInsets.all(Gap.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(height: 64, width: 64),
                  SizedBox(height: Gap.lg),
                  Skeleton(width: 220, height: 22),
                  SizedBox(height: Gap.sm),
                  Skeleton(width: 140),
                  SizedBox(height: Gap.xl),
                  Skeleton(),
                  SizedBox(height: Gap.sm),
                  Skeleton(),
                ],
              ),
            ),
          ),
        ),
      };
}

class _BusinessView extends StatelessWidget {
  const _BusinessView({required this.business});

  final BusinessListing business;

  @override
  Widget build(BuildContext context) {
    final b = business;
    final banner = (b.bannerUrl ?? '').isEmpty ? null : b.bannerUrl;
    final report = PopupMenuButton<String>(
      tooltip: 'More',
      icon: const Icon(Icons.more_horiz),
      style: banner == null ? null : onPhotoButton,
      onSelected: (_) => showReportSheet(
        context,
        heading: 'Report this business',
        target: (type: 'BusinessListing', id: b.id, title: b.businessName),
      ),
      itemBuilder: (_) => const [PopupMenuItem(value: 'report', child: Text('Report business'))],
    );
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          if (banner == null)
            SliverAppBar(
              pinned: true,
              actions: [
                report,
                const SizedBox(width: Gap.xs),
              ],
            )
          else
            SliverAppBar(
              pinned: true,
              expandedHeight: 200,
              backgroundColor: AppColors.background,
              leading: const PhotoBackButton(),
              actions: [
                report,
                const SizedBox(width: Gap.sm),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: UnderStatusBar(
                  child: Semantics(
                    button: true,
                    label: 'See the picture',
                    child: GestureDetector(
                      onTap: () => unawaited(
                        openGallery(context, [
                          GalleryPhoto(banner),
                          if ((b.logoUrl ?? '').isNotEmpty) GalleryPhoto(b.logoUrl!),
                        ], title: b.businessName),
                      ),
                      child: CachedNetworkImage(
                        imageUrl: banner,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                        errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.xxl),
            sliver: SliverList.list(children: [BusinessDetails(business: b)]),
          ),
        ],
      ),
    );
  }
}

/// A listing as members see it: who, where, what it does and how to reach it.
class BusinessDetails extends StatelessWidget {
  const BusinessDetails({required this.business, this.showOwner = true, super.key});

  final BusinessListing business;
  final bool showOwner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = business;
    String? present(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
    final phone = present(b.phoneNumber);
    final email = present(b.email);
    final website = present(b.websiteUrl);
    final other = present(b.externalLinkUrl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            BusinessLogo(url: b.logoUrl, size: 64),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(b.businessName, style: theme.textTheme.headlineSmall),
                  if (showOwner && (b.memberName ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text('Run by ${b.memberName!.trim()}', style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (b.location.trim().isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          InkWell(
            onTap: () => openLink(
              context,
              Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': b.location}),
              title: b.location,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.place_outlined, size: 20, color: AppColors.mutedForeground),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.location, style: theme.textTheme.bodyLarge),
                        Text(
                          'See it on the map',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (b.description.trim().isNotEmpty) ...[
          const SizedBox(height: Gap.xl),
          Text('About', style: theme.textTheme.titleMedium),
          const SizedBox(height: Gap.sm),
          Text(b.description.trim(), style: theme.textTheme.bodyLarge),
        ],
        if (b.hasContact) ...[
          const SizedBox(height: Gap.xl),
          Text('Get in touch', style: theme.textTheme.titleMedium),
          const SizedBox(height: Gap.sm),
          if (phone != null)
            ContactButton(
              icon: Icons.call_outlined,
              label: 'Call',
              value: phone,
              onTap: () => openSystemLink(context, Uri(scheme: 'tel', path: phone)),
            ),
          if (email != null)
            ContactButton(
              icon: Icons.mail_outline,
              label: 'Email',
              value: email,
              onTap: () => openSystemLink(context, Uri(scheme: 'mailto', path: email)),
            ),
          if (website != null)
            ContactButton(
              icon: Icons.language,
              label: 'Website',
              value: _bare(website),
              onTap: () => openLink(context, Uri.parse(website), title: b.businessName),
            ),
          if (other != null)
            ContactButton(
              icon: Icons.link,
              label: 'Also on',
              value: _bare(other),
              onTap: () => openLink(context, Uri.parse(other), title: b.businessName),
            ),
        ],
      ],
    );
  }

  /// "https://www.example.com/" shown as "example.com".
  static String _bare(String url) => url
      .replaceFirst(RegExp('^[a-z]+://', caseSensitive: false), '')
      .replaceFirst(RegExp(r'^www\.'), '')
      .replaceFirst(RegExp(r'/$'), '');
}
