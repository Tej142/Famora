import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/expenses_repository.dart';
import '../../models/api_exception.dart';
import '../../models/expense.dart';
import '../../models/family_member.dart';
import '../auth/auth_controller.dart';
import 'expense_filter_logic.dart';

final expensesRepositoryProvider = Provider<ExpensesRepository>((ref) {
  return ExpensesRepository(ref.watch(apiClientProvider));
});

final familyMembersFilterProvider = FutureProvider<List<FamilyMember>>((ref) {
  ref.watch(authProvider.select((s) => s.user?.id));
  return ref.watch(expensesRepositoryProvider).fetchMembersForFilter();
});

class ExpensesState {
  final List<Expense> items;
  final ExpenseFilterCriteria filters;
  final ExpensesSummary summary;
  final List<String> availableMonths;
  final int page;
  final int total;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasFetchedOnce;
  final String? error;

  const ExpensesState({
    this.items = const [],
    this.filters = const ExpenseFilterCriteria(),
    this.summary = const ExpensesSummary(
      count: 0,
      totalAmount: 0,
      clearedAmount: 0,
      remainingAmount: 0,
    ),
    this.availableMonths = const [],
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasFetchedOnce = false,
    this.error,
  });

  ExpensesState copyWith({
    List<Expense>? items,
    ExpenseFilterCriteria? filters,
    ExpensesSummary? summary,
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
    return ExpensesState(
      items: items ?? this.items,
      filters: filters ?? this.filters,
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

final expensesProvider =
    NotifierProvider<ExpensesController, ExpensesState>(
  ExpensesController.new,
);

class ExpensesController extends Notifier<ExpensesState> {
  Timer? _searchDebounce;

  @override
  ExpensesState build() {
    ref.onDispose(() => _searchDebounce?.cancel());
    final userId = ref.watch(authProvider.select((s) => s.user?.id));
    if (userId != null) {
      Future.microtask(refresh);
    }
    return const ExpensesState();
  }

  ExpensesRepository get _repo => ref.read(expensesRepositoryProvider);

  Future<void> applyInitialMonth(String? month) async {
    if (month == state.filters.month) {
      await refresh();
      return;
    }
    state = state.copyWith(
      filters: state.filters.copyWith(
        month: month,
        clearMonth: month == null || month.isEmpty,
      ),
    );
    await refresh();
  }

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

  Future<void> setStatus(ExpenseStatus? status) async {
    state = state.copyWith(
      filters: state.filters.copyWith(
        status: status,
        clearStatus: status == null,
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
    state = state.copyWith(filters: const ExpenseFilterCriteria());
    await refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await _repo.fetchExpenses(
        search: state.filters.search,
        month: state.filters.month,
        status: state.filters.status?.name,
        memberId: state.filters.memberId,
        page: 1,
        perPage: 9,
      );
      state = state.copyWith(
        items: result.items,
        summary: result.summary,
        availableMonths: result.availableMonths,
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
    try {
      final nextPage = state.page + 1;
      final result = await _repo.fetchExpenses(
        search: state.filters.search,
        month: state.filters.month,
        status: state.filters.status?.name,
        memberId: state.filters.memberId,
        page: nextPage,
        perPage: 9,
      );
      state = state.copyWith(
        items: [...state.items, ...result.items],
        summary: result.summary,
        availableMonths: result.availableMonths,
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
