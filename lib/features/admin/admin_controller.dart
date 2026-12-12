import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/admin_repository.dart';
import '../../models/admin_family.dart';
import '../../models/api_exception.dart';
import '../../models/app_user.dart';
import '../auth/auth_controller.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(ref.watch(apiClientProvider));
});

class AdminFamiliesState {
  final List<AdminFamily> items;
  final String search;
  final bool? isActiveFilter;
  final int page;
  final int total;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasFetchedOnce;
  final String? error;

  const AdminFamiliesState({
    this.items = const [],
    this.search = '',
    this.isActiveFilter,
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasFetchedOnce = false,
    this.error,
  });

  AdminFamiliesState copyWith({
    List<AdminFamily>? items,
    String? search,
    bool? isActiveFilter,
    bool clearActiveFilter = false,
    int? page,
    int? total,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasFetchedOnce,
    String? error,
    bool clearError = false,
  }) {
    return AdminFamiliesState(
      items: items ?? this.items,
      search: search ?? this.search,
      isActiveFilter:
          clearActiveFilter ? null : (isActiveFilter ?? this.isActiveFilter),
      page: page ?? this.page,
      total: total ?? this.total,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasFetchedOnce: hasFetchedOnce ?? this.hasFetchedOnce,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final adminFamiliesProvider =
    NotifierProvider<AdminFamiliesController, AdminFamiliesState>(
  AdminFamiliesController.new,
);

class AdminFamiliesController extends Notifier<AdminFamiliesState> {
  Timer? _debounce;

  @override
  AdminFamiliesState build() {
    ref.onDispose(() => _debounce?.cancel());
    final user = ref.watch(authProvider.select((s) => s.user));
    if (user != null && user.isSuperAdmin) {
      Future.microtask(refresh);
    }
    return const AdminFamiliesState();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  void setSearch(String value) {
    state = state.copyWith(search: value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  Future<void> setActiveFilter(bool? isActive) async {
    state = state.copyWith(
      isActiveFilter: isActive,
      clearActiveFilter: isActive == null,
    );
    await refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await _repo.fetchFamilies(
        search: state.search,
        isActive: state.isActiveFilter,
        page: 1,
      );
      state = state.copyWith(
        items: res.items,
        page: res.page,
        total: res.total,
        hasMore: res.hasMore,
        isLoading: false,
        hasFetchedOnce: true,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        isLoading: false,
        hasFetchedOnce: true,
        error: e.message,
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final res = await _repo.fetchFamilies(
        search: state.search,
        isActive: state.isActiveFilter,
        page: state.page + 1,
      );
      state = state.copyWith(
        items: [...state.items, ...res.items],
        page: res.page,
        total: res.total,
        hasMore: res.hasMore,
        isLoadingMore: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoadingMore: false, error: e.message);
    }
  }

  Future<AdminFamily> createFamily(String name) async {
    final created = await _repo.createFamily(name);
    await refresh();
    return created;
  }

  Future<void> deactivateFamily(int familyId) async {
    await _repo.deactivateFamily(familyId);
    await refresh();
  }
}

class AdminUsersState {
  final List<AppUser> items;
  final String search;
  final String? statusFilter;
  final bool? canClearFilter;
  final int page;
  final int total;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasFetchedOnce;
  final String? error;

  const AdminUsersState({
    this.items = const [],
    this.search = '',
    this.statusFilter,
    this.canClearFilter,
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasFetchedOnce = false,
    this.error,
  });

  AdminUsersState copyWith({
    List<AppUser>? items,
    String? search,
    String? statusFilter,
    bool clearStatusFilter = false,
    bool? canClearFilter,
    bool clearCanClearFilter = false,
    int? page,
    int? total,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasFetchedOnce,
    String? error,
    bool clearError = false,
  }) {
    return AdminUsersState(
      items: items ?? this.items,
      search: search ?? this.search,
      statusFilter:
          clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
      canClearFilter:
          clearCanClearFilter ? null : (canClearFilter ?? this.canClearFilter),
      page: page ?? this.page,
      total: total ?? this.total,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasFetchedOnce: hasFetchedOnce ?? this.hasFetchedOnce,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final adminUsersProvider =
    NotifierProvider<AdminUsersController, AdminUsersState>(
  AdminUsersController.new,
);

class AdminUsersController extends Notifier<AdminUsersState> {
  Timer? _debounce;

  @override
  AdminUsersState build() {
    ref.onDispose(() => _debounce?.cancel());
    final user = ref.watch(authProvider.select((s) => s.user));
    if (user != null && user.isSuperAdmin) {
      Future.microtask(refresh);
    }
    return const AdminUsersState();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  void setSearch(String value) {
    state = state.copyWith(search: value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  Future<void> setStatusFilter(String? status) async {
    state = state.copyWith(
      statusFilter: status,
      clearStatusFilter: status == null || status.isEmpty,
    );
    await refresh();
  }

  Future<void> setCanClearFilter(bool? canClear) async {
    state = state.copyWith(
      canClearFilter: canClear,
      clearCanClearFilter: canClear == null,
    );
    await refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await _repo.fetchUsers(
        search: state.search,
        status: state.statusFilter,
        canClear: state.canClearFilter,
        page: 1,
      );
      state = state.copyWith(
        items: res.items,
        page: res.page,
        total: res.total,
        hasMore: res.hasMore,
        isLoading: false,
        hasFetchedOnce: true,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        isLoading: false,
        hasFetchedOnce: true,
        error: e.message,
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final res = await _repo.fetchUsers(
        search: state.search,
        status: state.statusFilter,
        canClear: state.canClearFilter,
        page: state.page + 1,
      );
      state = state.copyWith(
        items: [...state.items, ...res.items],
        page: res.page,
        total: res.total,
        hasMore: res.hasMore,
        isLoadingMore: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoadingMore: false, error: e.message);
    }
  }

  Future<void> toggleCanClear(int userId, bool nextVal) async {
    final updated = await _repo.setUserCanClear(userId, nextVal);
    state = state.copyWith(
      items: [
        for (final u in state.items) u.id == userId ? updated : u,
      ],
    );
  }

  Future<void> setSuspended(int userId, bool suspended) async {
    final updated = await _repo.setUserSuspended(userId, suspended);
    state = state.copyWith(
      items: [
        for (final u in state.items) u.id == userId ? updated : u,
      ],
    );
  }
}
