import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/segmented_tabs.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/give/data/give_repository.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';

part 'certificate_screen.g.dart';

/// One paid membership year: what the certificate for it says.
class PaidYear {
  const PaidYear({required this.year, required this.amount, required this.paidOn});

  final int year;
  final double amount;
  final DateTime paidOn;
}

/// Every year the member's dues went through, newest first. Built the way the web portal builds
/// it: membership campaigns matched to the member's successful payments.
@riverpod
Future<List<PaidYear>> paidYears(Ref ref) async {
  final give = ref.watch(giveRepositoryProvider);
  final (campaigns, payments, summary) = await (
    give.campaigns(pageSize: 100),
    give.contributions(pageSize: 500),
    ref.watch(contributionSummaryProvider.future),
  ).wait;
  final settled = summary.paidCampaignIds.toSet();
  final lifetime = payments.items
      .where((p) => p.isSuccessful && p.duesPlan == 'Lifetime')
      .firstOrNull;
  final byCampaign = {for (final p in payments.items.where((p) => p.isSuccessful)) p.campaignId: p};
  final years = <int, PaidYear>{};
  for (final c in campaigns) {
    final year = c.membershipYear;
    // Some months paid don't earn the year's certificate unless the member is up to date; a lifetime payment earns every year's.
    if (!c.isMembershipCampaign || year == null || !settled.contains(c.id)) continue;
    final paid = byCampaign[c.id] ?? (year <= DateTime.now().year ? lifetime : null);
    if (paid == null) continue;
    years.putIfAbsent(year, () => PaidYear(year: year, amount: paid.amount, paidOn: paid.date));
  }
  return years.values.toList()..sort((a, b) => b.year.compareTo(a.year));
}

class CertificateScreen extends ConsumerStatefulWidget {
  const CertificateScreen({super.key});

  @override
  ConsumerState<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends ConsumerState<CertificateScreen> {
  final GlobalKey _sheet = GlobalKey();
  int? _year;
  bool _sharing = false;

  Future<void> _share(PaidYear paid, Rect origin) async {
    setState(() => _sharing = true);
    try {
      final boundary = _sheet.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/membership-certificate-${paid.year}.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          subject: 'Membership certificate ${paid.year}',
          sharePositionOrigin: origin,
        ),
      );
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: ToastContent.error(ApiException.messageFor(e))));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = ref.watch(paidYearsProvider);
    final profile = ref.watch(myProfileProvider);
    final institution = ref.watch(sessionControllerProvider).value?.current?.institution;
    final theme = Theme.of(context);
    Future<void> retry() async {
      ref
        ..invalidate(paidYearsProvider)
        ..invalidate(myProfileProvider);
      await ref.read(paidYearsProvider.future);
    }

    final error = years.error ?? profile.error;
    final Widget body;
    if (error != null) {
      body = ListView(
        children: [
          ErrorState(error: error, onRetry: retry, title: "Your certificate couldn't load"),
        ],
      );
    } else if (!years.hasValue || !profile.hasValue || institution == null) {
      body = ListView(
        padding: const EdgeInsets.all(Gap.page),
        physics: const NeverScrollableScrollPhysics(),
        children: const [
          SkeletonScope(
            label: 'Loading your certificate',
            child: AspectRatio(
              aspectRatio: 297 / 210,
              child: Skeleton(height: double.infinity),
            ),
          ),
        ],
      );
    } else if (years.value!.isEmpty) {
      body = ListView(
        children: [
          EmptyState(
            scene: Scene.certificate,
            steps: const [
              'Pay your membership dues',
              'Your payment is confirmed',
              'Your certificate appears here to save or share',
            ],
            title: 'No certificate yet',
            message: 'Once your membership dues are paid, your certificate shows here.',
            action: 'Go to Give',
            onAction: () => context.go(Routes.give),
          ),
        ],
      );
    } else {
      final all = years.value!;
      final paid = all.firstWhere((p) => p.year == _year, orElse: () => all.first);
      body = ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
        children: [
          if (all.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedTabs<int>(
                slotWidth: 88,
                options: [for (final p in all) (p.year, '${p.year}')],
                selected: paid.year,
                onChanged: (v) => setState(() => _year = v),
              ),
            ),
            const SizedBox(height: Gap.lg),
          ],
          Semantics(
            label:
                'Certificate of membership for ${paid.year}, ${profile.value!.fullName}, '
                '${institution.name}',
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border.all(color: AppColors.border)),
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _sheet,
                    child: CertificateSheet(
                      institution: institution,
                      profile: profile.value!,
                      paid: paid,
                      settings: ref.watch(communitySettingsProvider).orDefault,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Gap.xl),
          Builder(
            builder: (button) => FilledButton.icon(
              onPressed: _sharing
                  ? null
                  : () {
                      final box = button.findRenderObject()! as RenderBox;
                      unawaited(_share(paid, box.localToGlobal(Offset.zero) & box.size));
                    },
              icon: const Icon(Icons.ios_share, size: 20),
              label: Text(_sharing ? 'Preparing…' : 'Share or save'),
            ),
          ),
          const SizedBox(height: Gap.md),
          Text(
            'Saved as an image you can send, print or keep in your photos.',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Membership certificate')),
      body: body,
    );
  }
}

