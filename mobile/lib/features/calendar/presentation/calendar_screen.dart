import 'package:alumunion_app/app/open_route.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/date_block.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/segmented_tabs.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/calendar/domain/calendar_models.dart';
import 'package:alumunion_app/features/calendar/presentation/calendar_providers.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// `Saturday 19 December`, with the year when it is not this year: as dates read elsewhere in the app.
String _longDay(DateTime d) =>
    DateFormat(d.year == DateTime.now().year ? 'EEEE d MMMM' : 'EEEE d MMMM y').format(d);

/// Events and payment deadlines on one calendar: a month to browse by day, and what is coming up next.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  /// Null until the member picks: then "Mine" if anything is theirs, else everything.
  bool? _mineOnly;
  late DateTime _selected = _dayOf(DateTime.now());
  late DateTime _month = DateTime(_selected.year, _selected.month);

  Future<void> _refresh() async {
    ref
      ..invalidate(myRsvpsProvider)
      ..invalidate(contributionSummaryProvider)
      ..invalidate(calendarEntriesProvider);
    await ref.read(calendarEntriesProvider.future);
  }

  void _select(DateTime day) => setState(() {
    _selected = day;
    _month = DateTime(day.year, day.month);
  });

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(calendarEntriesProvider);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: RefreshIndicator.adaptive(
        onRefresh: _refresh,
        child: switch (entries) {
          AsyncValue(:final value?) when value.isEmpty => ListView(
            children: [
              EmptyState(
                scene: Scene.calendar,
                title: 'Nothing scheduled yet',
                message:
                    '${_sources(settings)} show here by date, so you can see what is coming '
                    'and what needs you.',
              ),
            ],
          ),
          AsyncValue(:final value?) => _body(context, value),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, title: "The calendar couldn't load", onRetry: _refresh),
            ],
          ),
          _ => const _CalendarSkeleton(),
        },
      ),
    );
  }

  static String _sources(CommunitySettings settings) =>
      switch ((settings.has(Feature.events), settings.has(Feature.contributions))) {
        (true, true) => 'Events, dues and fundraiser deadlines',
        (true, false) => 'Events',
        (false, true) => 'Dues and fundraiser deadlines',
        _ => 'Activities',
      };

  Widget _body(BuildContext context, List<CalendarEntry> all) {
    final theme = Theme.of(context);
    final today = _dayOf(DateTime.now());
    final mineOnly = _mineOnly ?? all.any((e) => e.mine);
    final shown = mineOnly ? all.where((e) => e.mine).toList() : all;
    final byDay = <DateTime, List<CalendarEntry>>{};
    for (final e in shown) {
      (byDay[e.day] ??= []).add(e);
    }
    final onDay = byDay[_selected] ?? const <CalendarEntry>[];
    final next = shown.where((e) => !e.day.isBefore(today)).take(8).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedTabs<bool>(
            options: const [(true, 'Mine'), (false, 'Everything')],
            selected: mineOnly,
            onChanged: (v) => setState(() => _mineOnly = v),
          ),
        ),
        const SizedBox(height: Gap.sm),
        Text(
          mineOnly
              ? 'Events you are going to, and your dues.'
              : 'Every event and payment deadline in your community.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: Gap.lg),
        Panel(
          padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.xs, Gap.sm, Gap.sm),
          child: _MonthGrid(
            month: _month,
            selected: _selected,
            today: today,
            byDay: byDay,
            onSelect: _select,
            onMonth: (m) => setState(() => _month = m),
          ),
        ),
        const SizedBox(height: Gap.xl),
        SectionHeader(
          _longDay(_selected),
          subtitle: _selected == today ? 'Today' : null,
          action: _selected == today ? null : 'Today',
          onAction: _selected == today ? null : () => _select(today),
        ),
        if (onDay.isEmpty)
          const EmptyNote(icon: Icons.event_available_rounded, text: 'Nothing on this day.')
        else
          PanelList(children: [for (final e in onDay) _EntryRow(e, today: today, showDate: false)]),
        const SizedBox(height: Gap.xl),
        const SectionHeader('Coming up'),
        if (next.isEmpty)
          Panel(
            child: Text(
              mineOnly
                  ? 'Nothing coming up that needs you. Everything shows the rest.'
                  : 'Nothing is coming up yet.',
              style: theme.textTheme.bodyMedium,
            ),
          )
        else
          PanelList(children: [for (final e in next) _EntryRow(e, today: today)]),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.today,
    required this.byDay,
    required this.onSelect,
    required this.onMonth,
  });

  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final Map<DateTime, List<CalendarEntry>> byDay;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime> onMonth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = MaterialLocalizations.of(context);
    final firstWeekday = l10n.firstDayOfWeekIndex; // 0 is Sunday
    final weekdays = [for (var i = 0; i < 7; i++) l10n.narrowWeekdays[(firstWeekday + i) % 7]];
    final first = DateTime(month.year, month.month);
    final lead = (first.weekday % 7 - firstWeekday + 7) % 7;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final rows = ((lead + days) / 7).ceil();

    Widget cell(int index) {
      final n = index - lead + 1;
      if (n < 1 || n > days) return const SizedBox(height: 48);
      final day = DateTime(month.year, month.month, n);
      return _DayCell(
        day: day,
        entries: byDay[day] ?? const [],
        selected: day == selected,
        today: day == today,
        onTap: () => onSelect(day),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(DateFormat.yMMMM().format(month), style: theme.textTheme.titleMedium),
              ),
            ),
            IconButton(
              tooltip: 'Previous month',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => onMonth(DateTime(month.year, month.month - 1)),
            ),
            IconButton(
              tooltip: 'Next month',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => onMonth(DateTime(month.year, month.month + 1)),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final w in weekdays)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Gap.xs),
                    child: Text(w, textAlign: TextAlign.center, style: theme.textTheme.labelSmall),
                  ),
                ),
            ],
          ),
        ),
        for (var r = 0; r < rows; r++)
          Row(children: [for (var c = 0; c < 7; c++) Expanded(child: cell(r * 7 + c))]),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.entries,
    required this.selected,
    required this.today,
    required this.onTap,
  });

  final DateTime day;
  final List<CalendarEntry> entries;
  final bool selected;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final allDone = entries.isNotEmpty && entries.every((e) => e.done);
    final ink = selected ? scheme.onPrimary : (today ? scheme.primary : AppColors.foreground);
    final marker = entries.isEmpty
        ? Colors.transparent
        : selected
        ? scheme.onPrimary
        : allDone
        ? AppColors.mutedForeground
        : scheme.primary;
    final count = entries.length;
    return Semantics(
      button: true,
      selected: selected,
      label: [
        _longDay(day),
        if (today) 'today',
        if (count == 1) '1 thing on',
        if (count > 1) '$count things on',
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Corner.control),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          height: 48,
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Corner.control),
            color: selected ? scheme.primary : scheme.primary.withValues(alpha: 0),
            border: today && !selected ? Border.all(color: scheme.primary) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(
                  color: ink,
                  fontWeight: today || selected ? FontWeight.w600 : FontWeight.w400,
                  fontFeatures: tabularFigures,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: marker, shape: BoxShape.circle),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow(this.entry, {required this.today, this.showDate = true});

  final CalendarEntry entry;
  final DateTime today;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final past = e.day.isBefore(today);
    final tag = switch (e.kind) {
      CalendarKind.event when e.done => const Tag('Going', tone: TagTone.success),
      CalendarKind.event when past => const Tag('Past'),
      CalendarKind.dues when e.done => const Tag('Paid', tone: TagTone.success),
      CalendarKind.dues => const Tag('Due', tone: TagTone.warning),
      CalendarKind.fundraiser when e.done => const Tag('Given', tone: TagTone.success),
      _ => null,
    };
    final icon = switch (e.kind) {
      CalendarKind.event => Icons.event_outlined,
      CalendarKind.dues => Icons.badge_outlined,
      CalendarKind.fundraiser => Icons.volunteer_activism_outlined,
    };
    return ListTile(
      leading: showDate
          ? DateBlock(e.when, size: 44)
          : SizedBox.square(dimension: 44, child: Icon(icon, color: AppColors.mutedForeground)),
      title: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(e.detail, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: tag,
      onTap: () => openRoute(context, e.route),
    );
  }
}

class _CalendarSkeleton extends StatelessWidget {
  const _CalendarSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonScope(
    label: 'Loading the calendar',
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        const LoadingCaption(Loading.calendar),
        const SizedBox(height: Gap.lg),
        const Skeleton(height: 40),
        const SizedBox(height: Gap.xl),
        const Skeleton(width: 140, height: 20),
        const SizedBox(height: Gap.md),
        for (var r = 0; r < 5; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                for (var c = 0; c < 7; c++)
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 2),
                      child: Skeleton(height: 44),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: Gap.xl),
        for (var i = 0; i < 3; i++) ...[const SkeletonRow(), const SizedBox(height: Gap.lg)],
      ],
    ),
  );
}
