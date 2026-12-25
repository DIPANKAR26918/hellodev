import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/presentation/auth_flow_screens.dart';
import '../../features/auth/presentation/auth_screens.dart';
import '../../features/build/presentation/build_hub_screen.dart';
import '../../features/collaboration/presentation/coding_room_screen.dart';
import '../../features/collaboration/presentation/live_studio_screen.dart';
import '../../features/connect/presentation/connect_hub_screen.dart';
import '../../features/create/presentation/create_screen.dart';
import '../../features/create/presentation/creator_draft_editor_screen.dart';
import '../../features/create/presentation/creator_studio_screen.dart';
import '../../features/create/presentation/creator_video_editor_screen.dart';
import '../../features/developers/presentation/developer_directory_screen.dart';
import '../../features/explore/presentation/explore_screen.dart';
import '../../features/feed/presentation/feed_screen.dart';
import '../../features/github/presentation/github_integration_screen.dart';
import '../../features/messaging/presentation/conversation_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/public_profile_screen.dart';
import '../../features/ranking/presentation/coding_platform_connections_screen.dart';
import '../../features/social/domain/social_models.dart';
import '../../features/social/presentation/notifications_screen.dart';
import '../../features/social/presentation/reels_screen.dart';
import '../../features/social/presentation/safety_center_screen.dart';
import '../../features/social/presentation/story_viewer_screen.dart';
import '../shell/app_shell.dart';
import 'app_route_error_screen.dart';
import 'app_routes.dart';

String? _safePostAuthLocation(String? location) {
  if (location == null || location.isEmpty) return null;
  final uri = Uri.tryParse(location);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      !uri.path.startsWith('/') ||
      uri.path == AppRoutes.auth ||
      uri.path.startsWith('${AppRoutes.auth}/') ||
      uri.path == AppRoutes.updatePassword) {
    return null;
  }
  return uri.toString();
}

