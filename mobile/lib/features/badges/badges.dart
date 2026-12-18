import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// What one kind of badge is called, looks like, and takes to earn.
class BadgeKind {
  const BadgeKind({
    required this.type,
    required this.title,
    required this.icon,
    required this.colors,
    required this.earned,
    required this.how,
    this.feature,
    this.action,
    this.route,
  });

  /// The server's code for it.
  final String type;
  final String title;
  final IconData icon;

  /// Light and dark ends of the medal's metal.
  final (Color, Color) colors;

  /// Said once it is theirs, and until then.
  final String earned;
  final String how;

  /// The feature it is earned through: with that switched off, nobody can get it.
  final Feature? feature;

  /// Where to go to work towards it.
  final String? action;
  final String? route;
}

const _gold = (Color(0xFFFFD873), Color(0xFFD99A16));
const _coral = (Color(0xFFFF9E85), Color(0xFFD9533B));
const _sky = (Color(0xFF8CC8FF), Color(0xFF2563C9));
const _violet = (Color(0xFFC3A6FF), Color(0xFF6D3FD1));
const _bronze = (Color(0xFFE9B48C), Color(0xFFA9622F));
const _silver = (Color(0xFFD9E0EA), Color(0xFF7B8797));

const badgeKinds = [
  BadgeKind(
    type: 'FirstContribution',
    title: 'First gift',
    icon: Icons.volunteer_activism,
    colors: _coral,
    earned: 'You made your first contribution.',
    how: 'Make your first payment or gift.',
    feature: Feature.contributions,
    action: "See what's open",
    route: Routes.give,
  ),
  BadgeKind(
    type: 'Gifts5',
    title: 'Steady giver',
    icon: Icons.favorite_rounded,
    colors: _bronze,
    earned: 'You have given five times.',
    how: 'Give or pay five times.',
    feature: Feature.contributions,
    action: "See what's open",
    route: Routes.give,
  ),
  BadgeKind(
    type: 'Gifts10',
    title: 'Pillar',
    icon: Icons.account_balance_rounded,
    colors: _gold,
    earned: 'You have given ten times.',
    how: 'Give or pay ten times.',
    feature: Feature.contributions,
    action: "See what's open",
    route: Routes.give,
  ),
  BadgeKind(
    type: 'Causes3',
    title: 'Champion of causes',
    icon: Icons.diversity_1_rounded,
    colors: _violet,
    earned: 'You have backed three different causes.',
    how: 'Support three different fundraisers.',
    feature: Feature.contributions,
    action: "See what's open",
    route: Routes.give,
  ),
  BadgeKind(
    type: 'Referrer',
    title: 'Community builder',
    icon: Icons.person_add_alt_1_rounded,
    colors: _sky,
    earned: 'Someone joined because of you.',
    how: 'Bring one person in with your link.',
    feature: Feature.referrals,
    action: 'Share your link',
    route: Routes.referrals,
  ),
  BadgeKind(
    type: 'SuperReferrer',
    title: 'Super connector',
    icon: Icons.hub_rounded,
    colors: _violet,
    earned: 'Five or more people joined because of you.',
    how: 'Bring in five people with your link.',
    feature: Feature.referrals,
    action: 'Share your link',
    route: Routes.referrals,
  ),
  BadgeKind(
    type: 'Referrer10',
    title: 'Ambassador',
    icon: Icons.campaign_rounded,
    colors: _gold,
    earned: 'Ten people joined because of you.',
    how: 'Bring in ten people with your link.',
    feature: Feature.referrals,
    action: 'Share your link',
    route: Routes.referrals,
  ),
  BadgeKind(
    type: 'FirstEvent',
    title: 'First RSVP',
    icon: Icons.event_available_rounded,
    colors: _sky,
    earned: 'You signed up for your first event.',
    how: "Say you're going to an event.",
    feature: Feature.events,
    action: 'Find an event',
    route: Routes.events,
  ),
  BadgeKind(
    type: 'EventAttendee3',
    title: 'Regular at events',
    icon: Icons.celebration_rounded,
    colors: _gold,
    earned: "You've signed up for three or more events.",
    how: "Say you're going to three events.",
    feature: Feature.events,
    action: 'Find an event',
    route: Routes.events,
  ),
  BadgeKind(
    type: 'EventAttendee10',
    title: 'Life of the party',
    icon: Icons.nightlife_rounded,
    colors: _violet,
    earned: 'You have signed up for ten events.',
    how: "Say you're going to ten events.",
    feature: Feature.events,
    action: 'Find an event',
    route: Routes.events,
  ),
  BadgeKind(
    type: 'ProfileComplete',
    title: 'Looking good',
    icon: Icons.account_circle_rounded,
    colors: _sky,
    earned: 'Your profile is complete.',
    how: 'Add a photo, your job, where you live and a few words about you.',
    action: 'Finish your profile',
    route: Routes.editProfile,
  ),
  BadgeKind(
    type: 'Member1Year',
    title: 'One year in',
    icon: Icons.cake_rounded,
    colors: _coral,
    earned: 'You have been here a year.',
    how: 'Stay a member for a year.',
  ),
  BadgeKind(
    type: 'Member3Years',
    title: 'Old hand',
    icon: Icons.workspace_premium_rounded,
    colors: _silver,
    earned: 'You have been here three years.',
    how: 'Stay a member for three years.',
  ),
  BadgeKind(
    type: 'ForumStarter',
    title: 'Conversation starter',
    icon: Icons.forum_rounded,
    colors: _coral,
    earned: 'You started a discussion.',
    how: 'Start a discussion.',
    feature: Feature.forum,
    action: 'Open the forum',
    route: Routes.forum,
  ),
  BadgeKind(
    type: 'ForumHelper10',
    title: 'Helping hand',
    icon: Icons.handshake_rounded,
    colors: _bronze,
    earned: 'You have joined ten discussions.',
    how: 'Join ten discussions that others started.',
    feature: Feature.forum,
    action: 'Open the forum',
    route: Routes.forum,
  ),
  BadgeKind(
    type: 'ClassReporter',
    title: 'Class reporter',
    icon: Icons.edit_note_rounded,
    colors: _silver,
    earned: 'You shared news with your class.',
    how: 'Share a class note.',
  ),
  BadgeKind(
    type: 'BusinessListed',
    title: 'Open for business',
    icon: Icons.storefront_rounded,
    colors: _bronze,
    earned: 'Your business is listed.',
    how: 'List your business in the directory.',
    feature: Feature.businessDirectory,
    action: 'List your business',
    route: Routes.myBusiness,
  ),
  BadgeKind(
    type: 'Mentor',
    title: 'Mentor',
    icon: Icons.school_rounded,
    colors: _violet,
    earned: 'You took on a mentee.',
    how: 'Accept your first mentee.',
    feature: Feature.mentorship,
    action: 'Open mentorship',
    route: Routes.mentorship,
  ),
  BadgeKind(
    type: 'Connector5',
    title: 'Well connected',
    icon: Icons.group_rounded,
    colors: _sky,
    earned: 'You have made five connections.',
    how: 'Make five connections through introductions.',
    feature: Feature.introductions,
    action: 'Open connections',
    route: Routes.connections,
  ),
  BadgeKind(
    type: 'MembershipStreak2',
    title: '2 years strong',
    icon: Icons.local_fire_department_rounded,
    colors: _bronze,
    earned: "You've paid your dues two years in a row.",
    how: 'Pay your dues two years in a row.',
    feature: Feature.contributions,
    action: "See what's open",
    route: Routes.give,
  ),
  BadgeKind(
    type: 'MembershipStreak3',
    title: '3 years strong',
    icon: Icons.shield_rounded,
    colors: _silver,
    earned: "You've paid your dues three years in a row.",
    how: 'Pay your dues three years in a row.',
    feature: Feature.contributions,
    action: "See what's open",
    route: Routes.give,
  ),
  BadgeKind(
    type: 'MembershipStreak5',
    title: '5 years strong',
    icon: Icons.diamond_rounded,
    colors: _gold,
    earned: "You've paid your dues five years in a row.",
    how: 'Pay your dues five years in a row.',
    feature: Feature.contributions,
    action: "See what's open",
    route: Routes.give,
  ),
];

