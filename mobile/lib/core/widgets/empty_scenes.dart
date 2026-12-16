import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Which drawing an empty screen shows. Each is a small picture of what will be there once there
/// is something to show.
enum Scene {
  events,
  going,
  past,
  calendar,
  conversations,
  forum,
  people,
  map,
  search,
  jobs,
  news,
  albums,
  photos,
  shop,
  cart,
  orders,
  services,
  requests,
  notifications,
  polls,
  leaderboard,
  mentors,
  mentorRequests,
  spotlights,
  story,
  resources,
  businesses,
  groups,
  give,
  certificate,
  blocked,
  gone,
}

/// How strongly a part is coloured. [solid] is the community's colour, [paper] is a white card,
/// the rest are tints of the community's colour.
enum _Ink { solid, paper, strong, soft, faint }

/// One shape in a drawing, placed by its centre relative to the middle of the drawing.
class _P {
  const _P(
    this.x,
    this.y,
    this.w,
    this.h,
    this.ink, {
    this.r = 8,
    this.turn = 0,
    this.icon,
    this.iconInk = _Ink.solid,
  });

  const _P.dot(double x, double y, double d, _Ink ink, {IconData? icon, _Ink iconInk = _Ink.solid})
    : this(x, y, d, d, ink, r: d / 2, icon: icon, iconInk: iconInk);

  const _P.bar(double x, double y, double w, [_Ink ink = _Ink.soft]) : this(x, y, w, 7, ink, r: 4);

  final double x;
  final double y;
  final double w;
  final double h;
  final double r;
  final double turn;
  final _Ink ink;
  final IconData? icon;
  final _Ink iconInk;
}

