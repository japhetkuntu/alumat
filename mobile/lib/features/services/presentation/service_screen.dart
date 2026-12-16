import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/forms/question.dart';
import 'package:alumunion_app/core/forms/question_fields.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/stages.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/give/presentation/checkout.dart';
import 'package:alumunion_app/features/services/data/services_repository.dart';
import 'package:alumunion_app/features/services/domain/service_models.dart';
import 'package:alumunion_app/features/services/presentation/services_providers.dart';
import 'package:alumunion_app/features/services/presentation/services_screen.dart';
import 'package:alumunion_app/features/store/presentation/store_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ServiceScreen extends ConsumerWidget {
  const ServiceScreen({required this.serviceId, super.key});

  final String serviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(serviceTypeProvider(serviceId))) {
        AsyncValue(:final value?) => _ServiceView(service: value),
        AsyncValue(:final error?) => Scaffold(
          appBar: AppBar(),
          body: error is ApiException && error.statusCode == 404
              ? EmptyState(
                  scene: Scene.gone,
                  title: 'No longer offered',
                  message: 'This service has been taken down or renamed.',
                  action: 'See all services',
                  onAction: () => context.go(Routes.services),
                )
              : ErrorState(
                  error: error,
                  title: "This couldn't load",
                  onRetry: () => ref.invalidate(serviceTypeProvider(serviceId)),
                ),
        ),
        _ => Scaffold(
          appBar: AppBar(),
          body: const SkeletonScope(
            caption: LoadingCaption(Loading.service),
            label: 'Loading the service',
            child: Padding(
              padding: EdgeInsets.all(Gap.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(width: 260, height: 26),
                  SizedBox(height: Gap.md),
                  Skeleton(width: 110, height: 20),
                  SizedBox(height: Gap.xl),
                  Skeleton(),
                  SizedBox(height: Gap.sm),
                  Skeleton(width: 280),
                  SizedBox(height: Gap.xl),
                  Skeleton(height: 56),
                  SizedBox(height: Gap.md),
                  Skeleton(height: 56),
                ],
              ),
            ),
          ),
        ),
      };
}

class _ServiceView extends ConsumerStatefulWidget {
  const _ServiceView({required this.service});

  final ServiceType service;

  @override
  ConsumerState<_ServiceView> createState() => _ServiceViewState();
}

class _ServiceViewState extends ConsumerState<_ServiceView> {
  Answers _answers = const Answers();
  Question? _missing;
  bool _busy = false;

  ServiceType get s => widget.service;

  Future<void> _send() async {
    final missing = _answers.missing(s.fields);
    // The form scrolls to the question itself.
    setState(() => _missing = missing);
    if (missing != null) return;
    setState(() => _busy = true);
    final repo = ref.read(servicesRepositoryProvider);
    final outcome = await runCheckout(
      context,
      ref,
      returnPath: 'services/callback',
      start: (callbackUrl) => repo.request(
        s.id,
        answers: _answers.details,
        // The server names each file after its question.
        files: {for (final f in s.fields.where((f) => f.isFile)) f.key: ?_answers.valueOf(f)},
        callbackUrl: callbackUrl,
      ),
      status: repo.status,
      title: s.name,
      amount: s.price,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome == null) return;
    ref.invalidate(myRequestsProvider);
    // Even unconfirmed, the request now exists and shows under Your requests with a way to check payment.
    // Only a failed payment leaves the member here, answers kept, to try again.
    if (outcome != PaymentOutcome.failed) context.pushReplacement(Routes.serviceRequests);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final institution =
        ref.watch(sessionControllerProvider).value?.current?.institution.name ?? 'Your institution';
    final hasImage = s.imageUrl != null && s.imageUrl!.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Service')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxl),
        children: [
          if (hasImage) AspectRatio(aspectRatio: 2, child: ServiceImage(url: s.imageUrl)),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, style: theme.textTheme.headlineSmall),
                const SizedBox(height: Gap.xs),
                Text(
                  Format.money(s.price),
                  style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
                ),
                if (s.description.trim().isNotEmpty) ...[
                  const SizedBox(height: Gap.lg),
                  HtmlBody(s.description),
                ],
                if (s.stages.length > 1) ...[
                  const SizedBox(height: Gap.xl),
                  Text('What happens after you send it', style: theme.textTheme.titleSmall),
                  const SizedBox(height: Gap.md),
                  StageList(stages: s.stages, current: -1),
                ],
                const SizedBox(height: Gap.xl),
                Text('Your request', style: theme.textTheme.titleMedium),
                const SizedBox(height: Gap.md),
                if (s.fields.isEmpty)
                  Text(
                    'Nothing to fill in. Pay to send your request.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                  )
                else
                  QuestionFields(
                    details: s.fields,
                    answers: _answers,
                    missing: _missing,
                    onChanged: (a) => setState(() {
                      _answers = a;
                      if (_missing != null && a.missing([_missing!]) == null) _missing = null;
                    }),
                  ),
                const SizedBox(height: Gap.md),
                Text(
                  '$institution handles this request itself. You pay on a secure Paystack page, '
                  'then follow each step under Your requests.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: FilledButton(
          onPressed: _busy ? null : _send,
          child: Text(_busy ? 'Sending…' : 'Pay ${Format.money(s.price)} and send'),
        ),
      ),
    );
  }
}
