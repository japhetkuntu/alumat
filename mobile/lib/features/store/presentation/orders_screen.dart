import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/stages.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:alumunion_app/features/store/presentation/store_providers.dart';
import 'package:alumunion_app/features/store/presentation/store_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(myOrdersProvider);
    Future<void> refresh() async {
      ref.invalidate(myOrdersProvider);
      await ref.read(myOrdersProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Your orders')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (orders) {
          AsyncValue(:final value?) when value.items.isEmpty => ListView(
            children: [
              EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No orders yet',
                message: 'Things you buy from the shop show here, from payment to delivery.',
                action: 'Browse the shop',
                onAction: () => context.go(Routes.store),
              ),
            ],
          ),
          AsyncValue(:final value?) => ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, 0),
            children: [
              PanelList(
                children: [
                  for (final order in value.items)
                    _OrderTile(
                      order: order,
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => OrderScreen(order: order))),
                    ),
                ],
              ),
              LoadMoreFooter(
                list: value,
                onLoadMore: () => ref.read(myOrdersProvider.notifier).loadMore(),
              ),
            ],
          ),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, onRetry: refresh, title: "Your orders couldn't load"),
            ],
          ),
          _ => ListView(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xs),
            physics: const NeverScrollableScrollPhysics(),
            children: const [
              SkeletonScope(
                label: 'Loading your orders',
                child: PanelList(
                  children: [SkeletonRow(leadingSize: 56), SkeletonRow(leadingSize: 56)],
                ),
              ),
            ],
          ),
        },
      ),
    );
  }
}

/// What an order's state says in a word or two, and how it is coloured.
(String, TagTone) orderTag(StoreOrder order) => switch (order.state) {
  OrderState.unpaid => ('Not paid', TagTone.warning),
  OrderState.failed => ('Payment failed', TagTone.danger),
  OrderState.inProgress => (order.progress ?? 'In progress', TagTone.brand),
  OrderState.done => ('Complete', TagTone.success),
  OrderState.paid => ('Paid', TagTone.success),
};

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.order, required this.onTap});

  final StoreOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = order.items.isEmpty ? null : order.items.first;
    final (tag, tone) = orderTag(order);
    final names = [
      if (first != null) first.productName,
      if (order.items.length > 1) 'and ${order.items.length - 1} more',
    ].join(' ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(dimension: 56, child: ProductImage(url: first?.productImageUrl)),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          names,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      Text(
                        Format.money(order.totalAmount),
                        style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Order ${order.orderNumber} · ${Format.date(order.createdAt)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: Gap.sm),
                  Tag(tag, tone: tone),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One order: what was bought, what the member told the shop, and how far the shop has got.
class OrderScreen extends StatelessWidget {
  const OrderScreen({required this.order, super.key});

  final StoreOrder order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (tag, tone) = orderTag(order);
    final paid = order.state != OrderState.unpaid && order.state != OrderState.failed;
    final orderLevelDelivery =
        paid &&
        order.items.every((i) => i.stages.isEmpty) &&
        (order.deliveryStatus?.isNotEmpty ?? false);

    return Scaffold(
      appBar: AppBar(title: Text('Order ${order.orderNumber}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
        children: [
          Row(
            children: [
              Tag(tag, tone: tone),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(
                  paid && order.confirmedAt != null
                      ? 'Paid ${Format.date(order.confirmedAt!)}'
                      : 'Placed ${Format.date(order.createdAt)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          if (!paid) ...[
            const SizedBox(height: Gap.md),
            Text(
              order.state == OrderState.failed
                  ? 'The payment did not go through, so nothing was charged. Add the items to your cart again to buy them.'
                  : 'This order was never paid for. If money left your account, it will show here once Paystack confirms it.',
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
            ),
          ],
          if (orderLevelDelivery) ...[
            const SizedBox(height: Gap.xl),
            SectionHeader('Delivery', subtitle: order.deliveryStatus),
            for (final e in order.deliveryStatusHistory.reversed)
              UpdateRow(title: e.status, when: e.changedAt),
          ],
          for (final item in order.items) _ItemSection(item: item, paid: paid),
          const SizedBox(height: Gap.lg),
          Row(
            children: [
              Expanded(child: Text('Total', style: theme.textTheme.titleMedium)),
              Text(
                Format.money(order.totalAmount),
                style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ItemSection extends StatelessWidget {
  const _ItemSection({required this.item, required this.paid});

  final StoreOrderItem item;
  final bool paid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final option = item.optionLabel;
    final updates = [...item.updates]..sort((a, b) => b.changedAt.compareTo(a.changedAt));
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox.square(dimension: 64, child: ProductImage(url: item.productImageUrl)),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.productName, style: theme.textTheme.titleSmall),
                      if (option != null) Text(option, style: theme.textTheme.bodySmall),
                      Text(
                        '${item.quantity} × ${Format.money(item.unitPrice)}',
                        style: theme.textTheme.bodySmall?.copyWith(fontFeatures: tabularFigures),
                      ),
                    ],
                  ),
                ),
                Text(
                  Format.money(item.unitPrice * item.quantity),
                  style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
                ),
              ],
            ),
            if (paid && item.stages.isNotEmpty) ...[
              const SizedBox(height: Gap.lg),
              StageList(stages: item.stages, current: item.stageIndex),
            ],
            if (paid && (item.deliveryInfo?.isNotEmpty ?? false)) ...[
              const SizedBox(height: Gap.md),
              Text(item.deliveryInfo!, style: theme.textTheme.bodySmall),
            ],
            if (paid && updates.isNotEmpty) ...[
              const SizedBox(height: Gap.lg),
              Text('From the shop', style: theme.textTheme.titleSmall),
              for (final u in updates)
                UpdateRow(
                  title: u.stage ?? 'Update',
                  when: u.changedAt,
                  note: u.note,
                  by: u.changedByStaffName,
                  attachment: u.attachmentUrl,
                ),
            ],
            if (item.answers.isNotEmpty) ...[
              const SizedBox(height: Gap.lg),
              Text('What you told the shop', style: theme.textTheme.titleSmall),
              const SizedBox(height: Gap.xs),
              for (final a in item.answers)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 128,
                        child: Text(
                          a.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.mutedForeground,
                          ),
                        ),
                      ),
                      Expanded(
                        child: a.type == 'File'
                            ? Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 32),
                                  ),
                                  onPressed: () =>
                                      openLink(context, Uri.parse(a.value), title: a.label),
                                  child: const Text('View file'),
                                ),
                              )
                            : Text(_answer(a), style: theme.textTheme.bodyMedium),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  static String _answer(StoreOrderAnswer a) {
    if (a.type == 'Date') {
      final d = DateTime.tryParse(a.value);
      if (d != null) return Format.date(d);
    }
    return a.value;
  }
}
