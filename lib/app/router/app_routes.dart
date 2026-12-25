abstract final class AppRoutes {
  static const feed = '/';
  static const explore = '/explore';
  static const search = '/search';
  static const liveStudioPath = '/live';
  static const topicDiscovery = 'topics';
  static const topicDiscoveryPath = '/explore/topics';
  static const live = '/live';
  static const create = '/live/create';
  static const creatorStudio = 'studio';
  static const creatorDraft = 'draft/:draftId';
  static const creatorVideoEditor = 'video-editor';
  static const reels = '/reels';
  static const inbox = '/inbox';
  static const profile = '/profile';
  static const safetyCenter = '/safety';
  static const editProfile = '/profile/edit';
  static const githubIntegration = '/profile/github';
  static const platformConnections = 'connections';
  static const platformConnectionsPath = '/profile/connections';
  static const developerDirectory = 'developers';
  static const developerDirectoryPath = '/explore/developers';
  static const codingSession = '/coding-session/:sessionId';
  static const publicProfile = 'user/:profileId';
  static const storyViewer = 'story/:storyId';
  static const notifications = '/notifications';
  static const notificationsRoute = 'notifications';
  static const conversation = 'conversation/:conversationId';

  static String storyViewerPath(String storyId) => '/story/$storyId';
  static String publicProfilePath(String profileId) => '/profile/user/$profileId';
  static String codingSessionPath(String sessionId) => '/coding-session/$sessionId';
  static String conversationPath(String conversationId) =>
      '/inbox/conversation/$conversationId';
  static String creatorStudioPath() => '/live/create/studio';
  static String creatorDraftPath(String draftId) => '/live/create/draft/$draftId';
  static String creatorVideoEditorPath() => '/live/create/video-editor';

  static const auth = '/auth';
  static const authComplete = '/auth/complete';
  static const onboarding = '/onboarding';
  static const suggestedDevelopers = '/onboarding/developers';
  static const welcome = '/welcome';
  static const signUp = '/auth/sign-up';
  static const forgotPassword = '/auth/forgot-password';
  static const updatePassword = '/reset-password';
}
