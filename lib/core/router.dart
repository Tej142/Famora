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
import '../features/earnings/earnings_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/home/home_screen.dart';
import '../features/members/members_screen.dart';
import '../widgets/app_shell.dart';
import 'motion.dart';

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
  static const earnings = '/earnings';
  static const activity = '/activity';
  static const members = '/members';
  static const settings = '/settings';
  static const admin = '/admin';
  static const adminSettings = '/admin/settings';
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
          if (loc == AppRoutes.settings) return AppRoutes.adminSettings;
          if (loc == AppRoutes.admin ||
              loc == AppRoutes.adminSettings ||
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
            AppRoutes.adminSettings,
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
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          const _StartupLoadingScreen(),
          context: context,
        ),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          const SignInScreen(),
          context: context,
        ),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          const SignUpScreen(),
          context: context,
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          const ForgotPasswordScreen(),
          context: context,
        ),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          ResetPasswordScreen(
            initialToken: state.uri.queryParameters['token'],
          ),
          context: context,
        ),
      ),
      GoRoute(
        path: AppRoutes.waiting,
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          const WaitingApprovalScreen(),
          context: context,
        ),
      ),
      GoRoute(
        path: AppRoutes.admin,
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          const AdminShellScreen(),
          context: context,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminSettings,
        pageBuilder: (context, state) => AppTransitions.page(
          state,
          const AccountSettingsScreen(),
          context: context,
        ),
      ),
      ShellRoute(
        pageBuilder: (context, state, child) => AppTransitions.page(
          state,
          AppShell(
            currentLocation: state.matchedLocation,
            child: child,
          ),
          context: context,
        ),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            pageBuilder: (context, state) => AppTransitions.page(
              state,
              const HomeScreen(),
              context: context,
            ),
          ),
          GoRoute(
            path: AppRoutes.expenses,
            pageBuilder: (context, state) => AppTransitions.page(
              state,
              ExpensesScreen(
                initialMonth: state.uri.queryParameters['month'],
              ),
              context: context,
            ),
          ),
          GoRoute(
            path: AppRoutes.earnings,
            pageBuilder: (context, state) => AppTransitions.page(
              state,
              const EarningsScreen(),
              context: context,
            ),
          ),
          GoRoute(
            path: AppRoutes.activity,
            pageBuilder: (context, state) => AppTransitions.page(
              state,
              const ActivityScreen(),
              context: context,
            ),
          ),
          GoRoute(
            path: AppRoutes.members,
            pageBuilder: (context, state) => AppTransitions.page(
              state,
              const MembersScreen(),
              context: context,
            ),
          ),
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => AppTransitions.page(
              state,
              const AccountSettingsScreen(),
              context: context,
            ),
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
