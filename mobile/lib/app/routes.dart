/// Every route in one place, so screens never spell paths by hand.
abstract final class Routes {
  // Signed out.
  static const welcome = '/welcome';
  static const email = '/sign-in/email';
  static const code = '/sign-in/code';
  static const accounts = '/sign-in/accounts';
  static const password = '/sign-in/password';
  static const pending = '/pending';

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
  static const notifications = '/notifications';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const settings = '/settings';
  static const notificationSettings = '/settings/notifications';
  static const changePassword = '/settings/password';
  static const deleteAccount = '/settings/delete-account';
  static const certificate = '/certificate';

  static String event(String id) => '/event/$id';
  static String campaign(String id) => '/campaign/$id';
  static String newsPost(String id) => '/news/$id';

  /// The directory tab, searching for [name].
  static String directorySearch(String name) =>
      Uri(path: directory, queryParameters: {'q': name}).toString();

  /// Screens that make sense without a session. Signed-in members may use the sign-in steps too,
  /// to add another community.
  static bool isPublic(String path) =>
      path == welcome || path.startsWith('/sign-in/') || path == pending;
}
