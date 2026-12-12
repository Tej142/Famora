import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../data/repositories/earnings_repository.dart';
import '../../models/api_exception.dart';
import '../../models/earning.dart';
import '../auth/auth_controller.dart';
import 'earning_filter_logic.dart';

final earningsRepositoryProvider = Provider<EarningsRepository>((ref) {
  return EarningsRepository(ref.watch(apiClientProvider));
});

String currentMonthKeyNow() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
}

class EarningsState {
  final List<Earning> items;
  final EarningFilterCriteria filters;
  final EarningsListSummary listSummary;
  final EarningsSummaryData? summary;
  final List<String> availableMonths;
  final int page;
  final int total;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasFetchedOnce;
  final String? error;

  const EarningsState({
    this.items = const [],
    this.filters = const EarningFilterCriteria(),
    this.listSummary = const EarningsListSummary(
      activeCount: 0,
      earnedAmount: 0,
    ),
    this.summary,
    this.availableMonths = const [],
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasFetchedOnce = false,
    this.error,
  });

  EarningsState copyWith({
    List<Earning>? items,
    EarningFilterCriteria? filters,
    EarningsListSummary? listSummary,
    EarningsSummaryData? summary,
    List<String>? availableMonths,
    int? page,
    int? total,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasFetchedOnce,
    String? error,
    bool clearError = false,
  }) {
    return EarningsState(
      items: items ?? this.items,
      filters: filters ?? this.filters,
      listSummary: listSummary ?? this.listSummary,
      summary: summary ?? this.summary,
      availableMonths: availableMonths ?? this.availableMonths,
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

final earningsProvider =
    NotifierProvider<EarningsController, EarningsState>(
  EarningsController.new,
);

class EarningsController extends Notifier<EarningsState> {
  Timer? _searchDebounce;

  @override
  EarningsState build() {
    ref.onDispose(() => _searchDebounce?.cancel());
    final userId = ref.watch(authProvider.select((s) => s.user?.id));
    final initialMonth = currentMonthKeyNow();
    if (userId != null) {
      Future.microtask(refresh);
    }
    return EarningsState(
      filters: EarningFilterCriteria(month: initialMonth),
      availableMonths: [initialMonth],
      summary: EarningsSummaryData(
        month: initialMonth,
        label: formatMonthYear(DateTime.now()),
        entryCount: 0,
        earned: 0,
        paid: 0,
        uploaded: 0,
        leftNow: 0,
        freeAfterBills: 0,
        series: const [],
      ),
    );
  }

  EarningsRepository get _repo => ref.read(earningsRepositoryProvider);

  void setSearch(String value) {
    state = state.copyWith(filters: state.filters.copyWith(search: value));
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  Future<void> setMonth(String? month) async {
    state = state.copyWith(
      filters: state.filters.copyWith(
        month: month,
        clearMonth: month == null || month.isEmpty,
      ),
    );
    await refresh();
  }

  Future<void> setSource(String? source) async {
    state = state.copyWith(
      filters: state.filters.copyWith(
        source: source,
        clearSource: source == null || source.isEmpty,
      ),
    );
    await refresh();
  }

  Future<void> setMemberId(int? memberId) async {
    state = state.copyWith(
      filters: state.filters.copyWith(
        memberId: memberId,
        clearMemberId: memberId == null,
      ),
    );
    await refresh();
  }

  Future<void> clearAllFilters() async {
    _searchDebounce?.cancel();
    state = state.copyWith(
      filters: EarningFilterCriteria(month: currentMonthKeyNow()),
    );
    await refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final summaryMonth = (state.filters.month != null &&
            state.filters.month!.isNotEmpty)
        ? state.filters.month!
        : currentMonthKeyNow();
    try {
      final results = await Future.wait([
        _repo.fetchEarnings(
          search: state.filters.search,
          month: state.filters.month,
          source: state.filters.source,
          memberId: state.filters.memberId,
          page: 1,
          perPage: 20,
        ),
        _repo.fetchSummary(month: summaryMonth),
      ]);
      final page = results[0] as EarningsPage;
      final summary = results[1] as EarningsSummaryData;
      state = state.copyWith(
        items: page.items,
        listSummary: page.summary,
        summary: summary,
        availableMonths: page.availableMonths,
        page: page.page,
        total: page.total,
        hasMore: page.hasMore,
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
      final result = await _repo.fetchEarnings(
        search: state.filters.search,
        month: state.filters.month,
        source: state.filters.source,
        memberId: state.filters.memberId,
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
