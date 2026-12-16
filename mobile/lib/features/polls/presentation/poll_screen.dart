import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/give/presentation/campaign_tile.dart' show ProgressLine;
import 'package:alumunion_app/features/polls/data/polls_repository.dart';
import 'package:alumunion_app/features/polls/domain/poll_models.dart';
import 'package:alumunion_app/features/polls/presentation/polls_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// One poll: the ballot while it is open to the member, then a receipt, a preview of the
/// aspirants before it opens, and the figures once members may see them.
class PollScreen extends ConsumerWidget {
  const PollScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final poll = ref.watch(pollProvider(id));
    Future<void> refresh() async {
      ref.invalidate(pollProvider(id));
      final p = await ref.read(pollProvider(id).future);
      if (p.resultsVisible) ref.invalidate(pollResultsProvider(id));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Poll')),
      body: switch (poll) {
        AsyncValue(:final value?) => RefreshIndicator.adaptive(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
            children: [
              _Header(poll: value),
              const SizedBox(height: Gap.lg),
              if (value.hasVoted) ...[_Receipt(poll: value), const SizedBox(height: Gap.lg)],
              if (value.canVote) _Ballot(key: ValueKey(value.id), poll: value),
              if (value.state == PollState.scheduled) _Preview(poll: value),
              if (!value.resultsVisible && value.state != PollState.scheduled)
                _Waiting(poll: value),
              if (value.resultsVisible) _ResultsSection(id: value.id),
            ],
          ),
        ),
        AsyncValue(:final error?) => ErrorState(
          error: error,
          onRetry: refresh,
          title: (error is ApiException && error.statusCode == 404)
              ? 'We could not find that poll'
              : "The poll couldn't load",
        ),
        _ => const SkeletonScope(
          caption: LoadingCaption(Loading.poll),
          label: 'Loading the poll',
          child: Padding(
            padding: EdgeInsets.all(Gap.page),
            child: PanelList(children: [SkeletonRow(), SkeletonRow(), SkeletonRow()]),
          ),
        ),
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.poll});

  final PollDetail poll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = poll;
    final left = Format.left(p.closesAt);
    final (String tag, TagTone tone, String timing) = switch (p.state) {
      PollState.scheduled => ('Opens soon', TagTone.warning, 'Opens ${Format.dateTime(p.opensAt)}'),
      PollState.closed => (
        'Voting closed',
        TagTone.neutral,
        'Closed ${Format.dateTime(p.closesAt)}',
      ),
      _ => (
        'Voting open',
        TagTone.success,
        'Closes ${Format.dateTime(p.closesAt)}${left == null ? '' : ' · $left left'}',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tag(tag, tone: tone),
        const SizedBox(height: Gap.sm),
        Text(p.title, style: theme.textTheme.headlineSmall),
        if ((p.description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: Gap.sm),
          Text(p.description!.trim(), style: theme.textTheme.bodyLarge),
        ],
        const SizedBox(height: Gap.sm),
        Text('$timing · For ${p.audience}', style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.poll});

  final PollDetail poll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle_outline, color: theme.colorScheme.primary),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your vote is in', style: theme.textTheme.titleMedium),
                if (poll.votedAt != null)
                  Text('Cast ${Format.dateTime(poll.votedAt!)}', style: theme.textTheme.bodySmall),
                const SizedBox(height: Gap.xs),
                Text(
                  'Thank you for taking part. What you chose is not stored against your name, so '
                  'nobody can look it up, and it cannot be changed.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.poll});

  final PollDetail poll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = switch (poll) {
      PollDetail(state: PollState.closed, hasVoted: false) => "You didn't vote in this one. Voting has closed and the results have not been announced yet.",
      PollDetail(state: PollState.closed) => "Voting has closed. The results have not been announced yet, and you'll be told when they are.",
      PollDetail(hasVoted: true) => "The results aren't out yet. You'll be told when they are.",
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
    );
  }
}

/// The ballot, one position at a time: an introduction, each position, then a review where the
/// member confirms before the whole ballot is sent.
class _Ballot extends ConsumerStatefulWidget {
  const _Ballot({required this.poll, super.key});

  final PollDetail poll;

