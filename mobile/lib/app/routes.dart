/// Every route in one place, so screens never spell paths by hand.
abstract final class Routes {
  // Signed out.
  static const welcome = '/welcome';
  static const find = '/find';
  static const email = '/sign-in/email';
  static const code = '/sign-in/code';
  static const accounts = '/sign-in/accounts';
  static const password = '/sign-in/password';
  static const pending = '/pending';
  static const join = '/join/:slug';
  static const resetPassword = '/reset-password/:slug';

  // Signed in: the tabs.
  static const home = '/home';
  static const give = '/give';
  static const events = '/events';
  static const directory = '/directory';
  static const more = '/more';

  // Signed in: full screens above the tabs.
  static const eventDetail = '/event/:id';
  static const news = '/news';
  static const newsPostDetail = '/news/:id';
  static const member = '/member';

  static const campaignDetail = '/campaign/:id';
  static const givingStory = '/giving-story';
  static const memberCard = '/member-card';
  static const badges = '/badges';
  static const notifications = '/notifications';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const settings = '/settings';
  static const notificationSettings = '/settings/notifications';
  static const changePassword = '/settings/password';
  static const deleteAccount = '/settings/delete-account';
  static const blockedMembers = '/settings/blocked';
  static const certificate = '/certificate';
  static const forum = '/forum';
  static const forumNew = '/forum/new';
  static const forumThreadDetail = '/forum/thread/:id';
  static const communities = '/groups';
  static const communityDetail = '/groups/:id';
  static const jobs = '/jobs';
  static const jobsSuggest = '/jobs/suggest';
  static const jobDetail = '/jobs/view/:id';
  static const connections = '/connections';
  static const connectionsRequests = '/connections?tab=requests';
  static const conversationDetail = '/connections/:id';
  static const mentorship = '/mentorship';
  static const mentorApply = '/mentorship/apply';
  static const polls = '/polls';
  static const pollDetail = '/polls/:id';
  static const resources = '/resources';
  static const resourceDetail = '/resources/:id';
  static const albums = '/albums';
  static const albumDetail = '/albums/:id';
  static const spotlights = '/spotlights';
  static const leaderboard = '/leaderboard';
  static const referrals = '/referrals';
  static const alumniMap = '/alumni-map';
  static const alumniMapJoin = '/alumni-map/me';
  static const calendar = '/calendar';
  static const store = '/shop';
  static const storeCart = '/shop/cart';
  static const storeOrders = '/shop/orders';
  static const storeProductDetail = '/shop/item/:id';
  static const services = '/services';
  static const serviceRequests = '/services/requests';
  static const serviceDetail = '/services/item/:id';
  static const businesses = '/businesses';
  static const myBusiness = '/businesses/mine';
  static const businessForm = '/businesses/mine/edit';
  static const businessDetail = '/businesses/view/:id';
  static const spotlightShare = '/spotlights/share';
  static const spotlightDetail = '/spotlights/view/:id';

  static String event(String id) => '/event/$id';
  static String campaign(String id) => '/campaign/$id';
  static String newsPost(String id) => '/news/$id';
  static String forumThread(String id) => '/forum/thread/$id';
  static String job(String id) => '/jobs/view/$id';
  static String poll(String id) => '/polls/$id';
  static String resource(String id) => '/resources/$id';
  static String album(String id) => '/albums/$id';
  static String spotlight(String id) => '/spotlights/view/$id';
  static String storeProduct(String id) => '/shop/item/$id';
  static String service(String id) => '/services/item/$id';
  static String business(String id) => '/businesses/view/$id';
  static String community(String id) => '/groups/$id';
  static String conversation(String id) => '/connections/$id';

  /// Starting a thread in a group.
  static String forumNewIn(String communityId) =>
      Uri(path: forumNew, queryParameters: {'community': communityId}).toString();

  /// Signing up to [slug], carrying what its sign-up link carried.
  static String joinLink(String slug, {String? ref, String? community, String? src, String? ob}) {
    final query = {'ref': ?ref, 'community': ?community, 'src': ?src, 'ob': ?ob};
    return Uri(path: '/join/$slug', queryParameters: query.isEmpty ? null : query).toString();
  }

  static String resetPasswordLink(String slug, {required String token, required String email}) =>
      Uri(
        path: '/reset-password/$slug',
        queryParameters: {'token': token, 'email': email},
      ).toString();

  /// The directory tab, searching for [name].
  static String directorySearch(String name) =>
      Uri(path: directory, queryParameters: {'q': name}).toString();

  /// Screens that make sense without a session. Signed-in members may use the sign-in steps too,
  /// to add another community.
  /// The tabs' own addresses. Open these with `go`, never `push`: see `openRoute`.
  static const Set<String> tabs = {home, give, connections, events, more};

  /// Whether [location] (query and all) is one of the tabs.
  static bool isTab(String location) => tabs.contains(Uri.parse(location).path);

  static bool isPublic(String path) =>
      path == welcome ||
      path == find ||
      path.startsWith('/sign-in/') ||
      path == pending ||
      path.startsWith('/join/') ||
      path.startsWith('/reset-password/');
}
