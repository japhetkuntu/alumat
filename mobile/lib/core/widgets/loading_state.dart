import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

/// What a screen is waiting for. Each has its own words and the shape of the content to come.
enum Loading {
  people('Finding your classmates', Icons.person_search_rounded, _Shape.people),
  events('Checking what’s on', Icons.event_rounded, _Shape.dated),
  threads('Catching up on the conversation', Icons.forum_rounded, _Shape.threads),
  chats('Opening your messages', Icons.chat_bubble_rounded, _Shape.people),
  requests('Seeing who wants to connect', Icons.person_add_rounded, _Shape.people),
  jobs('Looking for open roles', Icons.work_rounded, _Shape.jobs),
  news('Getting the latest news', Icons.campaign_rounded, _Shape.news),
  albums('Developing the photos', Icons.photo_library_rounded, _Shape.grid),
  products('Stocking the shelves', Icons.storefront_rounded, _Shape.grid),
  orders('Tracking your orders', Icons.local_shipping_rounded, _Shape.tracked),
  services('Getting the services list', Icons.description_rounded, _Shape.rows),
  serviceRequests('Checking on your requests', Icons.hourglass_top_rounded, _Shape.tracked),
  notifications('Seeing what you missed', Icons.notifications_rounded, _Shape.notices),
  polls('Opening the ballot box', Icons.how_to_vote_rounded, _Shape.bars),
  ranks('Counting up the year groups', Icons.emoji_events_rounded, _Shape.bars),
  mentors('Finding mentors for you', Icons.school_rounded, _Shape.people),
  stories('Gathering member stories', Icons.star_rounded, _Shape.cards),
  resources('Opening the library', Icons.folder_rounded, _Shape.rows),
  businesses('Visiting member businesses', Icons.storefront_rounded, _Shape.rows),
  groups('Gathering your groups', Icons.groups_rounded, _Shape.rows),
  calendar('Lining up your dates', Icons.calendar_month_rounded, _Shape.dated),
  blocked('Checking your blocked list', Icons.verified_user_rounded, _Shape.people),
  map('Finding members on the map', Icons.public_rounded, _Shape.people),
  giving('Seeing what’s open for giving', Icons.volunteer_activism_rounded, _Shape.rows),

  // One thing being opened. These caption a page's own skeleton.
  event('Getting the event details', Icons.event_rounded, _Shape.rows),
  fundraiser('Opening the fundraiser', Icons.volunteer_activism_rounded, _Shape.rows),
  job('Opening the role', Icons.work_rounded, _Shape.rows),
  article('Opening the story', Icons.campaign_rounded, _Shape.rows),
  thread('Opening the discussion', Icons.forum_rounded, _Shape.rows),
  group('Opening the group', Icons.groups_rounded, _Shape.rows),
  poll('Getting the ballot ready', Icons.how_to_vote_rounded, _Shape.rows),
  business('Opening the business', Icons.storefront_rounded, _Shape.rows),
  story('Opening their story', Icons.star_rounded, _Shape.rows),
  resource('Fetching it from the library', Icons.folder_rounded, _Shape.rows),
  product('Taking it off the shelf', Icons.shopping_bag_rounded, _Shape.rows),
  service('Getting the service details', Icons.description_rounded, _Shape.rows),
  chat('Opening your chat', Icons.chat_bubble_rounded, _Shape.rows),
  invites('Getting your invite link', Icons.person_add_rounded, _Shape.rows);

  Loading(this.message, this.icon, this._shape);

  final String message;
  final IconData icon;
  final _Shape _shape;
}

enum _Shape { people, dated, threads, jobs, news, grid, tracked, rows, notices, bars, cards }

/// A list or grid that is still loading: one line saying what for, above a skeleton in the shape
/// of what will appear.
class LoadingState extends StatelessWidget {
  const LoadingState(this.kind, {this.count = 4, super.key});

  final Loading kind;
  final int count;