  @override
  ConsumerState<_Ballot> createState() => _BallotState();
}

class _BallotState extends ConsumerState<_Ballot> {
  /// 0 is the introduction, 1..n the positions, n + 1 the review.
  int _step = 0;
  final _answers = <String, BallotAnswer>{};
  bool _sure = false;
  bool _busy = false;

  List<PollPosition> get _positions => widget.poll.positions;
  int get _total => _positions.length;
  bool get _complete => _positions.every((p) => _answers.containsKey(p.id));

  void _go(int step) {
    setState(() => _step = step);
    // Bring the ballot itself to the top of the screen, past the poll's heading.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 200));
      }
    });
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final id = widget.poll.id;
    try {
      await ref.read(pollsRepositoryProvider).vote(id, {
        for (final p in _positions) p.id: _answers[p.id]!,
      });
      messenger.showSnackBar(const SnackBar(content: ToastContent('Your vote has been recorded.')));
      ref
        ..invalidate(pollProvider(id))
        ..invalidate(pollsProvider)
        ..invalidate(pollResultsProvider(id));
    } on Object catch (e, stack) {
      messenger.showSnackBar(
        SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
      );
      final status = e is ApiException ? e.statusCode : null;
      // A refusal (the ballot changed, voting closed, already voted) means the answers no longer
      // match the poll, so start again from what it is now. A dropped connection says nothing
      // about the ballot: keep the answers so the member can press submit again.
      if (status != null && status < 500) {
        ref
          ..invalidate(pollProvider(id))
          ..invalidate(pollsProvider);
      } else if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_step == 0) return _intro(theme);
    final review = _step == _total + 1;
    final position = review ? null : _positions[_step - 1];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          review ? 'Check your ballot' : 'Position $_step of $_total',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: Gap.sm),
        ProgressLine(review ? 1 : (_step - 1) / _total),
        const SizedBox(height: Gap.lg),
        if (position != null)
          _PositionStep(
            position: position,
            answer: _answers[position.id],
            onAnswer: (a) => setState(() => _answers[position.id] = a),
          )
        else
          _review(theme),
        const SizedBox(height: Gap.xl),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => _go(_step - 1),
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: review
                  ? FilledButton(
                      onPressed: _busy || !_sure || !_complete ? null : _submit,
                      child: Text(_busy ? 'Submitting…' : 'Submit my vote'),
                    )
                  : FilledButton(
                      onPressed: _answers.containsKey(position!.id) ? () => _go(_step + 1) : null,
                      child: Text(_step == _total ? 'Review my ballot' : 'Next'),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _intro(ThemeData theme) {
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: Gap.md),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Before you vote', style: theme.textTheme.titleMedium),
          const SizedBox(height: Gap.md),
          point(
            Icons.lock_outline,
            'Your vote is secret. Nobody, including the administrators, can see who you voted for.',
          ),
          point(
            Icons.format_list_numbered,
            _total == 1
                ? 'There is one question. You can abstain if you prefer not to answer.'
                : 'There are $_total positions, one at a time. You can abstain on any of them.',
          ),
          point(
            Icons.task_alt,
            'You check your answers at the end. Once you submit, your vote is final.',
          ),
          const SizedBox(height: Gap.sm),
          FilledButton(onPressed: () => _go(1), child: const Text('Start voting')),
        ],
      ),
    );
  }

  Widget _review(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Is this what you meant?', style: theme.textTheme.titleMedium),
      const SizedBox(height: Gap.xs),
      Text(
        'Look over each answer. Tap Change to fix one. After you submit, it cannot be undone.',
        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
      ),
      const SizedBox(height: Gap.md),
      PanelList(
        children: [
          for (final (i, p) in _positions.indexed)
            ListTile(
              title: Text(p.title, style: theme.textTheme.bodySmall),
              subtitle: Text(
                describeAnswer(p, _answers[p.id]),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: _answers.containsKey(p.id) ? null : AppColors.destructive,
                ),
              ),
              trailing: TextButton(
                onPressed: _busy ? null : () => _go(i + 1),
                child: Text('Change', semanticsLabel: 'Change ${p.title}'),
              ),
            ),
        ],
      ),
      if (!_complete) ...[
        const SizedBox(height: Gap.sm),
        const Text(
          'Some positions have no answer yet. Tap Change on them.',
          style: TextStyle(color: AppColors.destructive),
        ),
      ],
      const SizedBox(height: Gap.md),
      CheckboxListTile(
        value: _sure,
        onChanged: _busy ? null : (v) => setState(() => _sure = v ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'I have checked my answers. I understand that my vote is final and cannot be changed.',
        ),
      ),
    ],
  );
}