/// The badge for a server code, including one added after this build of the app.
BadgeKind badgeKind(String type) =>
    badgeKinds.where((k) => k.type == type).firstOrNull ??
    BadgeKind(
      type: type,
      title: type.replaceAllMapped(RegExp('(?<=[a-z])(?=[A-Z0-9])'), (_) => ' ').trim(),
      icon: Icons.military_tech_rounded,
      colors: _gold,
      earned: 'You earned this badge.',
      how: '',
    );

class EarnedBadge {
  const EarnedBadge({required this.id, required this.type, required this.earnedAt});

  factory EarnedBadge.fromJson(Map<String, dynamic> json) => EarnedBadge(
    id: json['id'] as String,
    type: json['badgeType'] as String? ?? '',
    earnedAt: DateTime.parse(json['earnedAt'] as String),
  );

  final String id;
  final String type;
  final DateTime earnedAt;
}

/// The member's badges, newest first. Asking is also what makes the server award any they have
/// newly earned, so the signed-in frame keeps this loaded.
final myBadgesProvider = FutureProvider<List<EarnedBadge>>(
  (ref) => ref.watch(memberApiProvider).get('badges', (d) => listOf(d, EarnedBadge.fromJson)),
  retry: (_, _) => null,
);

/// How far the member is towards a badge their community awards.
class BadgeProgress {
  const BadgeProgress({required this.type, required this.current, required this.target});

  factory BadgeProgress.fromJson(Map<String, dynamic> json) => BadgeProgress(
    type: json['badgeType'] as String? ?? '',
    current: json['current'] as int? ?? 0,
    target: json['target'] as int? ?? 1,
  );

  final String type;
  final int current;
  final int target;

  double get fraction => target <= 0 ? 0 : (current / target).clamp(0, 1).toDouble();
}

/// The badges on offer here. A community that charges no dues is not sent the dues badges.
final FutureProvider<List<BadgeProgress>> badgeProgressProvider =
    FutureProvider.autoDispose<List<BadgeProgress>>(
      (ref) => ref
          .watch(memberApiProvider)
          .get('badges/progress', (d) => listOf(d, BadgeProgress.fromJson)),
      retry: (_, _) => null,
    );

/// Which badges this phone has already made a fuss about.
abstract class SeenBadges {
  Future<Set<String>> read(String owner);
  Future<void> write(String owner, Set<String> ids);
}

class _StoredSeenBadges implements SeenBadges {
  static const _storage = FlutterSecureStorage();

  @override
  Future<Set<String>> read(String owner) async {
    final saved = await _storage.read(key: 'badges-seen:$owner');
    return saved == null || saved.isEmpty ? {} : saved.split(',').toSet();
  }

  @override
  Future<void> write(String owner, Set<String> ids) =>
      _storage.write(key: 'badges-seen:$owner', value: ids.join(','));
}

final seenBadgesProvider = Provider<SeenBadges>((_) => _StoredSeenBadges());
