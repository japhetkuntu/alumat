import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/forms/question_fields.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/stages.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/services/data/services_repository.dart';
import 'package:alumunion_app/features/services/domain/service_models.dart';
import 'package:alumunion_app/features/services/presentation/services_providers.dart';
import 'package:alumunion_app/features/services/presentation/services_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(myRequestsProvider);
    final services = ref.watch(servicesByIdProvider).value ?? const {};
    Future<void> refresh() async {
      ref
        ..invalidate(myRequestsProvider)
        ..invalidate(servicesByIdProvider);
      await ref.read(myRequestsProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Your requests')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (requests) {
          AsyncValue(:final value?) when value.items.isEmpty => ListView(
            children: [
              EmptyState(
                scene: Scene.requests,
                steps: const [
                  'Choose a service and fill in the form',
                  'Pay, if it has a fee',
                  'Follow each step here until it is done',
                ],
                title: 'No requests yet',
                message: 'When you request a service, each step shows here from sent to done.',
                action: 'See services',
                onAction: () => context.go(Routes.services),
              ),
            ],
          ),
          AsyncValue(:final value?) => ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xl),
            children: [
              PanelList(
                children: [
                  for (final r in value.items)
                    _RequestTile(
                      request: r,
                      stages: services[r.serviceTypeId]?.stages ?? const [],
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => RequestScreen(request: r))),
                    ),
                ],
              ),
              LoadMoreFooter(
                list: value,
                onLoadMore: () => ref.read(myRequestsProvider.notifier).loadMore(),
              ),
            ],
          ),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, onRetry: refresh, title: "Your requests couldn't load"),
            ],
          ),
          _ => ListView(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xs),
            physics: const NeverScrollableScrollPhysics(),
            children: const [LoadingState(Loading.serviceRequests)],
          ),
        },
      ),
    );
  }
}