const _scenes = <Scene, List<_P>>{
  Scene.map: [
    _P(0, 8, 210, 132, _Ink.paper, r: 22, turn: -0.04),
    _P(-42, -8, 92, 52, _Ink.faint, r: 24, turn: 0.2),
    _P(54, 36, 80, 44, _Ink.faint, r: 22, turn: -0.15),
    _P.dot(-48, -10, 34, _Ink.soft, icon: Icons.person_rounded),
    _P.dot(58, 36, 34, _Ink.soft, icon: Icons.person_rounded),
    _P.dot(16, -42, 62, _Ink.solid, icon: Icons.location_on_rounded, iconInk: _Ink.paper),
  ],
  // A calendar page with one day picked out.
  Scene.events: [
    _P(0, 2, 150, 128, _Ink.paper, r: 18),
    _P(0, -47, 150, 30, _Ink.solid, r: 15),
    _P.dot(-42, 0, 20, _Ink.faint),
    _P.dot(-14, 0, 20, _Ink.faint),
    _P.dot(14, 0, 20, _Ink.faint),
    _P.dot(42, 0, 20, _Ink.faint),
    _P.dot(-42, 30, 20, _Ink.faint),
    _P.dot(-14, 30, 20, _Ink.faint),
    _P.dot(42, 30, 20, _Ink.faint),
    _P.dot(16, 32, 38, _Ink.solid, icon: Icons.celebration_rounded, iconInk: _Ink.paper),
  ],
  // A ticket with your name on it.
  Scene.going: [
    _P(-6, 0, 186, 96, _Ink.paper, r: 18, turn: -0.08),
    _P(
      -61,
      5,
      58,
      78,
      _Ink.solid,
      r: 13,
      turn: -0.08,
      icon: Icons.local_activity_rounded,
      iconInk: _Ink.paper,
    ),
    _P.bar(22, -23, 82, _Ink.strong),
    _P.bar(17, -3, 64),
    _P.bar(20, 17, 74, _Ink.faint),
    _P.dot(84, -48, 42, _Ink.solid, icon: Icons.check_rounded, iconInk: _Ink.paper),
  ],
  // Keepsakes piling up.
  Scene.past: [
    _P(-40, 4, 100, 116, _Ink.paper, r: 14, turn: -0.22),
    _P(38, 6, 100, 116, _Ink.paper, r: 14, turn: 0.2),
    _P(0, -4, 106, 124, _Ink.paper, r: 14),
    _P(0, -18, 84, 76, _Ink.faint, r: 10, icon: Icons.history_rounded),
    _P.bar(-10, 39, 62),
  ],
  // A month with a reminder.
  Scene.calendar: [
    _P(-10, 4, 156, 130, _Ink.paper, r: 18),
    _P.bar(-42, -38, 58, _Ink.strong),
    _P(-48, -2, 36, 30, _Ink.faint),
    _P(-6, -2, 36, 30, _Ink.soft),
    _P(36, -2, 36, 30, _Ink.faint),
    _P(-48, 38, 36, 30, _Ink.soft),
    _P(-6, 38, 36, 30, _Ink.faint),
    _P(36, 38, 36, 30, _Ink.faint),
    _P.dot(78, -52, 52, _Ink.solid, icon: Icons.notifications_active_rounded, iconInk: _Ink.paper),
  ],
  // Two people talking.
  Scene.conversations: [
    _P.dot(-96, -34, 38, _Ink.soft, icon: Icons.person_rounded),
    _P(-4, -36, 134, 58, _Ink.paper, r: 20),
    _P.bar(-14, -46, 84, _Ink.strong),
    _P.bar(-27, -27, 58),
    _P(10, 40, 144, 58, _Ink.solid, r: 20),
    _P.bar(0, 30, 94, _Ink.paper),
    _P.bar(-17, 49, 60, _Ink.paper),
    _P.dot(104, 40, 38, _Ink.soft, icon: Icons.person_rounded),
  ],
  // A question, then people answering under it.
  Scene.forum: [
    _P(-8, -46, 196, 56, _Ink.solid, r: 16),
    _P.dot(-76, -46, 34, _Ink.paper, icon: Icons.question_mark_rounded),
    _P.bar(8, -56, 108, _Ink.paper),
    _P.bar(-8, -37, 76, _Ink.paper),
    _P(16, 18, 164, 48, _Ink.paper, r: 14),
    _P.dot(-40, 18, 28, _Ink.soft, icon: Icons.person_rounded),
    _P.bar(32, 10, 96, _Ink.strong),
    _P.bar(17, 27, 66),
    _P(36, 74, 124, 40, _Ink.paper, r: 14),
    _P.dot(0, 74, 24, _Ink.soft, icon: Icons.person_rounded),
    _P.bar(52, 74, 56),
  ],
  // Faces, and a way to find one.
  Scene.people: [
    _P.dot(-78, -18, 70, _Ink.paper, icon: Icons.face_3_rounded, iconInk: _Ink.strong),
    _P.dot(76, -30, 62, _Ink.paper, icon: Icons.face_6_rounded, iconInk: _Ink.strong),
    _P.dot(-22, 52, 56, _Ink.paper, icon: Icons.face_4_rounded, iconInk: _Ink.strong),
    _P.dot(10, -16, 98, _Ink.solid, icon: Icons.person_search_rounded, iconInk: _Ink.paper),
  ],
  // A lens over results that don't fit.
  Scene.search: [
    _P(-22, -40, 168, 40, _Ink.paper, r: 12),
    _P.bar(-42, -40, 92),
    _P(-22, 10, 168, 40, _Ink.paper, r: 12),
    _P.bar(-55, 10, 66),
    _P(-22, 60, 168, 40, _Ink.paper, r: 12),
    _P.bar(-47, 60, 82),
    _P.dot(68, 8, 92, _Ink.solid, icon: Icons.search_off_rounded, iconInk: _Ink.paper),
  ],
  // A role posted by someone you know.
  Scene.jobs: [
    _P(0, 8, 202, 122, _Ink.paper, r: 20),
    _P(-60, -16, 52, 52, _Ink.solid, r: 14, icon: Icons.work_rounded, iconInk: _Ink.paper),
    _P.bar(34, -28, 98, _Ink.strong),
    _P.bar(18, -8, 66),
    _P(-53, 42, 66, 25, _Ink.faint, r: 13),
    _P(24, 42, 72, 25, _Ink.soft, r: 13),
    _P.dot(92, -56, 46, _Ink.paper, icon: Icons.person_rounded),
  ],
  // A front page and an announcement.
  Scene.news: [
    _P(-14, 4, 158, 150, _Ink.paper, r: 18, turn: -0.06),
    _P(
      -17,
      -32,
      130,
      58,
      _Ink.faint,
      r: 11,
      turn: -0.06,
      icon: Icons.landscape_rounded,
      iconInk: _Ink.strong,
    ),
    _P.bar(-21, 18, 112, _Ink.strong),
    _P.bar(-30, 38, 90),
    _P.bar(-22, 57, 108, _Ink.faint),
    _P.dot(80, 38, 62, _Ink.solid, icon: Icons.campaign_rounded, iconInk: _Ink.paper),
  ],
  // Two prints from a reunion.
  Scene.albums: [
    _P(-48, -2, 122, 142, _Ink.paper, r: 12, turn: -0.16),
    _P(-50, -14, 100, 96, _Ink.soft, r: 8, turn: -0.16, icon: Icons.groups_rounded),
    _P(52, 4, 122, 142, _Ink.paper, r: 12, turn: 0.13),
    _P(
      53,
      -8,
      100,
      96,
      _Ink.solid,
      r: 8,
      turn: 0.13,
      icon: Icons.photo_camera_rounded,
      iconInk: _Ink.paper,
    ),
  ],
  // A grid waiting for its first photo.
  Scene.photos: [
    _P(-66, -35, 60, 60, _Ink.faint, r: 14),
    _P(0, -35, 60, 60, _Ink.soft, r: 14),
    _P(66, -35, 60, 60, _Ink.faint, r: 14),
    _P(-66, 33, 60, 60, _Ink.soft, r: 14),
    _P(0, 33, 60, 60, _Ink.solid, r: 14, icon: Icons.add_a_photo_rounded, iconInk: _Ink.paper),
    _P(66, 33, 60, 60, _Ink.faint, r: 14),
  ],
  // Things on a shelf, with prices.
  Scene.shop: [
    _P(-55, 4, 100, 142, _Ink.paper, r: 18),
    _P(-55, -23, 80, 72, _Ink.faint, r: 12, icon: Icons.checkroom_rounded),
    _P(-65, 48, 60, 24, _Ink.soft, r: 12),
    _P(55, 4, 100, 142, _Ink.paper, r: 18),
    _P(55, -23, 80, 72, _Ink.solid, r: 12, icon: Icons.local_cafe_rounded, iconInk: _Ink.paper),
    _P(45, 48, 60, 24, _Ink.soft, r: 12),
  ],
  // A bag with room in it.
  Scene.cart: [
    _P.dot(0, 0, 122, _Ink.solid, icon: Icons.shopping_bag_rounded, iconInk: _Ink.paper),
    _P(
      -104,
      -30,
      50,
      50,
      _Ink.paper,
      r: 14,
      turn: -0.2,
      icon: Icons.checkroom_rounded,
      iconInk: _Ink.strong,
    ),
    _P(
      103,
      -10,
      50,
      50,
      _Ink.paper,
      r: 14,
      turn: 0.2,
      icon: Icons.menu_book_rounded,
      iconInk: _Ink.strong,
    ),
    _P.dot(52, 48, 42, _Ink.paper, icon: Icons.add_rounded),
  ],
  // Paid, packed, with you.
  Scene.orders: [
    _P(0, -46, 92, 76, _Ink.paper, r: 18, icon: Icons.inventory_2_rounded),
    _P(0, 48, 174, 7, _Ink.soft, r: 4),
    _P.dot(-88, 48, 48, _Ink.solid, icon: Icons.credit_card_rounded, iconInk: _Ink.paper),
    _P.dot(0, 48, 48, _Ink.paper, icon: Icons.local_shipping_rounded),
    _P.dot(88, 48, 48, _Ink.paper, icon: Icons.home_rounded, iconInk: _Ink.strong),
  ],
  // An official document with a seal.
  Scene.services: [
    _P(-8, 0, 132, 160, _Ink.paper, r: 16, turn: -0.05),
    _P.bar(-16, -48, 82, _Ink.strong),
    _P.bar(-8, -23, 96),
    _P.bar(-6, -2, 96),
    _P.bar(-21, 19, 64, _Ink.faint),
    _P.dot(58, 48, 70, _Ink.solid, icon: Icons.verified_rounded, iconInk: _Ink.paper),
  ],
  // A form moving through its steps.
  Scene.requests: [
    _P(0, -38, 184, 84, _Ink.paper, r: 18),
    _P(-54, -38, 50, 54, _Ink.faint, r: 12, icon: Icons.description_rounded),
    _P.bar(30, -48, 90, _Ink.strong),
    _P.bar(16, -28, 62),
    _P(0, 50, 164, 7, _Ink.soft, r: 4),
    _P.dot(-82, 50, 44, _Ink.solid, icon: Icons.send_rounded, iconInk: _Ink.paper),
    _P.dot(0, 50, 44, _Ink.paper, icon: Icons.hourglass_top_rounded),
    _P.dot(82, 50, 44, _Ink.paper, icon: Icons.done_all_rounded, iconInk: _Ink.strong),
  ],
  // A bell with what it will tell you.
  Scene.notifications: [
    _P.dot(0, -40, 92, _Ink.solid, icon: Icons.notifications_rounded, iconInk: _Ink.paper),
    _P(-18, 38, 178, 38, _Ink.paper, r: 19),
    _P.dot(-86, 38, 24, _Ink.soft, icon: Icons.event_rounded),
    _P.bar(2, 38, 112, _Ink.strong),
    _P(18, 84, 178, 38, _Ink.paper, r: 19),
    _P.dot(-50, 84, 24, _Ink.soft, icon: Icons.favorite_rounded),
    _P.bar(28, 84, 92),
  ],
  // A ballot with the votes coming in.
  Scene.polls: [
    _P(0, 8, 210, 154, _Ink.paper, r: 20),
    _P.bar(-40, -43, 98, _Ink.strong),
    _P(-10, -6, 160, 28, _Ink.solid, r: 10, icon: Icons.check_rounded, iconInk: _Ink.paper),
    _P(-36, 32, 108, 28, _Ink.soft, r: 10),
    _P(-55, 66, 70, 20, _Ink.faint, r: 10),
    _P.dot(98, -66, 54, _Ink.paper, icon: Icons.how_to_vote_rounded),
  ],
  // A podium.
  Scene.leaderboard: [
    _P(-72, 40, 66, 78, _Ink.soft, r: 12),
    _P(0, 19, 66, 120, _Ink.solid, r: 12),
    _P(72, 53, 66, 52, _Ink.faint, r: 12),
    _P.dot(0, -68, 58, _Ink.paper, icon: Icons.emoji_events_rounded),
    _P.dot(-72, -26, 40, _Ink.paper, icon: Icons.person_rounded, iconInk: _Ink.strong),
    _P.dot(72, 0, 40, _Ink.paper, icon: Icons.person_rounded, iconInk: _Ink.strong),
  ],
  // Someone further along, and you.
  Scene.mentors: [
    _P(0, 8, 130, 7, _Ink.soft, r: 4),
    _P.dot(-84, 8, 92, _Ink.paper, icon: Icons.face_rounded, iconInk: _Ink.strong),
    _P.dot(84, 8, 92, _Ink.paper, icon: Icons.face_3_rounded, iconInk: _Ink.strong),
    _P.dot(0, 8, 70, _Ink.solid, icon: Icons.school_rounded, iconInk: _Ink.paper),
    _P(0, -62, 96, 28, _Ink.faint, r: 14),
    _P.bar(0, -62, 58, _Ink.strong),
  ],
  // A request on its way.
  Scene.mentorRequests: [
    _P.dot(-86, 46, 14, _Ink.faint),
    _P.dot(-56, 26, 16, _Ink.soft),
    _P.dot(-22, 4, 18, _Ink.strong),
    _P.dot(46, -28, 112, _Ink.paper, icon: Icons.face_4_rounded, iconInk: _Ink.strong),
    _P.dot(-4, 56, 66, _Ink.solid, icon: Icons.send_rounded, iconInk: _Ink.paper),
  ],
  // A member's portrait, celebrated.
  Scene.spotlights: [
    _P(0, 4, 150, 170, _Ink.paper, r: 22),
    _P(0, -26, 122, 92, _Ink.faint, r: 14, icon: Icons.face_6_rounded, iconInk: _Ink.strong),
    _P.bar(0, 42, 94, _Ink.strong),
    _P.bar(0, 62, 66),
    _P.dot(80, -72, 60, _Ink.solid, icon: Icons.star_rounded, iconInk: _Ink.paper),
  ],
  // A page you are writing.
  Scene.story: [
    _P(-10, 0, 152, 166, _Ink.paper, r: 18, turn: -0.05),
    _P.bar(-22, -50, 96, _Ink.strong),
    _P.bar(-12, -23, 112),
    _P.bar(-10, -2, 112),
    _P.bar(-28, 19, 74),
    _P.bar(-38, 40, 50, _Ink.faint),
    _P.dot(68, 52, 68, _Ink.solid, icon: Icons.edit_rounded, iconInk: _Ink.paper),
  ],
  // A folder with things in it.
  Scene.resources: [
    _P(
      -34,
      -40,
      92,
      110,
      _Ink.paper,
      r: 12,
      turn: -0.2,
      icon: Icons.picture_as_pdf_rounded,
      iconInk: _Ink.strong,
    ),
    _P(
      38,
      -42,
      92,
      110,
      _Ink.paper,
      r: 12,
      turn: 0.18,
      icon: Icons.play_circle_rounded,
      iconInk: _Ink.strong,
    ),
    _P(0, 36, 206, 112, _Ink.solid, r: 20, icon: Icons.folder_rounded, iconInk: _Ink.paper),
  ],
  // A shopfront.
  Scene.businesses: [
    _P(0, 26, 186, 126, _Ink.paper, r: 18),
    _P(0, -47, 210, 46, _Ink.solid, r: 16, icon: Icons.storefront_rounded, iconInk: _Ink.paper),
    _P(-43, 33, 70, 78, _Ink.faint, r: 12, icon: Icons.restaurant_rounded),
    _P.bar(44, 8, 74, _Ink.strong),
    _P.bar(35, 29, 56),
    _P(39, 60, 64, 26, _Ink.soft, r: 13, icon: Icons.call_rounded),
  ],
  // A smaller circle inside a bigger one.
  Scene.groups: [
    _P.dot(0, 0, 184, _Ink.faint),
    _P.dot(0, 0, 100, _Ink.solid, icon: Icons.groups_rounded, iconInk: _Ink.paper),
    _P.dot(-86, -34, 48, _Ink.paper, icon: Icons.face_rounded, iconInk: _Ink.strong),
    _P.dot(78, -50, 48, _Ink.paper, icon: Icons.face_3_rounded, iconInk: _Ink.strong),
    _P.dot(54, 76, 48, _Ink.paper, icon: Icons.face_6_rounded, iconInk: _Ink.strong),
  ],
  // A fundraiser filling up.
  Scene.give: [
    _P(0, 40, 214, 96, _Ink.paper, r: 20),
    _P.bar(-42, 20, 96, _Ink.strong),
    _P(0, 54, 178, 14, _Ink.faint, r: 7),
    _P(-32, 54, 114, 14, _Ink.solid, r: 7),
    _P.dot(0, -52, 98, _Ink.solid, icon: Icons.volunteer_activism_rounded, iconInk: _Ink.paper),
  ],
  // A certificate waiting for its seal.
  Scene.certificate: [
    _P(0, -6, 214, 148, _Ink.paper, r: 16),
    _P(0, -6, 188, 122, _Ink.faint, r: 10),
    _P.bar(0, -42, 104, _Ink.strong),
    _P.bar(0, -18, 144),
    _P.bar(0, 4, 112),
    _P.dot(64, 66, 68, _Ink.solid, icon: Icons.workspace_premium_rounded, iconInk: _Ink.paper),
  ],
  // Nobody shut out.
  Scene.blocked: [
    _P.dot(-42, -6, 122, _Ink.paper, icon: Icons.person_rounded, iconInk: _Ink.strong),
    _P.dot(58, 38, 98, _Ink.solid, icon: Icons.verified_user_rounded, iconInk: _Ink.paper),
  ],
  // A space where something used to be.
  Scene.gone: [
    _P(0, 0, 162, 148, _Ink.faint, r: 22),
    _P(
      0,
      0,
      134,
      120,
      _Ink.paper,
      r: 16,
      turn: 0.1,
      icon: Icons.question_mark_rounded,
      iconInk: _Ink.strong,
    ),
    _P.dot(92, -66, 22, _Ink.soft),
    _P.dot(-98, 62, 16, _Ink.soft),
  ],
};