  @override
  Widget build(BuildContext context) => SkeletonScope(
    label: kind.message,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LoadingCaption(kind),
        const SizedBox(height: Gap.md),
        _body(),
      ],
    ),
  );

  Widget _list(Widget Function(int i) row, {int? n}) =>
      PanelList(children: [for (var i = 0; i < (n ?? count); i++) row(i)]);

  Widget _pad(Widget child) => Padding(padding: const EdgeInsets.all(Gap.lg), child: child);

  Widget _lines(int i, {bool third = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FractionallySizedBox(
        widthFactor: const [0.82, 0.64, 0.74, 0.56][i % 4],
        child: const Skeleton(height: 15),
      ),
      const SizedBox(height: Gap.sm),
      FractionallySizedBox(
        widthFactor: const [0.5, 0.62, 0.42, 0.55][i % 4],
        child: const Skeleton(height: 12),
      ),
      if (third) ...[
        const SizedBox(height: Gap.sm),
        const FractionallySizedBox(widthFactor: 0.3, child: Skeleton(height: 10)),
      ],
    ],
  );

  Widget _round(double size) => ClipOval(
    child: Skeleton(width: size, height: size),
  );

  Widget _body() => switch (kind._shape) {
    _Shape.people => _list(
      (i) => _pad(
        Row(
          children: [
            _round(46),
            const SizedBox(width: Gap.md),
            Expanded(child: _lines(i)),
          ],
        ),
      ),
    ),
    _Shape.dated => _list(
      (i) => _pad(
        Row(
          children: [
            const Skeleton(width: 50, height: 54),
            const SizedBox(width: Gap.md),
            Expanded(child: _lines(i, third: true)),
          ],
        ),
      ),
    ),
    _Shape.threads => _list(
      (i) => _pad(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _round(40),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Skeleton(width: 96, height: 20),
                  const SizedBox(height: Gap.sm),
                  _lines(i, third: true),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    _Shape.jobs => _list(
      (i) => _pad(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _lines(i),
            const SizedBox(height: Gap.md),
            const Row(
              children: [
                Skeleton(width: 74, height: 24),
                SizedBox(width: Gap.sm),
                Skeleton(width: 92, height: 24),
              ],
            ),
          ],
        ),
      ),
    ),
    _Shape.news => _list(
      (i) => _pad(
        Row(
          children: [
            Expanded(child: _lines(i, third: true)),
            const SizedBox(width: Gap.md),
            const Skeleton(width: 84, height: 72),
          ],
        ),
      ),
    ),
    _Shape.notices => _list(
      (i) => _pad(
        Row(
          children: [
            _round(34),
            const SizedBox(width: Gap.md),
            Expanded(child: _lines(i)),
          ],
        ),
      ),
    ),
    _Shape.rows => _list(
      (i) => _pad(
        Row(
          children: [
            const Skeleton(width: 52, height: 52),
            const SizedBox(width: Gap.md),
            Expanded(child: _lines(i)),
          ],
        ),
      ),
    ),
    _Shape.tracked => _list(
      (i) => _pad(
        Column(
          children: [
            Row(
              children: [
                const Skeleton(width: 48, height: 48),
                const SizedBox(width: Gap.md),
                Expanded(child: _lines(i)),
              ],
            ),
            const SizedBox(height: Gap.lg),
            Row(
              children: [
                _round(22),
                const Expanded(child: Skeleton(height: 4)),
                _round(22),
                const Expanded(child: Skeleton(height: 4)),
                _round(22),
              ],
            ),
          ],
        ),
      ),
      n: 3,
    ),
    _Shape.bars => _list(
      (i) => _pad(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Skeleton(width: 140, height: 15),
            const SizedBox(height: Gap.md),
            FractionallySizedBox(
              widthFactor: const [0.95, 0.7, 0.52, 0.34][i % 4],
              child: const Skeleton(height: 18),
            ),
          ],
        ),
      ),
    ),
    _Shape.grid => GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      crossAxisCount: 2,
      mainAxisSpacing: Gap.md,
      crossAxisSpacing: Gap.md,
      childAspectRatio: 0.82,
      children: [
        for (var i = 0; i < 4; i++)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Skeleton(width: double.infinity, height: double.infinity),
              ),
              const SizedBox(height: Gap.sm),
              Skeleton(width: i.isEven ? 120 : 94),
              const SizedBox(height: Gap.xs),
              const Skeleton(width: 60, height: 11),
            ],
          ),
      ],
    ),
    _Shape.cards => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 2; i++) ...[
          if (i > 0) const SizedBox(height: Gap.xl),
          const AspectRatio(aspectRatio: 1.7, child: Skeleton(height: double.infinity)),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              _round(40),
              const SizedBox(width: Gap.md),
              Expanded(child: _lines(i)),
            ],
          ),
        ],
      ],
    ),
  };
}

/// "Finding your classmates", with its icon breathing gently. Sits above a skeleton.
class LoadingCaption extends StatefulWidget {
  const LoadingCaption(this.kind, {super.key});

  final Loading kind;

  @override
  State<LoadingCaption> createState() => _LoadingCaptionState();
}

class _LoadingCaptionState extends State<LoadingCaption> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  /// Past this the wait is worth acknowledging, so it doesn't look stuck.
  Timer? _patience;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _patience = Timer(const Duration(seconds: 7), () => setState(() => _slow = true));
  }

  @override
  void dispose() {
    _patience?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final still = MediaQuery.disableAnimationsOf(context);
    final icon = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: primary.withValues(alpha: 0.10), shape: BoxShape.circle),
      child: Icon(widget.kind.icon, size: 18, color: primary),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (still)
          icon
        else
          ScaleTransition(
            scale: Tween<double>(
              begin: 0.88,
              end: 1.06,
            ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
            child: icon,
          ),
        const SizedBox(width: Gap.sm),
        Flexible(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              _slow ? 'Taking longer than usual. Hang on…' : widget.kind.message,
              key: ValueKey(_slow),
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
            ),
          ),
        ),
      ],
    );
  }
}
