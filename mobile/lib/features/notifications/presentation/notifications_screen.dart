import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/open_route.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/notifications/domain/notification_models.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(notificationListProvider);
    final anyUnread = list.value?.items.any((n) => !n.isRead) ?? false;
    Future<void> refresh() async {
      ref
        ..invalidate(notificationListProvider)
        ..invalidate(unreadNotificationsProvider);
      await (
        ref.read(notificationListProvider.future),
        ref.read(unreadNotificationsProvider.future),
      ).wait;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (anyUnread)
            TextButton(
              onPressed: () => _markAllRead(context, ref),
              child: const Text('Mark all read'),
            ),
          const SizedBox(width: Gap.sm),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (list) {
          AsyncValue(:final value?) when value.items.isEmpty => ListView(
            children: const [
              EmptyState(
                scene: Scene.notifications,
                title: 'Nothing new',
                message: 'Reminders, replies and news from your community show here.',
              ),
            ],
          ),
          AsyncValue(:final value?) => ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xl),
            children: [
              PanelList(
                children: [
                  for (final n in value.items)
                    NotificationTile(notification: n, onTap: () => _open(context, ref, n)),
                ],
              ),
              LoadMoreFooter(
                list: value,
                onLoadMore: () => ref.read(notificationListProvider.notifier).loadMore(),
              ),
            ],
          ),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, onRetry: refresh, title: "Notifications couldn't load"),
            ],
          ),
          _ => ListView(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xs),
            physics: const NeverScrollableScrollPhysics(),
            children: const [LoadingState(Loading.notifications, count: 5)],
          ),
        },
      ),
    );
  }

  Future<void> _markAllRead(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(notificationListProvider.notifier).markAllRead();
    } on Object catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: ToastContent.error(ApiException.messageFor(e))));
      }
    }
  }

  void _open(BuildContext context, WidgetRef ref, AppNotification n) {
    // Not awaited: the screen it leads to opens at once.
    ref.read(notificationListProvider.notifier).markRead(n.id).ignore();
    final route = appRouteFor(n.actionUrl);
    // An announcement has nowhere else to go: the message is the whole thing, so show all of it.
    if (route == Routes.notifications) {
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _Message(notification: n),
      ).ignore();
      return;
    }
    if (route != null) {
      openRoute(context, route);
      return;
    }
    final webPath = webPathFor(n.actionUrl);
    final institution = ref.read(sessionControllerProvider).value?.current?.institution;
    if (webPath != null && institution != null) {
      openLink(
        context,
        ref.read(appConfigProvider).institutionWebUrl(institution.slug, webPath),
        title: n.title,
      );
    }
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        Gap.page,
        0,
        Gap.page,
        Gap.xl + MediaQuery.paddingOf(context).bottom,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(notification.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: Gap.xs),
            Text(Format.ago(notification.createdAt), style: theme.textTheme.labelSmall),
            if (notification.body.isNotEmpty) ...[
              const SizedBox(height: Gap.lg),
              SelectableText(notification.body, style: theme.textTheme.bodyLarge),
            ],
          ],
        ),
      ),
    );
  }
}

class NotificationTile extends StatelessWidget {
  const NotificationTile({required this.notification, required this.onTap, super.key});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unread = !notification.isRead;
    return Semantics(
      label: unread ? 'Unread' : null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, 14, Gap.lg, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A square mark beside unread ones; read ones keep the space so titles line up.
              Padding(
                padding: const EdgeInsets.only(top: 6, right: Gap.md),
                child: SizedBox.square(
                  dimension: 7,
                  child: unread ? ColoredBox(color: theme.colorScheme.primary) : null,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: unread ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    if (notification.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        notification.body,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: unread ? AppColors.foreground : AppColors.mutedForeground,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: Gap.xs),
                    Text(Format.ago(notification.createdAt), style: theme.textTheme.labelSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