/// Draws [scene]. The parts arrive one after another, once, and again if tapped.
class SceneArt extends StatefulWidget {
  const SceneArt(this.scene, {super.key});

  final Scene scene;

  @override
  State<SceneArt> createState() => _SceneArtState();
}

class _SceneArtState extends State<SceneArt> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _replay() {
    HapticFeedback.lightImpact().ignore();
    _controller.forward(from: 0).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final parts = _scenes[widget.scene]!;

    Color ink(_Ink i) => switch (i) {
      _Ink.solid => scheme.primary,
      _Ink.paper => AppColors.surface,
      _Ink.strong => scheme.primary.withValues(alpha: 0.42),
      _Ink.soft => scheme.primary.withValues(alpha: 0.20),
      _Ink.faint => scheme.primary.withValues(alpha: 0.09),
    };

    // The drawings are laid out on a 260 x 200 board and shown a little smaller.
    const scale = 0.82;

    Widget part(_P p, int index) {
      final start = 0.55 * index / parts.length;
      final raw = still ? 1.0 : ((_controller.value - start) / 0.45).clamp(0.0, 1.0);
      final pop = Curves.easeOutBack.transform(raw);
      final icon = p.icon;
      return Positioned(
        left: 130 + p.x - p.w / 2,
        top: 100 + p.y - p.h / 2,
        width: p.w,
        height: p.h,
        child: Opacity(
          opacity: Curves.easeOut.transform(raw),
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - pop)),
            child: Transform.scale(
              scale: 0.86 + 0.14 * pop,
              child: Transform.rotate(
                angle: p.turn * pop,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: ink(p.ink),
                    borderRadius: BorderRadius.circular(p.r),
                    boxShadow: p.ink == _Ink.paper || p.ink == _Ink.solid
                        ? [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.10),
                              blurRadius: 16,
                              offset: const Offset(0, 7),
                            ),
                          ]
                        : null,
                  ),
                  child: icon == null
                      ? null
                      : Center(
                          child: Icon(
                            icon,
                            size: (p.w < p.h ? p.w : p.h) * 0.54,
                            color: ink(p.iconInk),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: still ? null : _replay,
        child: SizedBox(
          width: 260 * scale,
          height: 200 * scale,
          child: FittedBox(
            child: SizedBox(
              width: 260,
              height: 200,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => Stack(
                  clipBehavior: Clip.none,
                  children: [for (final (i, p) in parts.indexed) part(p, i)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