/// The certificate itself, drawn at a fixed A4-landscape size so the shared image is the same on
/// every phone. The institution's colour frames it; everything else stays plain.
class CertificateSheet extends StatelessWidget {
  const CertificateSheet({
    required this.institution,
    required this.profile,
    required this.paid,
    required this.settings,
    super.key,
  });

  final InstitutionSummary institution;
  final MemberProfile profile;
  final PaidYear paid;
  final CommunitySettings settings;

  static const width = 842.0;
  static const height = 595.0;

  @override
  Widget build(BuildContext context) {
    final brand = parseHexColor(institution.primaryColorHex) ?? AppColors.platformPrimary;
    const ink = AppColors.foreground;
    TextStyle text(double size, {FontWeight weight = FontWeight.w400, Color color = ink}) =>
        TextStyle(
          fontFamily: 'IBMPlexSans',
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: 1.25,
          decoration: TextDecoration.none,
        );
    final number = profile.memberNumber ?? '';
    // A long number gets a line of its own: in the row, it would shrink every other detail with it.
    final longNumber = number.length > 16;
    final details = <(String, String)>[
      if (number.isNotEmpty && !longNumber) ('MEMBER NO.', number),
      if (settings.hasGraduationYears && (profile.graduationYear ?? 0) > 0)
        ('YEAR', settings.yearLabel(profile.graduationYear!)),
      ('DUES PAID', Format.money(paid.amount)),
      // A record to keep: always the full date, never the short in-year form.
      ('PAID ON', DateFormat('d MMMM yyyy').format(paid.paidOn.toLocal())),
    ];

    return Container(
      width: width,
      height: height,
      color: Colors.white,
      padding: const EdgeInsets.all(18),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: brand, width: 3)),
        padding: const EdgeInsets.all(5),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: brand.withValues(alpha: 0.35))),
          padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 40),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  InstitutionMark(institution: institution, size: 44),
                  const SizedBox(width: 14),
                  Flexible(
                    child: Text(
                      institution.name.toUpperCase(),
                      style: text(
                        15,
                        weight: FontWeight.w600,
                        color: brand,
                      ).copyWith(letterSpacing: 2),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text('Certificate of Membership', style: text(40, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(
                '${paid.year} MEMBERSHIP YEAR',
                style: text(
                  13,
                  weight: FontWeight.w500,
                  color: AppColors.mutedForeground,
                ).copyWith(letterSpacing: 3),
              ),
              const SizedBox(height: 34),
              Text('This certifies that', style: text(15, color: AppColors.mutedForeground)),
              const SizedBox(height: 8),
              Text(
                profile.fullName.isEmpty ? 'Member' : profile.fullName,
                style: text(34, weight: FontWeight.w600, color: brand),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Container(width: 320, height: 1, color: AppColors.borderEmphasis),
              const SizedBox(height: 12),
              Text(
                'has paid membership dues for ${paid.year}.',
                style: text(15, color: AppColors.mutedForeground),
              ),
              const Spacer(),
              if (longNumber) ...[
                Text(
                  'MEMBER NO.',
                  style: text(
                    10,
                    weight: FontWeight.w600,
                    color: brand,
                  ).copyWith(letterSpacing: 1.5),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(number, style: text(14, weight: FontWeight.w600)),
                ),
                const SizedBox(height: 14),
              ],
              // Shrinks rather than overflows when a community's details run long.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    for (var i = 0; i < details.length; i++) ...[
                      if (i > 0) Container(width: 1, height: 30, color: AppColors.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Column(
                          children: [
                            Text(
                              details[i].$1,
                              style: text(
                                10,
                                weight: FontWeight.w600,
                                color: brand,
                              ).copyWith(letterSpacing: 1.5),
                            ),
                            const SizedBox(height: 4),
                            Text(details[i].$2, style: text(14, weight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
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