GoRouter buildAppRouter({
  String initialLocation = AppRoutes.feed,
  SupabaseClient? supabaseClient,
  AuthRouteState? authRouteState,
  Listenable? refreshListenable,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    redirect: (context, state) async {
      final client = supabaseClient;
      if (client == null) return null;

      final session = client.auth.currentSession;
      final userId = session?.user.id;
      final hasSession = session != null && userId != null;
      final location = state.matchedLocation;
      final isPublicAuthRoute =
          location == AppRoutes.auth ||
          location == AppRoutes.signUp ||
          location == AppRoutes.forgotPassword;
      final isOnboardingRoute =
          location == AppRoutes.onboarding ||
          location == AppRoutes.suggestedDevelopers;

      if (location == AppRoutes.updatePassword) return null;

      if (!hasSession) {
        if (isPublicAuthRoute) return null;
        return Uri(
          path: AppRoutes.auth,
          queryParameters: {'from': state.uri.toString()},
        ).toString();
      }

      if (isPublicAuthRoute) {
        final emailVerified =
            authRouteState?.consumeEmailVerificationReturn(userId) ?? false;
        final nextLocation = _safePostAuthLocation(
          state.uri.queryParameters['from'],
        );
        final queryParameters = <String, String>{};
        if (emailVerified) queryParameters['emailVerified'] = '1';
        if (nextLocation != null) queryParameters['next'] = nextLocation;
        return Uri(
          path: AppRoutes.authComplete,
          queryParameters:
              queryParameters.isEmpty ? null : queryParameters,
        ).toString();
      }

      if (location == AppRoutes.authComplete) return null;

      final onboardingCompleted = authRouteState == null
          ? ((await client
                      .from('profiles')
                      .select('onboarding_completed')
                      .eq('id', userId)
                      .maybeSingle())?['onboarding_completed']
                  as bool? ??
              false)
          : await authRouteState.isOnboardingCompleted(client, userId);

      if (location == AppRoutes.welcome) return null;
      if (isOnboardingRoute) {
        return onboardingCompleted ? AppRoutes.feed : null;
      }
      if (!onboardingCompleted) return AppRoutes.authComplete;
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.auth,
        name: 'sign-in',
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        name: 'sign-up',
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        name: 'forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.authComplete,
        name: 'auth-complete',
        builder: (context, state) => AuthCompletionScreen(
          emailVerified: state.uri.queryParameters['emailVerified'] == '1',
          nextLocation: _safePostAuthLocation(
            state.uri.queryParameters['next'],
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        name: 'profile-onboarding',
        builder: (context, state) => const ProfileOnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.suggestedDevelopers,
        name: 'suggested-developers',
        builder: (context, state) => const SuggestedDevelopersScreen(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        name: 'new-user-welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.updatePassword,
        name: 'update-password',
        builder: (context, state) => const UpdatePasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.codingSession,
        name: 'coding-session',
        builder: (context, state) => CodingRoomScreen(
          sessionId: state.pathParameters['sessionId']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.safetyCenter,
        name: 'safety-center',
        builder: (context, state) => PopScope<Object?>(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) context.go(AppRoutes.feed);
          },
          child: const SafetyCenterScreen(),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(
            navigationShell: navigationShell,
            showHomeHeader: state.matchedLocation == AppRoutes.feed,
            isImmersive: state.matchedLocation.startsWith('/story/'),
            canPopCurrentRoute: state.matchedLocation == AppRoutes.feed,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.feed,
                name: 'home',
                builder: (context, state) => const FeedScreen(),
                routes: [
                  GoRoute(
                    path: AppRoutes.storyViewer,
                    name: 'story-viewer',
                    builder: (context, state) => StoryViewerScreen(
                      storyId: state.pathParameters['storyId']!,
                    ),
                  ),
                  GoRoute(
                    path: AppRoutes.topicDiscovery,
                    name: 'topic-discovery',
                    builder: (context, state) => const ExploreScreen(),
                  ),
                  GoRoute(
                    path: AppRoutes.notificationsRoute,
                    name: 'notifications',
                    builder: (context, state) => const NotificationsScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.explore,
                name: 'explore',
                builder: (context, state) => BuildHubScreen(initialTab: state.uri.queryParameters['tab']),
                routes: [
                  GoRoute(
                    path: AppRoutes.developerDirectory,
                    name: 'developer-directory',
                    builder: (context, state) => DeveloperDirectoryScreen(
                      projectId: state.uri.queryParameters['projectId'],
                    ),
                  ),
                  GoRoute(
                    path: AppRoutes.topicDiscovery,
                    name: 'legacy-topic-discovery',
                    redirect: (context, state) => AppRoutes.topicDiscoveryPath,
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.live,
                name: 'live-studio',
                builder: (context, state) => const LiveStudioScreen(),
                routes: [
                  GoRoute(
                    path: 'create',
                    name: 'create',
                    builder: (context, state) => const CreateScreen(),
                    routes: [
                      GoRoute(
                        path: AppRoutes.creatorStudio,
                        name: 'creator-studio',
                        builder: (context, state) => const CreatorStudioScreen(),
                      ),
                      GoRoute(
                        path: AppRoutes.creatorDraft,
                        name: 'creator-draft',
                        builder: (context, state) => CreatorDraftEditorScreen(
                          draftId: state.pathParameters['draftId']!,
                        ),
                      ),
                      GoRoute(
                        path: AppRoutes.creatorVideoEditor,
                        name: 'creator-video-editor',
                        builder: (context, state) {
                          final args = state.extra;
                          if (args is! CreatorVideoEditorArgs) {
                            return const Scaffold(
                              body: Center(
                                child: Text(
                                  'Choose a Reel video before opening the editor.',
                                ),
                              ),
                            );
                          }
                          return CreatorVideoEditorScreen(args: args);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.search,
                name: 'developer-search',
                builder: (context, state) => const ConnectHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.reels,
                name: 'reels',
                builder: (context, state) => ReelsScreen(
                  initialPostId: state.uri.queryParameters['postId'],
                  initialPost: state.extra is SocialPost
                      ? state.extra as SocialPost
                      : null,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.inbox,
                name: 'inbox',
                builder: (context, state) => const ConnectHubScreen(initialTab: 1),
                routes: [
                  GoRoute(
                    path: AppRoutes.conversation,
                    name: 'conversation',
                    builder: (context, state) => ConversationScreen(
                      conversationId: state.pathParameters['conversationId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                name: 'profile',
                builder: (context, state) => const ProfileScreen(),
                routes: [
                  GoRoute(
                    path: AppRoutes.platformConnections,
                    name: 'coding-platform-connections',
                    builder: (context, state) => CodingPlatformConnectionsScreen(
                      oauthStatus: state.uri.queryParameters['oauth'],
                      oauthPlatform: state.uri.queryParameters['platform'],
                    ),
                  ),
                  GoRoute(
                    path: 'edit',
                    name: 'edit-profile',
                    builder: (context, state) => const EditProfileScreen(),
                  ),
                  GoRoute(
                    path: 'github',
                    name: 'github-integration',
                    builder: (context, state) => const GitHubIntegrationScreen(),
                  ),
                  GoRoute(
                    path: AppRoutes.publicProfile,
                    name: 'public-profile',
                    builder: (context, state) => PublicProfileScreen(
                      profileId: state.pathParameters['profileId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) {
      return AppRouteErrorScreen(location: state.uri);
    },
  );
}
