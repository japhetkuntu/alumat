import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/profile/domain/profile_models.dart';
import 'package:alumunion_app/features/profile/presentation/profile_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: switch (prefs) {
        AsyncValue(:final value?) => _Switches(prefs: value),
        AsyncValue(:final error?) => ListView(
          children: [
            ErrorState(
              error: error,
              onRetry: () => ref.invalidate(notificationSettingsProvider),
              title: "Your settings couldn't load",
            ),
          ],
        ),
        _ => ListView(
          padding: const EdgeInsets.all(Gap.page),
          physics: const NeverScrollableScrollPhysics(),
          children: const [
            SkeletonScope(
              label: 'Loading settings',
              child: PanelList(
                children: [
                  SkeletonRow(leadingSize: 0),
                  SkeletonRow(leadingSize: 0),
                  SkeletonRow(leadingSize: 0),
                ],
              ),
            ),
          ],
        ),
      },
    );
  }
}

class _Switches extends ConsumerWidget {
  const _Switches({required this.prefs});

  final NotificationPreferences prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(communitySettingsProvider).orDefault;

    Future<void> save(NotificationPreferences next) async {
      try {
        await ref.read(notificationSettingsProvider.notifier).change(next);
      } on Object catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Not saved. ${ApiException.messageFor(e)}')));
        }
      }
    }

    Widget toggle(String title, String subtitle, bool value, NotificationPreferences next) =>
        SwitchListTile.adaptive(
          title: Text(title),
          subtitle: Text(subtitle),
          value: value,
          onChanged: (_) => save(next),
        );

    final contributions = settings.has(Feature.contributions);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Text(
          'Choose what your community tells you about.',
          style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
        ),
        const SizedBox(height: Gap.lg),
        PanelList(
          children: [
            if (contributions)
              toggle(
                'Membership reminders',
                'When your dues are coming up or overdue',
                prefs.membershipReminders,
                prefs.copyWith(membershipReminders: !prefs.membershipReminders),
              ),
            if (contributions)
              toggle(
                'New fundraisers',
                'When the community starts raising money for something',
                prefs.campaignAlerts,
                prefs.copyWith(campaignAlerts: !prefs.campaignAlerts),
              ),
            if (settings.has(Feature.events))
              toggle(
                'Events',
                'New events and reminders for ones you are going to',
                prefs.eventReminders,
                prefs.copyWith(eventReminders: !prefs.eventReminders),
              ),
            if (settings.has(Feature.jobs))
              toggle(
                'Jobs',
                'New job posts',
                prefs.jobAlerts,
                prefs.copyWith(jobAlerts: !prefs.jobAlerts),
              ),
            if (settings.has(Feature.spotlights))
              toggle(
                'Spotlights',
                'When a member is featured',
                prefs.spotlightAlerts,
                prefs.copyWith(spotlightAlerts: !prefs.spotlightAlerts),
              ),
            toggle(
              'Community check-ins',
              'At most once a month, when you have been away and something is happening',
              prefs.engagementMessages,
              prefs.copyWith(engagementMessages: !prefs.engagementMessages),
            ),
            if (settings.smsEnabled)
              toggle(
                'Text messages',
                'Get the most important ones by SMS too',
                prefs.smsAlerts,
                prefs.copyWith(smsAlerts: !prefs.smsAlerts),
              ),
          ],
        ),
        const SizedBox(height: Gap.xl),
        Text('Email digest', style: theme.textTheme.titleMedium),
        const SizedBox(height: Gap.xs),
        Text('A summary of what happened in the community.', style: theme.textTheme.bodySmall),
        const SizedBox(height: Gap.md),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'Weekly', label: Text('Weekly')),
              ButtonSegment(value: 'Monthly', label: Text('Monthly')),
              ButtonSegment(value: 'None', label: Text('Off')),
            ],
            selected: {prefs.digestFrequency},
            onSelectionChanged: (s) => save(prefs.copyWith(digestFrequency: s.first)),
          ),
        ),
      ],
    );
  }
}
