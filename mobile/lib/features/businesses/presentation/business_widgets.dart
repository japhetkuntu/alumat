import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/businesses/domain/business_models.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// A business's logo on a white square, or a shop mark when it has none.
class BusinessLogo extends StatelessWidget {
  const BusinessLogo({required this.url, this.size = 52, super.key});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final mark = ColoredBox(
      color: primary.withValues(alpha: 0.08),
      child: Icon(Icons.storefront_outlined, size: size * 0.45, color: primary),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
      ),
      child: url == null || url!.isEmpty
          ? mark
          : Padding(
              padding: EdgeInsets.all(size * 0.06),
              child: CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.contain,
                placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                errorWidget: (_, _, _) => mark,
              ),
            ),
    );
  }
}

/// One business in the directory: logo, name, where, and a line of what it does.
class BusinessTile extends StatelessWidget {
  const BusinessTile({required this.business, required this.onTap, super.key});

  final BusinessListing business;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = business.description.replaceAll(RegExp(r'\s+'), ' ').trim();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BusinessLogo(url: business.logoUrl),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(business.businessName, style: theme.textTheme.titleSmall),
                  if (business.location.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      business.location,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: Gap.xs),
                    Text(
                      summary,
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the owner's listing stands, in plain words.
({String label, TagTone tone, String explanation}) listingState(
  BusinessListing b,
) => switch (b.status) {
  'Approved' when b.isHiddenByMember => (
    label: 'Hidden',
    tone: TagTone.neutral,
    explanation: "You've hidden it. Members can't see it until you show it again.",
  ),
  'Approved' => (
    label: 'Live',
    tone: TagTone.success,
    explanation: 'Members can find it in the business directory.',
  ),
  'Rejected' => (
    label: 'Not approved',
    tone: TagTone.danger,
    explanation: 'Change what the reviewer asked for and send it again. It goes back for review.',
  ),
  'Blacklisted' => (
    label: 'Taken down',
    tone: TagTone.neutral,
    explanation:
        "An administrator took this listing down. It can't be changed, but you can still hide it.",
  ),
  _ => (
    label: 'Waiting for review',
    tone: TagTone.warning,
    explanation: "An administrator is checking it. Members can't see it yet.",
  ),
};
