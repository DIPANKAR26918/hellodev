import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/auth_screens.dart';
import '../../features/create/presentation/create_screen.dart';
import '../../features/create/presentation/creator_draft_editor_screen.dart';
import '../../features/create/presentation/creator_studio_screen.dart';
import '../../features/create/presentation/creator_video_editor_screen.dart';
import '../../features/explore/presentation/explore_screen.dart';
import '../../features/feed/presentation/feed_screen.dart';
import '../../features/inbox/presentation/inbox_screen.dart';
import '../../features/messaging/presentation/conversation_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/public_profile_screen.dart';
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
  Listenable? refreshListenable,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      if (supabaseClient == null) return null;

      final hasSession = supabaseClient.auth.currentSession != null;
      final location = state.matchedLocation;
      final isPublicAuthRoute =
          location == AppRoutes.auth ||
          location == AppRoutes.signUp ||
          location == AppRoutes.forgotPassword;

      if (location == AppRoutes.updatePassword) return null;
      if (!hasSession && !isPublicAuthRoute) {
        return Uri(
          path: AppRoutes.auth,
          queryParameters: {'from': state.uri.toString()},
        ).toString();
      }
      if (hasSession && isPublicAuthRoute) {
        final requestedLocation = _safePostAuthLocation(
          state.uri.queryParameters['from'],
        );
        return requestedLocation ?? AppRoutes.feed;
      }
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
        path: AppRoutes.updatePassword,
        name: 'update-password',
        builder: (context, state) => const UpdatePasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.safetyCenter,
        name: 'safety-center',
        builder: (context, state) => const SafetyCenterScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          const rootBranchLocations = {
            AppRoutes.feed,
            AppRoutes.explore,
            AppRoutes.create,
            AppRoutes.reels,
            AppRoutes.inbox,
            AppRoutes.profile,
          };
          final isBranchRoot = rootBranchLocations.contains(
            state.matchedLocation,
          );
          return AppShell(
            navigationShell: navigationShell,
            isImmersive: state.matchedLocation.startsWith('/story/'),
            canPopCurrentRoute:
                !isBranchRoot || navigationShell.currentIndex == 0,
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
                builder: (context, state) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.create,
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
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.reels,
                name: 'reels',
                builder: (context, state) => ReelsScreen(
                  initialPostId: state.uri.queryParameters['postId'],
                  isActive: navigationShell.currentIndex == 3,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.inbox,
                name: 'inbox',
                builder: (context, state) => const InboxScreen(),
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
                    path: 'edit',
                    name: 'edit-profile',
                    builder: (context, state) => const EditProfileScreen(),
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
