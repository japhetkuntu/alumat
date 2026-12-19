import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/photo_header.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/stages.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/store/data/cart.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:alumunion_app/features/store/presentation/store_providers.dart';
import 'package:alumunion_app/features/store/presentation/store_screen.dart';
import 'package:alumunion_app/features/store/presentation/store_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ProductScreen extends ConsumerWidget {
  const ProductScreen({required this.productId, super.key});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(storeProductProvider(productId))) {
        AsyncValue(:final value?) => _ProductView(product: value),
        AsyncValue(:final error?) => Scaffold(
          appBar: AppBar(),
          body: error is ApiException && error.statusCode == 404
              ? EmptyState(
                  scene: Scene.gone,
                  title: 'No longer in the shop',
                  message: 'This item has been taken down or sold through.',
                  action: 'Back to the shop',
                  onAction: () => context.go(Routes.store),
                )
              : ErrorState(
                  error: error,
                  title: "This couldn't load",
                  onRetry: () => ref.invalidate(storeProductProvider(productId)),
                ),
        ),
        _ => Scaffold(
          appBar: AppBar(),
          body: const SkeletonScope(
            caption: LoadingCaption(Loading.product),
            label: 'Loading the item',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(aspectRatio: 1.25, child: Skeleton(height: double.infinity)),
                Padding(
                  padding: EdgeInsets.all(Gap.page),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Skeleton(width: 240, height: 24),
                      SizedBox(height: Gap.md),
                      Skeleton(width: 100, height: 18),
                      SizedBox(height: Gap.xl),
                      Skeleton(),
                      SizedBox(height: Gap.sm),
                      Skeleton(width: 260),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      };
}

class _ProductView extends ConsumerStatefulWidget {
  const _ProductView({required this.product});

  final StoreProduct product;

  @override
  ConsumerState<_ProductView> createState() => _ProductViewState();
}

class _ProductViewState extends ConsumerState<_ProductView> {
  final Map<String, String> _chosen = {};
  final _pages = PageController();
  int _page = 0;
  int _quantity = 1;

  StoreProduct get p => widget.product;

  @override
  void initState() {
    super.initState();
    // With a single option of each type there is nothing to choose.
    for (final type in p.variantOptionTypes) {
      final values = p.valuesFor(type);
      if (values.length == 1) _chosen[type] = values.single;
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _choose(String type, String value) {
    setState(() {
      _chosen[type] = value;
      // A choice that no longer leads anywhere in stock is dropped, so the member picks again.
      for (final other in p.variantOptionTypes) {
        final current = _chosen[other];
        if (other != type && current != null && !p.canPick(other, current, _chosen)) {
          _chosen.remove(other);
        }
      }
      final stock = p.stockFor(p.variantFor(_chosen));
      if (stock != null && stock > 0 && _quantity > stock) _quantity = stock;
      _page = 0;
    });
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  List<String> _photos(StoreVariant? variant) {
    final own = variant?.imageUrl;
    if (own == null || own.isEmpty || p.imageUrls.contains(own)) return p.imageUrls;
    return [own, ...p.imageUrls];
  }

  void _add(StoreVariant? variant) {
    final inCart = ref.read(cartProvider.notifier).add(p, variant, quantity: _quantity);
    final stock = p.stockFor(variant);
    final capped = stock != null && inCart == stock;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: ToastContent(
            capped
                ? 'Your cart has all $stock that are left'
                : 'Added to your cart ($inCart in it)',
          ),
          // A message with a button stays until closed by default; this one would cover the cart's Pay button.
          persist: false,
          action: SnackBarAction(
            label: 'View cart',
            onPressed: () => context.push(Routes.storeCart),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final variant = p.hasVariants ? p.variantFor(_chosen) : null;
    final choosing = p.hasVariants && variant == null;
    final stock = choosing ? null : p.stockFor(variant);
    final soldOut = choosing ? p.soldOut : stock != null && stock <= 0;
    final photos = _photos(variant);
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: photos.isEmpty ? null : width.clamp(0, 520) * 0.8,
            leading: photos.isEmpty ? null : const PhotoBackButton(),
            actions: [
              CartButton(style: photos.isEmpty ? null : onPhotoButton),
              const SizedBox(width: Gap.sm),
            ],
            flexibleSpace: photos.isEmpty
                ? null
                : FlexibleSpaceBar(
                    background: UnderStatusBar(
                      child: _Photos(
                        photos: photos,
                        controller: _pages,
                        page: _page,
                        title: p.name,
                        onPage: (i) => setState(() => _page = i),
                      ),
                    ),
                  ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.xxl),
            sliver: SliverList.list(
              children: [
                Text(p.name, style: theme.textTheme.headlineSmall),
                const SizedBox(height: Gap.xs),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: choosing && p.pricesVary
                            ? 'From ${Format.money(p.fromPrice)}'
                            : Format.money(choosing ? p.fromPrice : p.priceFor(variant)),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                      if (p.priceLabel != null && p.priceLabel!.isNotEmpty)
                        TextSpan(
                          text: '  ${p.priceLabel}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.mutedForeground,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                _StockLine(
                  soldOut: soldOut,
                  stock: stock,
                  choosing: choosing,
                  types: p.variantOptionTypes,
                ),
                for (final type in p.variantOptionTypes) ...[
                  const SizedBox(height: Gap.lg),
                  Text(type, style: theme.textTheme.titleSmall),
                  const SizedBox(height: Gap.sm),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.sm,
                    children: [
                      for (final value in p.valuesFor(type))
                        OptionButton(
                          label: value,
                          selected: _chosen[type] == value,
                          available: p.canPick(type, value, _chosen),
                          onTap: () => _choose(type, value),
                        ),
                    ],
                  ),
                ],
                if (p.description.trim().isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  HtmlBody(p.description),
                ],
                if (p.details.isNotEmpty) ...[
                  const SizedBox(height: Gap.lg),
                  for (final d in p.details) _DetailRow(label: d.label, value: d.value),
                ],
                if (p.deliveryInfo != null && p.deliveryInfo!.trim().isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  _Note(
                    icon: Icons.local_shipping_outlined,
                    title: 'Delivery and pickup',
                    body: p.deliveryInfo!,
                  ),
                ],
                if (p.stages.isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  Text('After you order', style: theme.textTheme.titleSmall),
                  const SizedBox(height: Gap.sm),
                  StageList(stages: p.stages, current: -1),
                ],
                if (p.asksQuestions) ...[
                  const SizedBox(height: Gap.lg),
                  Text(
                    'Your cart asks for a few details about this before you pay.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: Row(
          children: [
            if (!soldOut && !choosing) ...[
              QuantityStepper(
                value: _quantity,
                max: stock,
                label: p.name,
                onChanged: (q) => setState(() => _quantity = q),
              ),
              const SizedBox(width: Gap.md),
            ],
            Expanded(
              child: FilledButton(
                onPressed: soldOut || choosing ? null : () => _add(variant),
                child: Text(
                  soldOut
                      ? 'Sold out'
                      : choosing
                      ? 'Choose ${_missing().toLowerCase()}'
                      : 'Add to cart',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _missing() =>
      p.variantOptionTypes.firstWhere((t) => _chosen[t] == null, orElse: () => 'an option');
}

class _Photos extends StatelessWidget {
  const _Photos({
    required this.photos,
    required this.controller,
    required this.page,
    required this.title,
    required this.onPage,
  });

  final List<String> photos;
  final PageController controller;
  final int page;
  final String title;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      PageView.builder(
        controller: controller,
        itemCount: photos.length,
        onPageChanged: onPage,
        itemBuilder: (context, i) => Semantics(
          button: true,
          label: 'Photo ${i + 1} of ${photos.length}, opens full size',
          child: GestureDetector(
            onTap: () => openGallery(
              context,
              [for (final url in photos) GalleryPhoto(url)],
              initialIndex: i,
              title: title,
            ),
            child: ProductImage(url: photos[i]),
          ),
        ),
      ),
      if (photos.length > 1)
        Positioned(
          right: Gap.md,
          bottom: Gap.md,
          child: ExcludeSemantics(
            child: ColoredBox(
              color: const Color(0xB3000000),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  '${page + 1} / ${photos.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _StockLine extends StatelessWidget {
  const _StockLine({
    required this.soldOut,
    required this.stock,
    required this.choosing,
    required this.types,
  });

  final bool soldOut;
  final int? stock;
  final bool choosing;
  final List<String> types;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    if (soldOut) {
      return Text(
        'Sold out',
        style: style?.copyWith(color: AppColors.destructive, fontWeight: FontWeight.w600),
      );
    }
    if (choosing) {
      return Text('Choose ${types.join(' and ').toLowerCase()} to see what is left', style: style);
    }
    if (stock == null) return const SizedBox.shrink();
    return Text(
      stock! <= 3 ? 'Only $stock left' : '$stock available',
      style: stock! <= 3 ? style?.copyWith(color: AppColors.warningForeground) : style,
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 112,
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
            ),
            Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
