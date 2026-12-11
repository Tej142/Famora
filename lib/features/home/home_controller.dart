import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/dashboard_repository.dart';
import '../../models/dashboard_data.dart';
import '../auth/auth_controller.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return DashboardRepository(ref.watch(apiClientProvider));
});

final dashboardProvider = FutureProvider<DashboardData>((ref) async {
  // Re-fetch automatically when authenticated user changes.
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(dashboardRepositoryProvider).fetchDashboard();
});
