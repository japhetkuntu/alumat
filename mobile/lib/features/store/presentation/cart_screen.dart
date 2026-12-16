import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/forms/question.dart';
import 'package:alumunion_app/core/forms/question_fields.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/give/presentation/checkout.dart';
import 'package:alumunion_app/features/store/data/cart.dart';
import 'package:alumunion_app/features/store/data/store_repository.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:alumunion_app/features/store/presentation/store_providers.dart';
import 'package:alumunion_app/features/store/presentation/store_screen.dart';
import 'package:alumunion_app/features/store/presentation/store_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// A cart line with what the shop says about it now.
class _Line {
  const _Line(this.line, this.product, this.variant, this.problem);

  final CartLine line;
  final StoreProduct? product;
  final StoreVariant? variant;

  /// Why it can't be bought as it is, if it can't.
  final String? problem;

  double get total => product == null ? 0 : product!.priceFor(variant) * line.quantity;
}

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final _keys = <String, GlobalKey>{};
  String? _missingLine;
  Question? _missingField;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // "Added to your cart" has said what it needed to once the cart is open, and would cover the Pay button.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    });
  }

  _Line _resolve(CartLine line, AsyncValue<StoreProduct> product) {
    final p = product.value;
    if (p == null) {
      final gone =
          product.error is ApiException && (product.error! as ApiException).statusCode == 404;
      return _Line(line, null, null, gone ? 'No longer in the shop' : null);
    }
    StoreVariant? variant;
    if (p.hasVariants) {
      variant = p.variants.where((v) => v.id == line.variantId).firstOrNull;
      if (variant == null) return _Line(line, p, null, 'This option is no longer sold');
    }
    final stock = p.stockFor(variant);
    if (stock != null && stock <= 0) return _Line(line, p, variant, 'Sold out');
    if (stock != null && line.quantity > stock) {
      return _Line(line, p, variant, 'Only $stock left. Lower the quantity to pay.');
    }
    return _Line(line, p, variant, null);
  }

  Future<void> _pay(List<_Line> lines, double total) async {
    final answers = ref.read(cartAnswersProvider);
    for (final l in lines) {
      final missing = (answers[l.line.key] ?? const Answers()).missing(
        l.product!.fields,
        l.product!.deliveryFields,
      );
      if (missing != null) {
        setState(() {
          _missingLine = l.line.key;
          _missingField = missing;
        });
        final target = _keys[l.line.key]?.currentContext;
        if (target != null) {
          await Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 250),
            alignment: 0.1,
          );
        }
        return;
      }
    }
    setState(() {
      _missingLine = null;
      _missingField = null;
      _busy = true;
    });

    final checkoutLines = [
      for (final l in lines)
        () {
          final a = answers[l.line.key] ?? const Answers();
          return CheckoutLine(
            productId: l.line.productId,
            variantId: l.line.variantId,
            quantity: l.line.quantity,
            answers: l.product!.asksQuestions ? a.details : const {},
            deliveryAnswers: l.product!.asksQuestions ? a.delivery : const {},
            files: a.files,
          );
        }(),
    ];
    final repo = ref.read(storeRepositoryProvider);
    final count = lines.fold(0, (n, l) => n + l.line.quantity);
    final outcome = await runCheckout(
      context,
      ref,
      returnPath: 'store/callback',
      start: (callbackUrl) => repo.checkout(checkoutLines, callbackUrl),
      status: repo.status,
      title: lines.length == 1
          ? '${lines.single.product!.name}${count > 1 ? ' × $count' : ''}'
          : 'Shop order, $count items',
      amount: total,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome == null) return;
    ref
      ..invalidate(myOrdersProvider)
      ..invalidate(storeProductsProvider);
    for (final l in lines) {
      ref.invalidate(storeProductProvider(l.line.productId));
    }
    // A confirmed order empties the cart. Anything else leaves it as it was: a member who closed Paystack's
    // page has most likely not paid, and the result screen has already told them not to pay twice.
    if (outcome == PaymentOutcome.successful) {
      ref.read(cartProvider.notifier).clear();
      context.pushReplacement(Routes.storeOrders);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cart = ref.watch(cartProvider);
    final answers = ref.watch(cartAnswersProvider);
    final lines = [for (final l in cart) _resolve(l, ref.watch(storeProductProvider(l.productId)))];
    final loading = lines.any((l) => l.product == null && l.problem == null);
    final failed = lines
        .map((l) => ref.watch(storeProductProvider(l.line.productId)))
        .where((p) => p.hasError && p.value == null)
        .where((p) => !(p.error is ApiException && (p.error! as ApiException).statusCode == 404))
        .firstOrNull;
    final ready =
        lines.isNotEmpty && !loading && failed == null && lines.every((l) => l.problem == null);
    final total = lines.fold<double>(0, (sum, l) => sum + l.total);
    final count = cart.fold(0, (n, l) => n + l.quantity);

    return Scaffold(
      appBar: AppBar(title: Text(count == 0 ? 'Your cart' : 'Your cart ($count)')),
      body: cart.isEmpty
          ? EmptyState(
              scene: Scene.cart,
              title: 'Your cart is empty',
              message: 'Things you add from the shop wait here until you pay.',
              action: 'Browse the shop',
              onAction: () => context.canPop() ? context.pop() : context.go(Routes.store),
            )
          : failed != null
          ? ErrorState(
              error: failed.error!,
              title: "Your cart couldn't load",
              onRetry: () {
                for (final l in cart) {
                  ref.invalidate(storeProductProvider(l.productId));
                }
              },
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
              children: [
                for (final l in lines)
                  KeyedSubtree(
                    key: _keys.putIfAbsent(l.line.key, GlobalKey.new),
                    child: _LineTile(
                      line: l,
                      answers: answers[l.line.key] ?? const Answers(),
                      missing: _missingLine == l.line.key ? _missingField : null,
                    ),
                  ),
                if (!loading) ...[
                  const SizedBox(height: Gap.lg),
                  Row(
                    children: [
                      Text('Total', style: theme.textTheme.titleMedium),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: FitText(
                          Format.money(total),
                          alignment: Alignment.centerRight,
                          style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.xs),
                  Text(
                    'You pay on a secure Paystack page, then come back here.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
      bottomNavigationBar: cart.isEmpty || failed != null
          ? null
          : BottomBar(
              child: FilledButton(
                onPressed: ready && !_busy ? () => _pay(lines, total) : null,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                      )
                    : Text(
                        loading
                            ? 'Pay'
                            : ready
                            ? 'Pay ${Format.money(total)}'
                            : 'Sort out your cart to pay',
                      ),
              ),
            ),
    );
  }
}

class _LineTile extends ConsumerWidget {
  const _LineTile({required this.line, required this.answers, required this.missing});

  final _Line line;
  final Answers answers;
  final Question? missing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cart = ref.read(cartProvider.notifier);
    final p = line.product;
    final key = line.line.key;

    if (p == null && line.problem == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: Gap.md),
        child: SkeletonScope(child: SkeletonRow(leadingSize: 72)),
      );
    }

    final optionLabel = line.variant?.label(p?.variantOptionTypes ?? const []);
    final stock = p?.stockFor(line.variant);
    final image = (line.variant?.imageUrl?.isNotEmpty ?? false)
        ? line.variant!.imageUrl
        : p?.coverImage;

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: p == null ? null : () => context.push(Routes.storeProduct(p.id)),
                  child: SizedBox.square(dimension: 72, child: ProductImage(url: image)),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(p?.name ?? 'Item', style: theme.textTheme.titleSmall),
                          ),
                          if (p != null)
                            Text(
                              Format.money(line.total),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontFeatures: tabularFigures,
                              ),
                            ),
                        ],
                      ),
                      if (optionLabel != null && optionLabel.isNotEmpty)
                        Text(optionLabel, style: theme.textTheme.bodySmall),
                      if (p != null)
                        Text(
                          '${Format.money(p.priceFor(line.variant))} '
                          '${p.priceLabel?.isNotEmpty ?? false ? p.priceLabel : 'each'}',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (line.problem != null)
                        Padding(
                          padding: const EdgeInsets.only(top: Gap.xs),
                          child: Text(
                            line.problem!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.destructive,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      else if (stock != null && stock - line.line.quantity <= 2)
                        Padding(
                          padding: const EdgeInsets.only(top: Gap.xs),
                          child: Text(
                            'Only $stock left',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.warningForeground,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.md),
            Row(
              children: [
                if (p != null && !(stock != null && stock <= 0))
                  QuantityStepper(
                    value: line.line.quantity,
                    max: stock,
                    label: p.name,
                    onChanged: (q) => cart.setQuantity(key, q),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    final removed = line.line;
                    final index = ref.read(cartProvider).indexWhere((l) => l.key == key);
                    final answers = ref.read(cartAnswersProvider)[key];
                    cart.remove(key);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: ToastContent('${p?.name ?? 'Item'} removed'),
                          persist: false,
                          action: SnackBarAction(
                            label: 'Undo',
                            onPressed: () => cart.restore(removed, index, answers),
                          ),
                        ),
                      );
                  },
                  style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
                  child: const Text('Remove'),
                ),
              ],
            ),
            if (p != null && p.asksQuestions && line.problem == null) ...[
              const SizedBox(height: Gap.lg),
              Text('Details for this item', style: theme.textTheme.titleSmall),
              const SizedBox(height: Gap.md),
              QuestionFields(
                details: p.fields,
                delivery: p.deliveryFields,
                answers: answers,
                missing: missing,
                onChanged: (a) => ref.read(cartAnswersProvider.notifier).set(key, a),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
