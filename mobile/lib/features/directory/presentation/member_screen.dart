import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/contact_button.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/features/blocks/presentation/blocks.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/introduce_button.dart';
import 'package:alumunion_app/features/reports/presentation/report_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// A member's directory profile: who they are and, if they chose to share it, how to reach them.
class MemberScreen extends ConsumerWidget {
  const MemberScreen({required this.member, super.key});

  final DirectoryMember member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final facts = <(IconData, String)>[
      if (settings.hasGraduationYears && member.graduationYear > 0)
        (Icons.school_outlined, settings.yearLabel(member.graduationYear)),
      if ((member.departmentName ?? '').isNotEmpty)
        (Icons.account_balance_outlined, member.departmentName!),
      if ((member.location ?? '').isNotEmpty) (Icons.place_outlined, member.location!),
    ];

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (member.id != ref.watch(sessionControllerProvider).value?.current?.member.id)
            PopupMenuButton<String>(
              tooltip: 'Report or block',
              onSelected: (action) async {
                if (action == 'report') {
                  return await showReportSheet(
                    context,
                    heading: 'Report this profile',
                    note:
                        "For a photo, name or anything on this profile that shouldn't be here. The community's administrators will review it within 24 hours. ${member.firstName.isEmpty ? 'This member' : member.firstName} isn't told who reported it.",
                    target: (type: 'Member', id: member.id, title: member.fullName),
                  );
                }
                if (await confirmAndBlock(
                      context,
                      ref,
                      memberId: member.id,
                      name: member.fullName,
                    ) &&
                    context.mounted) {
                  Navigator.of(context).maybePop();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'report', child: Text('Report profile')),
                PopupMenuItem(value: 'block', child: Text('Block member')),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xxl),
        children: [
          // Align keeps the list from stretching the photo to its full width.
          Align(
            alignment: Alignment.centerLeft,
            child: PersonAvatar(
              name: member.fullName,
              photoUrl: member.profilePictureUrl,
              size: 88,
            ),
          ),
          const SizedBox(height: Gap.lg),
          Text(member.fullName, style: theme.textTheme.headlineSmall),
          if (member.role != null) ...[
            const SizedBox(height: Gap.xs),
            Text(
              member.role!,
              style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
            ),
          ],
          if (facts.isNotEmpty) ...[
            const SizedBox(height: Gap.lg),
            for (final (icon, text) in facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: AppColors.mutedForeground),
                    const SizedBox(width: Gap.md),
                    Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
                  ],
                ),
              ),
          ],
          if (settings.has(Feature.introductions) &&
              member.id != ref.watch(sessionControllerProvider).value?.current?.member.id) ...[
            const SizedBox(height: Gap.xl),
            IntroduceButton(
              memberId: member.id,
              person: IntroPerson(
                id: member.id,
                name: member.fullName,
                photoUrl: member.profilePictureUrl,
                headline: member.role,
              ),
            ),
          ],
          const SizedBox(height: Gap.xl),
          if (member.hasContact) ...[
            if ((member.email ?? '').isNotEmpty)
              ContactButton(
                icon: Icons.mail_outline,
                label: 'Email',
                value: member.email!,
                onTap: () => openSystemLink(context, Uri(scheme: 'mailto', path: member.email)),
              ),
            if ((member.phone ?? '').isNotEmpty)
              ContactButton(
                icon: Icons.call_outlined,
                label: 'Call',
                value: member.phone!,
                onTap: () => openSystemLink(context, Uri(scheme: 'tel', path: member.phone)),
              ),
            if ((member.linkedInUrl ?? '').isNotEmpty)
              ContactButton(
                icon: Icons.person_outline,
                label: 'LinkedIn',
                value: 'View profile',
                onTap: () => openLink(
                  context,
                  Uri.parse(member.linkedInUrl!),
                  title: '${member.firstName} on LinkedIn',
                ),
              ),
          ] else
            Text(
              "${member.firstName.isEmpty ? 'This member' : member.firstName} hasn't shared contact details in the directory.",
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
            ),
          if ((member.bio ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: Gap.xl),
            Text('About', style: theme.textTheme.titleMedium),
            const SizedBox(height: Gap.sm),
            Text(member.bio!.trim(), style: theme.textTheme.bodyLarge),
          ],
          for (final (title, items) in [('Skills', member.skills), ('Interests', member.interests)])
            if (items.isNotEmpty) ...[
              const SizedBox(height: Gap.xl),
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: Gap.sm),
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.sm,
                children: [for (final s in items) Chip(label: Text(s))],
              ),
            ],
        ],
      ),
    );
  }
}
