import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/celebrate.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/photo_grid.dart';
import 'package:alumunion_app/core/widgets/photo_header.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/core/widgets/video_cards.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:alumunion_app/features/events/presentation/event_going.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/give/data/give_repository.dart';
import 'package:alumunion_app/features/give/presentation/checkout.dart';
import 'package:alumunion_app/features/give/presentation/give_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({required this.eventId, super.key});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(eventDetailProvider(eventId));
    return switch (event) {
      AsyncValue(:final value?) => _EventView(event: value),
      AsyncValue(:final error?) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          error: error,
          title: "This event couldn't load",
          onRetry: () => ref.invalidate(eventDetailProvider(eventId)),
        ),
      ),
      _ => Scaffold(appBar: AppBar(), body: const _DetailSkeleton()),
    };
  }
}

class _EventView extends ConsumerWidget {
  const _EventView({required this.event});

  final AlumniEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final rsvp = ref.watch(myRsvpsProvider).value?[event.id];
    final cover = event.coverImage;
    final photos = event.photos;

    return Scaffold(
      body: RefreshIndicator.adaptive(
        onRefresh: () async {
          ref.invalidate(eventDetailProvider(event.id));
          await ref.read(eventDetailProvider(event.id).future);
        },
        child: CustomScrollView(
          slivers: [
            if (cover == null)
              const SliverAppBar(pinned: true)
            else
              SliverAppBar(
                pinned: true,
                expandedHeight: 220,
                leading: const PhotoBackButton(),
                backgroundColor: AppColors.background,
                flexibleSpace: FlexibleSpaceBar(
                  background: UnderStatusBar(
                    child: Semantics(
                      button: true,
                      label: photos.length > 1
                          ? 'See all ${photos.length} photos'
                          : 'See the photo',
                      child: GestureDetector(
                        onTap: () => openGallery(context, [
                          for (final u in photos) GalleryPhoto(u),
                        ], title: event.title),
                        child: CachedNetworkImage(
                          imageUrl: cover,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                          errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.xxl),
              sliver: SliverList.list(
                children: [
                  if (event.communityName != null) ...[
                    Text(
                      event.communityName!,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                  ],
                  Text(event.title, style: theme.textTheme.headlineSmall),
                  if (event.isCancelled || event.isHappeningNow) ...[
                    const SizedBox(height: Gap.md),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: event.isCancelled
                          ? const Tag('Cancelled', tone: TagTone.danger)
                          : const Tag('Happening now', tone: TagTone.brand),
                    ),
                  ],
                  const SizedBox(height: Gap.xl),
                  _Fact(
                    icon: Icons.calendar_today_outlined,
                    title: Format.date(event.startDate),
                    detail: _timeRange(event),
                  ),
                  if (event.venue.trim().isNotEmpty)
                    _Fact(
                      icon: Icons.place_outlined,
                      title: event.venue,
                      // "Online (Zoom)" is not a place, so it offers no map.
                      detail: _isOnline(event) ? null : 'See it on the map',
                      onTap: _isOnline(event)
                          ? null
                          : () => openLink(context, _mapUri(event), title: event.venue),
                    ),
                  EventGoing(
                    event: event,
                    going: rsvp != null,
                    fallback: _Fact(icon: Icons.people_outline, title: _attendance(event)),
                  ),
                  if (event.isTicketed && event.onSale.isNotEmpty) ...[
                    const SizedBox(height: Gap.lg),
                    Text('Tickets', style: theme.textTheme.titleMedium),
                    const SizedBox(height: Gap.sm),
                    for (final option in event.onSale) _PriceRow(option: option),
                  ],
                  if ((event.description ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: Gap.xl),
                    Text('About this event', style: theme.textTheme.titleMedium),
                    const SizedBox(height: Gap.sm),
                    HtmlBody(event.description!),
                  ],
                  if (photos.length > 1) ...[
                    const SizedBox(height: Gap.xl),
                    Text('Photos', style: theme.textTheme.titleMedium),
                    const SizedBox(height: Gap.sm),
                    PhotoGrid(
                      urls: photos.sublist(1),
                      title: event.title,
                      gallery: photos,
                      galleryOffset: 1,
                    ),
                  ],
                  if (event.youtubeVideoUrls.isNotEmpty) ...[
                    const SizedBox(height: Gap.xl),
                    Text(
                      event.youtubeVideoUrls.length == 1 ? 'Video' : 'Videos',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: Gap.sm),
                    VideoCards(urls: event.youtubeVideoUrls, title: event.title),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _ActionBar(event: event, rsvp: rsvp),
    );
  }

  static String _timeRange(AlumniEvent e) {
    final end = e.endDate;
    if (end == null) return 'Starts ${Format.time(e.startDate)}';
    final start = e.startDate.toLocal();
    final finish = end.toLocal();
    final sameDay =
        start.year == finish.year && start.month == finish.month && start.day == finish.day;
    return sameDay
        ? '${Format.time(e.startDate)} – ${Format.time(end)}'
        : '${Format.time(e.startDate)} until ${Format.dateTime(end)}';
  }

  static String _attendance(AlumniEvent e) {
    final going = switch (e.rsvpCount) {
      0 => e.isPast ? 'No one RSVPd' : 'No RSVPs yet',
      1 => '1 person going',
      final n => '$n people going',
    };
    final left = e.spacesLeft;
    if (left == null || e.isPast) return going;
    return left == 0 ? '$going · no spaces left' : '$going · $left spaces left';
  }

  static final _onlineVenue = RegExp(
    r'^\s*(online|virtual|zoom|google meet|microsoft teams|webinar)\b',
    caseSensitive: false,
  );

  static bool _isOnline(AlumniEvent e) =>
      (e.googleLocationUrl ?? '').isEmpty && _onlineVenue.hasMatch(e.venue);

  static Uri _mapUri(AlumniEvent e) {
    final link = e.googleLocationUrl;
    if (link != null && link.isNotEmpty) return Uri.parse(link);
    return Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': e.venue});
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.title, this.detail, this.onTap});

  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.mutedForeground),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: onTap == null ? null : theme.colorScheme.primary,
                      fontWeight: onTap == null ? null : FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.option});

  final PriceOption option;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: Gap.sm),
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(option.name, style: theme.textTheme.titleSmall),
                if ((option.description ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(option.description!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: Gap.md),
          Text(
            option.price > 0 ? Format.money(option.price) : 'Free',
            style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
          ),
        ],
      ),
    );
  }
}

/// The one thing the member can do next with this event, always in reach.
class _ActionBar extends ConsumerStatefulWidget {
  const _ActionBar({required this.event, required this.rsvp});

  final AlumniEvent event;
  final EventRsvp? rsvp;

  @override
  ConsumerState<_ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends ConsumerState<_ActionBar> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done, {String? celebration}) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final overlay = Overlay.of(context, rootOverlay: true);
    try {
      await action();
      if (celebration != null) {
        celebrate(overlay, title: celebration, message: done);
      } else {
        confirmHaptic();
        messenger.showSnackBar(SnackBar(content: ToastContent(done)));
      }
    } on Object catch (e, stack) {
      messenger.showSnackBar(
        SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await askToConfirm(
      context,
      icon: Icons.event_busy_rounded,
      title: 'Cancel your RSVP?',
      message: 'Your place goes back to the list. You can RSVP again while there is room.',
      confirm: 'Cancel RSVP',
      cancel: 'Keep it',
      destructive: true,
    );
    if (ok) {
      await _run(
        () => ref.read(myRsvpsProvider.notifier).cancel(widget.event.id),
        'Your RSVP is cancelled.',
      );
    }
  }

  /// Pick a ticket type when there is more than one, then pay for it.
  Future<void> _buyTicket() async {
    final event = widget.event;
    final options = event.onSale;
    PriceOption? option;
    if (options.length > 1) {
      option = await showModalBottomSheet<PriceOption>(
        context: context,
        useRootNavigator: true,
        builder: (_) => _TicketPicker(options: options),
      );
      if (option == null) return;
    } else if (options.length == 1) {
      option = options.single;
    }
    final price = option?.price ?? event.ticketPrice ?? 0;
    if (!mounted) return;

    setState(() => _busy = true);
    final repo = ref.read(giveRepositoryProvider);
    final outcome = await runCheckout(
      context,
      ref,
      returnPath: 'events/${event.id}',
      start: (callbackUrl) => repo.startTicket(event.id, callbackUrl, optionId: option?.id),
      status: repo.ticketStatus,
      title: option == null ? event.title : '${event.title} · ${option.name}',
      amount: price,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome != null) {
      ref
        ..invalidate(myRsvpsProvider)
        ..invalidate(eventDetailProvider(event.id))
        ..invalidate(eventAttendeesProvider(event.id))
        ..invalidate(paymentHistoryProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final theme = Theme.of(context);
    final paid = widget.rsvp?.amountPaid != null;

    final Widget content;
    if (event.isCancelled) {
      content = const _Note('This event was cancelled.');
    } else if (widget.rsvp != null) {
      content = Row(
        children: [
          const Icon(Icons.check_circle, color: AppColors.success, size: 22),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              paid ? 'You have a ticket' : "You're going",
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (!paid && !event.isPast)
            TextButton(onPressed: _busy ? null : _cancel, child: const Text('Cancel RSVP')),
        ],
      );
    } else if (event.isPast) {
      content = const _Note('This event has ended.');
    } else if (event.registrationClosed) {
      content = const _Note('Registration for this event is closed.');
    } else if (event.isFull) {
      content = const _Note('This event is full.');
    } else if (event.isTicketed && (event.ticketPrice ?? 0) > 0) {
      final from = event.onSale.length > 1 ? 'from ' : '';
      content = FilledButton(
        onPressed: _busy ? null : _buyTicket,
        child: _busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator.adaptive(strokeWidth: 2),
              )
            : Text('Get a ticket · $from${Format.money(event.ticketPrice!)}'),
      );
    } else {
      content = FilledButton(
        onPressed: _busy
            ? null
            : () => _run(
                () => ref.read(myRsvpsProvider.notifier).rsvp(event),
                "It's in your Going list.",
                celebration: 'See you there',
              ),
        child: const Text("I'm going"),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.md),
          child: AnimatedSwitcher(duration: const Duration(milliseconds: 180), child: content),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Gap.md),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
      textAlign: TextAlign.center,
    ),
  );
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(Gap.page),
    child: SkeletonScope(
      caption: LoadingCaption(Loading.event),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(width: 260, height: 26),
          SizedBox(height: Gap.sm),
          Skeleton(width: 180, height: 26),
          SizedBox(height: Gap.xl),
          Skeleton(width: 220),
          SizedBox(height: Gap.lg),
          Skeleton(width: 200),
          SizedBox(height: Gap.lg),
          Skeleton(width: 160),
        ],
      ),
    ),
  );
}

class _TicketPicker extends StatelessWidget {
  const _TicketPicker({required this.options});

  final List<PriceOption> options;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
            child: Text('Choose a ticket', style: theme.textTheme.titleMedium),
          ),
          for (final o in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: Gap.page),
              title: Text(o.name),
              subtitle: (o.description ?? '').isEmpty ? null : Text(o.description!),
              trailing: Text(
                o.price > 0 ? Format.money(o.price) : 'Free',
                style: theme.textTheme.titleSmall?.copyWith(fontFeatures: tabularFigures),
              ),
              onTap: () => Navigator.pop(context, o),
            ),
          const SizedBox(height: Gap.sm),
        ],
      ),
    );
  }
}