class _PositionStep extends StatelessWidget {
  const _PositionStep({required this.position, required this.answer, required this.onAnswer});

  final PollPosition position;
  final BallotAnswer? answer;
  final ValueChanged<BallotAnswer> onAnswer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = position;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(p.title, style: theme.textTheme.titleLarge),
        if ((p.description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: Gap.xs),
          Text(p.description!.trim(), style: theme.textTheme.bodyMedium),
        ],
        const SizedBox(height: Gap.md),
        if (p.isYesNo && p.aspirants.isNotEmpty) ...[
          _AspirantCard(aspirant: p.aspirants.first, caption: 'The only aspirant'),
          const SizedBox(height: Gap.md),
          Text('Your vote on ${p.title}', style: theme.textTheme.labelLarge),
          const SizedBox(height: Gap.sm),
          for (final c in [BallotChoice.yes, BallotChoice.no]) ...[
            _Option(
              label: c == BallotChoice.yes ? 'Yes' : 'No',
              selected: answer == BallotAnswer(c, p.aspirants.first.id),
              onTap: () => onAnswer(BallotAnswer(c, p.aspirants.first.id)),
            ),
            const SizedBox(height: Gap.sm),
          ],
        ] else
          for (final a in p.aspirants) ...[
            _AspirantCard(
              aspirant: a,
              selected: answer == BallotAnswer(BallotChoice.candidate, a.id),
              onTap: () => onAnswer(BallotAnswer(BallotChoice.candidate, a.id)),
            ),
            const SizedBox(height: Gap.sm),
          ],
        _Option(
          label: 'Abstain: I do not want to vote for this position',
          selected: answer?.choice == BallotChoice.abstain,
          onTap: () => onAnswer(const BallotAnswer(BallotChoice.abstain)),
          quiet: true,
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Abstain means you are choosing not to vote on this one. It still counts as an answer.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// A square, bordered choice; the chosen one gets the community colour and a tick.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.onTap,
    required this.child,
    required this.label,
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: label,
      excludeSemantics: onTap != null,
      child: Material(
        color: selected ? primary.withValues(alpha: 0.06) : AppColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? primary : AppColors.border, width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.onTap,
    this.quiet = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Choice(
      selected: selected,
      onTap: onTap,
      label: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: quiet ? theme.textTheme.bodyMedium : theme.textTheme.titleSmall,
              ),
            ),
            if (selected) Icon(Icons.check, color: theme.colorScheme.primary, size: 20),
          ],
        ),
      ),
    );
  }
}

class _AspirantCard extends StatefulWidget {
  const _AspirantCard({required this.aspirant, this.selected = false, this.onTap, this.caption});

  final PollAspirant aspirant;
  final bool selected;
  final VoidCallback? onTap;
  final String? caption;

  @override
  State<_AspirantCard> createState() => _AspirantCardState();
}

