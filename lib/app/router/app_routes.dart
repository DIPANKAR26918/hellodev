abstract final class AppRoutes {
  static const feed = '/';
  static const explore = '/explore';
  static const create = '/create';
  static const reels = '/reels';
  static const inbox = '/inbox';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const storyViewer = 'story/:storyId';
  static const notifications = '/notifications';
  static const notificationsRoute = 'notifications';
  static const conversation = 'conversation/:conversationId';
  static const notifications = '/notifications';
  static const conversation = 'conversation/:conversationId';

  static String storyViewerPath(String storyId) => '/story/$storyId';
  static String conversationPath(String id) => '/inbox/conversation/$id';
  static String conversationPath(String conversationId) =>
      '/inbox/conversation/$conversationId';

  static const auth = '/auth';
  static const signUp = '/auth/sign-up';
  static const forgotPassword = '/auth/forgot-password';
  static const updatePassword = '/reset-password';
}
