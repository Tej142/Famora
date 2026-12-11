import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/activity/activity_screen.dart';
import '../features/admin/admin_shell_screen.dart';
import '../features/auth/account_settings_screen.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/auth/reset_password_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/auth/sign_up_screen.dart';
import '../features/auth/waiting_approval_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/home/home_screen.dart';
import '../features/members/members_screen.dart';
import '../widgets/app_shell.dart';

class AppRoutes {
  AppRoutes._();

  static const loading = '/loading';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const waiting = '/waiting';
  static const home = '/';
  static const expenses = '/expenses';
  static const activity = '/activity';
  static const members = '/members';
  static const settings = '/settings';
  static const admin = '/admin';
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(authRouterNotifierProvider);

  return GoRouter(
    initialLocation: AppRoutes.loading,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;

      switch (auth.status) {
        case AuthStatus.initializing:
          return loc == AppRoutes.loading ? null : AppRoutes.loading;
        case AuthStatus.unauthenticated:
          if (loc == AppRoutes.signIn ||
              loc == AppRoutes.signUp ||
              loc == AppRoutes.forgotPassword ||
              loc == AppRoutes.resetPassword) {
            return null;
          }
          return AppRoutes.signIn;
        case AuthStatus.pending:
          if (loc == AppRoutes.resetPassword) return null;
          return loc == AppRoutes.waiting ? null : AppRoutes.waiting;
        case AuthStatus.superAdmin:
          if (loc == AppRoutes.admin ||
              loc == AppRoutes.settings ||
              loc == AppRoutes.resetPassword) {
            return null;
          }
          return AppRoutes.admin;
        case AuthStatus.active:
          const blockedForActive = {
            AppRoutes.loading,
            AppRoutes.signIn,
            AppRoutes.signUp,
            AppRoutes.forgotPassword,
            AppRoutes.waiting,
            AppRoutes.admin,
          };
          if (blockedForActive.contains(loc)) {
            return AppRoutes.home;
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: AppRoutes.loading,
        builder: (_, _) => const _StartupLoadingScreen(),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        builder: (_, _) => const SignInScreen(),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        builder: (_, _) => const SignUpScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (_, state) => ResetPasswordScreen(
          initialToken: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: AppRoutes.waiting,
        builder: (_, _) => const WaitingApprovalScreen(),
      ),
      GoRoute(
        path: AppRoutes.admin,
        builder: (_, _) => const AdminShellScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) {
          final auth = ref.watch(authProvider);
          if (auth.status == AuthStatus.superAdmin) {
            return const AccountSettingsScreen();
          }
          return AppShell(
            currentLocation: state.matchedLocation,
            child: const AccountSettingsScreen(),
          );
        },
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(
          currentLocation: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            builder: (_, _) => const HomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.expenses,
            builder: (_, state) => ExpensesScreen(
              initialMonth: state.uri.queryParameters['month'],
            ),
          ),
          GoRoute(
            path: AppRoutes.activity,
            builder: (_, _) => const ActivityScreen(),
          ),
          GoRoute(
            path: AppRoutes.members,
            builder: (_, _) => const MembersScreen(),
          ),
        ],
      ),
    ],
  );
});

class _StartupLoadingScreen extends StatelessWidget {
  const _StartupLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
