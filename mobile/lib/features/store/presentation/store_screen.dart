import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/lines_text.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_bell.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:alumunion_app/features/store/presentation/store_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class StoreScreen extends ConsumerWidget {
  const StoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(storeProductsProvider);
    Future<void> refresh() async {
      ref.invalidate(storeProductsProvider);
      await ref.read(storeProductsProvider.future);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop'),
        actions: [
          TextButton(
            onPressed: () => context.push(Routes.storeOrders),
            child: const Text('Your orders'),
          ),
          const CartButton(),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (products) {
          AsyncValue(:final value?) when value.items.isEmpty => ListView(
            children: const [
              EmptyState(
                scene: Scene.shop,
                title: 'Nothing in the shop yet',
                message: 'Things your community sells, from merchandise to bookings, show here.',
              ),
            ],
          ),
          AsyncValue(:final value?) => CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
                // Rows rather than a grid, so the height follows the member's text size. Every card holds the same lines.
                sliver: SliverList.builder(
                  itemCount: (value.items.length / _columns(context)).ceil(),
                  itemBuilder: (context, row) {
                    final columns = _columns(context);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: Gap.xl),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: Gap.md,
                        children: [
                          for (var c = 0; c < columns; c++)
                            Expanded(
                              child: row * columns + c < value.items.length
                                  ? ProductCard(
                                      product: value.items[row * columns + c],
                                      onTap: () => context.push(
                                        Routes.storeProduct(value.items[row * columns + c].id),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: LoadMoreFooter(
                  list: value,
                  onLoadMore: () => ref.read(storeProductsProvider.notifier).loadMore(),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: Gap.xl)),
            ],
          ),
          AsyncValue(:final error?) => ListView(
            children: [ErrorState(error: error, onRetry: refresh, title: "The shop couldn't load")],
          ),
          _ => ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
            physics: const NeverScrollableScrollPhysics(),
            children: const [LoadingState(Loading.products)],
          ),
        },
      ),
    );
  }

  static int _columns(BuildContext context) =>
      ((MediaQuery.sizeOf(context).width - 2 * Gap.page) / 240).ceil().clamp(2, 4);
}

/// The cart, with how many things are in it.
class CartButton extends ConsumerWidget {
  const CartButton({this.style, super.key});

  final ButtonStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartCountProvider);
    return IconButton(
      tooltip: count == 0 ? 'Cart' : 'Cart, $count ${count == 1 ? 'item' : 'items'}',
      onPressed: () => context.push(Routes.storeCart),
      style: style,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.shopping_bag_outlined),
          if (count > 0) Positioned(right: -6, top: -5, child: UnreadCount(count)),
        ],
      ),
    );
  }
}

/// A product in the shop's grid: its picture, name and price.
class ProductCard extends StatelessWidget {
  const ProductCard({required this.product, required this.onTap, super.key});

  final StoreProduct product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = product;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(aspectRatio: 1, child: ProductImage(url: p.coverImage)),
            const SizedBox(height: Gap.sm),
            LinesText(p.name, lines: 2, style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            FitText(
              '${p.pricesVary ? 'From ' : ''}${Format.money(p.fromPrice)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: tabularFigures,
              ),
            ),
            // Always one line, so every product in the shop takes the same space.
            LinesText(
              [
                if (p.soldOut) 'Sold out',
                if ((p.priceLabel ?? '').isNotEmpty) p.priceLabel!,
              ].join(' · '),
              lines: 1,
              style: p.soldOut
                  ? theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.destructive,
                      fontWeight: FontWeight.w600,
                    )
                  : theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// A product's picture, or a plain stand-in when it has none.
class ProductImage extends StatelessWidget {
  const ProductImage({required this.url, super.key});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const blank = ColoredBox(
      color: AppColors.muted,
      child: Center(child: Icon(Icons.inventory_2_outlined, color: AppColors.mutedForeground)),
    );
    if (url == null || url!.isEmpty) return blank;
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
      errorWidget: (_, _, _) => blank,
    );
  }
}
