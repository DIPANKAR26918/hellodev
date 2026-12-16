import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/auth_gate_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/sign_in_screen.dart';
import '../../features/auth/presentation/sign_up_screen.dart';
import '../../features/auth/presentation/update_password_screen.dart';
import '../../features/auth/presentation/verification_sent_screen.dart';
import '../../features/create/presentation/create_screen.dart';
import '../../features/explore/presentation/explore_screen.dart';
import '../../features/feed/presentation/feed_screen.dart';
import '../../features/inbox/presentation/inbox_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/profile_setup_screen.dart';
import '../shell/app_shell.dart';
import 'app_route_error_screen.dart';
import 'app_routes.dart';
import 'auth_router_refresh_notifier.dart';

GoRouter buildAppRouter({
  SupabaseClient? supabaseClient,
  AuthRouterRefreshNotifier? authRefreshNotifier,
  String initialLocation = AppRoutes.entry,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: authRefreshNotifier,
    redirect: (context, state) {
      if (supabaseClient == null) {
        return null;
      }

      final location = state.uri.path;
      final hasSession = supabaseClient.auth.currentSession != null;
      final isAuthRoute = location.startsWith('/auth/');

      if (authRefreshNotifier?.isPasswordRecovery == true) {
        return location == AppRoutes.authUpdatePassword
            ? null
            : AppRoutes.authUpdatePassword;
      }

      if (location == AppRoutes.authUpdatePassword) {
        return hasSession ? AppRoutes.entry : AppRoutes.authSignIn;
      }

      if (!hasSession && !isAuthRoute) {
        return AppRoutes.authSignIn;
      }

      if (hasSession && isAuthRoute) {
        return AppRoutes.entry;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.entry,
        name: 'entry',
        builder: (context, state) => const AuthGateScreen(),
      ),
      GoRoute(
        path: AppRoutes.authSignIn,
        name: 'sign-in',
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: AppRoutes.authSignUp,
        name: 'sign-up',
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: AppRoutes.authForgotPassword,
        name: 'forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.authVerificationSent,
        name: 'verification-sent',
        builder: (context, state) => VerificationSentScreen(
          email: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.authUpdatePassword,
        name: 'update-password',
        builder: (context, state) => const UpdatePasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        name: 'onboarding',
        builder: (context, state) => const ProfileSetupScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.feed,
                name: 'feed',
                builder: (context, state) => const FeedScreen(),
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
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.inbox,
                name: 'inbox',
                builder: (context, state) => const InboxScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                name: 'profile',
                builder: (context, state) => const ProfileScreen(),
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
