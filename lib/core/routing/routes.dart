/// Every route in one place, so a push is never a typed string literal.
abstract final class Routes {
  /// The first launch's three-step flow, shown once.
  static const String welcome = '/welcome';

  // The four bottom navigation destinations.
  static const String home = '/home';
  static const String explore = '/explore';
  static const String search = '/search';
  static const String more = '/more';

  static const String editHomeWidgets = '/home/edit';

  /// Collections directory (opened from Home "See all" or More tab).
  static const String collections = '/collections';

  /// Request composer workspace (root navigator route).
  static const String workspace = '/workspace';

  /// Inside the Explore branch, keeping bottom navigation visible.
  static String exploreCategory(String name) =>
      '/explore/category/${Uri.encodeComponent(name)}';

  /// Pushed API detail outside the shell.
  static String exploreApi(String name) =>
      '/explore/api/${Uri.encodeComponent(name)}';

  // Pushed pages outside the nav shell.
  static const String environments = '/environments';
  static const String newEnvironment = '/environments/new';
  static String environment(String id) => '/environments/$id';
  static String editEnvironment(String id) => '/environments/$id/edit';

  static const String history = '/history';
  static const String analytics = '/analytics';
  static const String testing = '/testing';
  static const String apiDocs = '/docs';
  static String apiDoc(String folderId) => '/docs/$folderId';

  static const String networkSpeed = '/network';
  static const String devTools = '/dev-tools';
  static const String data = '/settings/data';

  static const String settings = '/settings';
  static const String settingsLook = '/settings/look';
  static const String settingsRequests = '/settings/requests';
  static const String theme = '/settings/theme';
  static const String defaultHeaders = '/settings/headers';
  static const String about = '/about';
  static const String privacy = '/privacy';
  static const String permissions = '/permissions';
}