/// What a request's state says in a word or two, and how it is coloured.
(String, TagTone) requestTag(ServiceRequest r, List<String> stages) => switch (r.stateFor(stages)) {
  RequestState.unpaid => ('Not paid', TagTone.warning),
  RequestState.failed => ('Payment failed', TagTone.danger),
  RequestState.done => (r.currentStage.isEmpty ? 'Complete' : r.currentStage, TagTone.success),
  RequestState.inProgress => (
    r.currentStage.isEmpty ? 'In progress' : r.currentStage,
    TagTone.brand,
  ),
};

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.request, required this.stages, required this.onTap});

  final ServiceRequest request;
  final List<String> stages;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (tag, tone) = requestTag(request, stages);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox.square(dimension: 48, child: ServiceImage(url: null)),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(request.serviceTypeName, style: theme.textTheme.titleSmall),
                      ),
                      const SizedBox(width: Gap.sm),
                      Text(
                        Format.money(request.amount),
                        style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Request ${request.requestNumber} · ${Format.date(request.createdAt)}',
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

/// One request: where it stands, what the institution has said, and what the member sent.
class RequestScreen extends ConsumerStatefulWidget {
  const RequestScreen({required this.request, super.key});

  final ServiceRequest request;

  @override
  ConsumerState<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends ConsumerState<RequestScreen> {
  bool _checking = false;

  /// The request as the latest list has it, so a payment check shows straight away.
  ServiceRequest get _request =>
      ref
          .watch(myRequestsProvider)
          .value
          ?.items
          .where((r) => r.id == widget.request.id)
          .firstOrNull ??
      widget.request;

  Future<void> _checkPayment(String reference) async {
    setState(() => _checking = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final status = await ref.read(servicesRepositoryProvider).status(reference);
      ref.invalidate(myRequestsProvider);
      messenger.showSnackBar(
        SnackBar(
          content: ToastContent(switch (status.status) {
            'Successful' => 'Payment received. Your request is on its way.',
            'Failed' => 'The payment did not go through. Nothing was charged.',
            _ => 'Paystack has not confirmed this payment yet. Try again in a few minutes.',
          }),
        ),
      );
    } on Object catch (e, stack) {
      messenger.showSnackBar(
        SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = _request;
    final service = ref.watch(servicesByIdProvider).value?[r.serviceTypeId];
    final stages = service?.stages ?? const <String>[];
    final (tag, tone) = requestTag(r, stages);
    final institution =
        ref.watch(sessionControllerProvider).value?.current?.institution.name ?? 'Your institution';
    final updates = [...r.updates]..sort((a, b) => b.changedAt.compareTo(a.changedAt));
    final muted = theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground);

    // Answers in the order the service asks them, labelled by its questions. A question the service has
    // since dropped still shows, under its own key.
    final asked = service?.fields ?? const [];
    final labels = {for (final f in asked) f.key: f.label};
    final types = {for (final f in asked) f.key: f.type};
    final keys = [
      ...asked
          .map((f) => f.key)
          .where((k) => r.fieldAnswers.containsKey(k) || r.attachments.containsKey(k)),
      ...{...r.fieldAnswers.keys, ...r.attachments.keys}.where((k) => !labels.containsKey(k)),
    ];

    return Scaffold(
      appBar: AppBar(title: Text('Request ${r.requestNumber}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
        children: [
          Text(r.serviceTypeName, style: theme.textTheme.headlineSmall),
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              Tag(tag, tone: tone),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(
                  r.paid && r.confirmedAt != null
                      ? 'Paid ${Format.date(r.confirmedAt!)}'
                      : 'Sent ${Format.date(r.createdAt)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          if (r.paymentStatus == 'Pending') ...[
            const SizedBox(height: Gap.md),
            Text(
              'Paystack has not confirmed this payment yet. Your request starts moving once it does. '
              'If you closed the payment page before paying, request the service again.',
              style: muted,
            ),
            if (r.transactionRef case final ref? when ref.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: _checking ? null : () => _checkPayment(ref),
                  child: Text(_checking ? 'Checking…' : 'Check payment'),
                ),
              ),
            ],
          ],
          if (r.paymentStatus == 'Failed') ...[
            const SizedBox(height: Gap.md),
            Text(
              'The payment did not go through, so this request was not sent. Nothing was charged.',
              style: muted,
            ),
          ],
          if (r.paid) ...[
            const SizedBox(height: Gap.xl),
            if (stages.isNotEmpty)
              StageList(stages: stages, current: stages.indexOf(r.currentStage))
            else
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Now at: '),
                    TextSpan(
                      text: r.currentStage.isEmpty ? 'Sent' : r.currentStage,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                style: theme.textTheme.bodyMedium,
              ),
            const SizedBox(height: Gap.md),
            Text(
              '$institution handles this request. Ask them about timing.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (r.paid && updates.isNotEmpty) ...[
            const SizedBox(height: Gap.xl),
            Text('From $institution', style: theme.textTheme.titleSmall),
            for (final u in updates)
              UpdateRow(
                title: u.stage ?? 'Update',
                when: u.changedAt,
                note: u.note,
                by: u.changedByStaffName,
                attachment: u.attachmentUrl,
              ),
          ],
          if (keys.isNotEmpty) ...[
            const SizedBox(height: Gap.xl),
            Text('What you sent', style: theme.textTheme.titleSmall),
            const SizedBox(height: Gap.xs),
            for (final k in keys)
              _AnswerRow(
                label: labels[k] ?? k,
                value: r.fieldAnswers[k],
                file: r.attachments[k],
                isDate: types[k] == 'Date',
              ),
          ],
          const SizedBox(height: Gap.xl),
          const Divider(height: 1),
          const SizedBox(height: Gap.lg),
          Row(
            children: [
              Expanded(child: Text('Amount', style: theme.textTheme.titleMedium)),
              Text(
                Format.money(r.amount),
                style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  const _AnswerRow({required this.label, this.value, this.file, this.isDate = false});

  final String label;
  final String? value;
  final String? file;
  final bool isDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = isDate ? DateTime.tryParse(value ?? '') : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          if (file != null && file!.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                ),
                icon: Icon(
                  isPicture(file!) ? Icons.image_outlined : Icons.description_outlined,
                  size: 18,
                ),
                onPressed: () => openLink(context, Uri.parse(file!), title: label),
                label: const Text('View file'),
              ),
            )
          else
            Text(
              date != null ? Format.date(date) : (value ?? ''),
              style: theme.textTheme.bodyMedium,
            ),
        ],
      ),
    );
  }
}