class _AspirantCardState extends State<_AspirantCard> {
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = widget.aspirant;
    final details = (a.details ?? '').trim();
    final long = details.length > 180;
    return _Choice(
      selected: widget.selected,
      onTap: widget.onTap,
      label: widget.onTap == null ? a.name : 'Choose ${a.name}',
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PersonAvatar(name: a.name, photoUrl: a.photoUrl, size: 64),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.name, style: theme.textTheme.titleMedium),
                      if (widget.caption != null)
                        Text(widget.caption!, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              Text(
                details,
                maxLines: _more ? null : 4,
                overflow: _more ? null : TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
              if (long)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 36),
                  ),
                  onPressed: () => setState(() => _more = !_more),
                  child: Text(_more ? 'Show less' : 'Read more about ${a.firstName}'),
                ),
            ],
            if (widget.onTap != null) ...[
              const SizedBox(height: Gap.md),
              Row(
                children: [
                  Icon(
                    widget.selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    size: 20,
                    color: widget.selected ? theme.colorScheme.primary : AppColors.mutedForeground,
                  ),
                  const SizedBox(width: Gap.sm),
                  Text(
                    widget.selected ? 'Selected' : 'Choose ${a.firstName}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: widget.selected ? theme.colorScheme.primary : null,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.poll});

  final PollDetail poll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Meet the aspirants'),
        Text(
          'Voting opens ${Format.dateTime(poll.opensAt)}. You will be told when it does.',
          style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
        ),
        const SizedBox(height: Gap.md),
        for (final p in poll.positions) ...[
          Text(p.title, style: theme.textTheme.titleMedium),
          const SizedBox(height: Gap.sm),
          for (final a in p.aspirants) ...[
            _AspirantCard(aspirant: a),
            const SizedBox(height: Gap.sm),
          ],
          const SizedBox(height: Gap.md),
        ],
      ],
    );
  }
}

class _ResultsSection extends ConsumerWidget {
  const _ResultsSection({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(pollResultsProvider(id));
    final theme = Theme.of(context);
    return switch (results) {
      AsyncValue(:final value?) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(value.state == PollState.closed ? 'Results' : 'Results so far'),
          Text(
            '${value.voted} of ${value.eligible} members voted · ${value.turnout}% turnout',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: Gap.sm),
          ProgressLine(value.eligible == 0 ? 0 : value.voted / value.eligible),
          const SizedBox(height: Gap.lg),
          for (final p in value.positions) ...[
            _PositionResult(result: p),
            const SizedBox(height: Gap.md),
          ],
        ],
      ),
      AsyncValue(:final error?) => ErrorState(
        error: error,
        onRetry: () => ref.invalidate(pollResultsProvider(id)),
        title: "The results couldn't load",
      ),
      _ => const SkeletonScope(
        label: 'Loading the results',
        child: PanelList(children: [SkeletonRow(), SkeletonRow()]),
      ),
    };
  }
}

class _PositionResult extends StatelessWidget {
  const _PositionResult({required this.result});

  final PollPositionResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = result;
    final decided = r.yes + r.no;
    int pct(int n) => decided == 0 ? 0 : (n * 100 / decided).round();
    final verdict = r.isYesNo
        ? switch (r.passed) {
            true => 'Passed: more Yes than No.',
            false => 'Did not pass: more No than Yes.',
            null => decided == 0 ? 'No votes yet.' : 'Tied. Neither side leads.',
          }
        : (r.tied ? 'Tied at the top. Nobody is declared the winner.' : null);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(r.title, style: theme.textTheme.titleMedium),
          const SizedBox(height: Gap.md),
          if (r.isYesNo) ...[
            _Bar(label: 'Yes', votes: r.yes, percent: pct(r.yes), lead: r.yes > r.no),
            _Bar(label: 'No', votes: r.no, percent: pct(r.no), lead: r.no > r.yes),
          ] else
            for (final o in r.options)
              _Bar(
                label: o.name,
                photoUrl: o.photoUrl,
                showFace: true,
                votes: o.votes,
                percent: o.percent.round(),
                lead: o.leads,
              ),
          if (verdict != null) Text(verdict, style: theme.textTheme.bodyMedium),
          if (r.abstained > 0)
            Text(
              '${r.abstained} ${r.abstained == 1 ? 'member' : 'members'} abstained',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.votes,
    required this.percent,
    required this.lead,
    this.photoUrl,
    this.showFace = false,
  });

  final String label;
  final String? photoUrl;
  final bool showFace;
  final int votes;
  final int percent;
  final bool lead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Row(
        children: [
          if (showFace) ...[
            PersonAvatar(name: label, photoUrl: photoUrl, size: 36),
            const SizedBox(width: Gap.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: lead ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium,
                      ),
                    ),
                    if (lead) ...[
                      const Tag('Leads', tone: TagTone.success),
                      const SizedBox(width: Gap.sm),
                    ],
                    Text('$percent% · $votes', style: theme.textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                ProgressLine(percent / 100),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
