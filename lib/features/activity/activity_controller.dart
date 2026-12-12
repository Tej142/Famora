import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/activity_repository.dart';
import '../../models/activity_entry.dart';
import '../../models/api_exception.dart';
import '../auth/auth_controller.dart';

enum ActivityDatePreset { allTime, last7Days, last30Days, custom }

final activityRepositoryProvider = Provider<ActivityRepository>((ref) {
  return ActivityRepository(ref.watch(apiClientProvider));
});

class ActivityState {
  final List<ActivityEntry> items;
  final String search;
  final String? action;
  final int? memberId;
  final ActivityDatePreset datePreset;
  final DateTime? customFrom;
  final DateTime? customTo;
  final int page;
  final int total;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasFetchedOnce;
  final String? error;

  const ActivityState({
    this.items = const [],
    this.search = '',
    this.action,
    this.memberId,
    this.datePreset = ActivityDatePreset.allTime,
    this.customFrom,
    this.customTo,
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasFetchedOnce = false,
    this.error,
  });

  bool get hasFilters =>
      search.trim().isNotEmpty ||
      (action != null && action!.isNotEmpty) ||
      memberId != null ||
      datePreset != ActivityDatePreset.allTime;

  ActivityState copyWith({
    List<ActivityEntry>? items,
    String? search,
    String? action,
    bool clearAction = false,
    int? memberId,
    bool clearMemberId = false,
    ActivityDatePreset? datePreset,
    DateTime? customFrom,
    DateTime? customTo,
    bool clearCustomDates = false,
    int? page,
    int? total,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasFetchedOnce,
    String? error,
    bool clearError = false,
  }) {
    return ActivityState(
      items: items ?? this.items,
      search: search ?? this.search,
      action: clearAction ? null : (action ?? this.action),
      memberId: clearMemberId ? null : (memberId ?? this.memberId),
      datePreset: datePreset ?? this.datePreset,
      customFrom: clearCustomDates ? null : (customFrom ?? this.customFrom),
      customTo: clearCustomDates ? null : (customTo ?? this.customTo),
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

final activityProvider = NotifierProvider<ActivityController, ActivityState>(
  ActivityController.new,
);

class ActivityController extends Notifier<ActivityState> {
  Timer? _searchDebounce;

  @override
  ActivityState build() {
    ref.onDispose(() => _searchDebounce?.cancel());
    final userId = ref.watch(authProvider.select((s) => s.user?.id));
    if (userId != null) {
      Future.microtask(refresh);
    }
    return const ActivityState();
  }

  ActivityRepository get _repo => ref.read(activityRepositoryProvider);

  (DateTime?, DateTime?) _resolveDateBounds() {
    final now = DateTime.now();
    switch (state.datePreset) {
      case ActivityDatePreset.allTime:
        return (null, null);
      case ActivityDatePreset.last7Days:
        final start = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 6));
        return (start, null);
      case ActivityDatePreset.last30Days:
        final start = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 29));
        return (start, null);
      case ActivityDatePreset.custom:
        final from = state.customFrom;
        final to = state.customTo != null
            ? DateTime(
                state.customTo!.year,
                state.customTo!.month,
                state.customTo!.day,
                23,
                59,
                59,
              )
            : null;
        return (from, to);
    }
  }

  void setSearch(String value) {
    state = state.copyWith(search: value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  Future<void> setAction(String? action) async {
    state = state.copyWith(
      action: action,
      clearAction: action == null || action.isEmpty,
    );
    await refresh();
  }

  Future<void> setMemberId(int? memberId) async {
    state = state.copyWith(
      memberId: memberId,
      clearMemberId: memberId == null,
    );
    await refresh();
  }

  Future<void> setDatePreset(
    ActivityDatePreset preset, {
    DateTime? customFrom,
    DateTime? customTo,
  }) async {
    state = state.copyWith(
      datePreset: preset,
      customFrom: customFrom,
      customTo: customTo,
      clearCustomDates: preset != ActivityDatePreset.custom,
    );
    await refresh();
  }

  Future<void> clearFilters() async {
    _searchDebounce?.cancel();
    state = ActivityState(isLoading: true, items: state.items);
    await refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final (from, to) = _resolveDateBounds();
    try {
      final result = await _repo.fetchActivity(
        search: state.search,
        action: state.action,
        memberId: state.memberId,
        dateFrom: from,
        dateTo: to,
        page: 1,
        perPage: 20,
      );
      state = state.copyWith(
        items: result.items,
        page: result.page,
        total: result.total,
        hasMore: result.hasMore,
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
    final (from, to) = _resolveDateBounds();
    try {
      final result = await _repo.fetchActivity(
        search: state.search,
        action: state.action,
        memberId: state.memberId,
        dateFrom: from,
        dateTo: to,
        page: state.page + 1,
        perPage: 20,
      );
      state = state.copyWith(
        items: [...state.items, ...result.items],
        page: result.page,
        total: result.total,
        hasMore: result.hasMore,
        isLoadingMore: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoadingMore: false, error: e.message);
    }
  }
}
