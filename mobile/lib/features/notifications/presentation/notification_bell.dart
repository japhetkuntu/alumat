import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The bell in Home's top bar, with how many notifications are unread.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({this.color, super.key});

  /// The bell's colour, when it sits on something other than a plain top bar.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    return IconButton(
      tooltip: unread == 0 ? 'Notifications' : 'Notifications, $unread unread',
      color: color,
      onPressed: () => context.push(Routes.notifications),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_none),
          if (unread > 0) Positioned(right: -6, top: -5, child: UnreadCount(unread)),
        ],
      ),
    );
  }
}

/// A small square count in the institution's colour.
class UnreadCount extends StatelessWidget {
  const UnreadCount(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(minWidth: 18),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.destructive,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          count > 99 ? '99+' : '$count',
          // Grows a little with the text setting, never enough to cover the icon it sits on.
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: Colors.white,
            fontFeatures: tabularFigures,
          ),
        ),
      ),
    );
  }
}
