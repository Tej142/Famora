import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/expense.dart';
import '../../models/family_member.dart';
import '../../widgets/expense_card.dart';
import '../../widgets/skeleton_box.dart';
import '../../widgets/status_chip.dart';
import '../auth/auth_controller.dart';
import 'clear_expense_dialog.dart';
import 'expense_detail_dialog.dart';
import 'expense_filter_logic.dart';
import 'expense_form_dialog.dart';
import 'expenses_controller.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  final String? initialMonth;

  const ExpensesScreen({super.key, this.initialMonth});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    final current = ref.read(expensesProvider);
    _searchController = TextEditingController(text: current.filters.search);
    final membersCurrent = ref.read(familyMembersFilterProvider);
    final shouldRefreshMembers =
        membersCurrent.hasValue || membersCurrent.hasError;
    final initialMonth = widget.initialMonth;
    if (initialMonth != null && initialMonth.isNotEmpty) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(expensesProvider.notifier).applyInitialMonth(initialMonth);
        if (shouldRefreshMembers) ref.invalidate(familyMembersFilterProvider);
        ref.read(authProvider.notifier).syncUserSilently();
      });
    } else if (current.hasFetchedOnce) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(expensesProvider.notifier).refresh();
        if (shouldRefreshMembers) ref.invalidate(familyMembersFilterProvider);
        ref.read(authProvider.notifier).syncUserSilently();
      });
    }
  }

  @override
  void didUpdateWidget(covariant ExpensesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMonth != oldWidget.initialMonth) {
      Future.microtask(() {
        if (!mounted) return;
        if (widget.initialMonth != null && widget.initialMonth!.isNotEmpty) {
          ref
              .read(expensesProvider.notifier)
              .applyInitialMonth(widget.initialMonth);
        } else {
          ref.read(expensesProvider.notifier).refresh();
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _subtitleText(ExpensesState state) {
    final prefix = state.filters.month != null && state.filters.month!.isNotEmpty
        ? formatMonthKey(state.filters.month!)
        : 'All months';
    final count = state.summary.count;
    final unit = count == 1 ? 'expense' : 'expenses';
    return '$prefix · $count $unit · ${rupees(state.summary.totalAmount)} total';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(expensesProvider);
    final membersAsync = ref.watch(familyMembersFilterProvider);
    final user = ref.watch(authProvider).user;
    final canClear = user?.canClear ?? false;
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () => ref.read(expensesProvider.notifier).refresh(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= AppConstants.wideBreakpoint;
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              isWide ? 24 : 16,
              24,
              isWide ? 24 : 16,
              isWide ? 32 : 96,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Expenses', style: t.headlineSmall),
                          const SizedBox(height: 4),
                          Text(_subtitleText(state), style: t.bodySmall),
                        ],
                      ),
                    ),
                    if (isWide)
                      FilledButton.icon(
                        onPressed: () => showExpenseFormDialog(context, ref),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Upload expense'),
                      ),
                  ],
                ),
                const SizedBox(height: 20),

                // Search & Filters bar
                _FiltersBar(
                  isWide: isWide,
                  searchController: _searchController,
                  state: state,
                  members: membersAsync.value ?? const [],
                  onSearchChanged: (v) =>
                      ref.read(expensesProvider.notifier).setSearch(v),
                  onMonthChanged: (m) =>
                      ref.read(expensesProvider.notifier).setMonth(m),
                  onStatusChanged: (s) =>
                      ref.read(expensesProvider.notifier).setStatus(s),
                  onMemberChanged: (id) =>
                      ref.read(expensesProvider.notifier).setMemberId(id),
                ),
                const SizedBox(height: 16),

                // Body states
                if (state.isLoading && state.items.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                if (state.isLoading && state.items.isEmpty)
                  _ExpensesSkeleton(isWide: isWide)
                else if (state.error != null && state.items.isEmpty)
                  StateFeedbackCard(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load expenses',
                    message: state.error!,
                    actionLabel: 'Retry',
                    isError: true,
                    onAction: () =>
                        ref.read(expensesProvider.notifier).refresh(),
                  )
                else if (state.items.isEmpty)
                  StateFeedbackCard(
                    icon: Icons.receipt_long_outlined,
                    title: state.filters.hasAnyFilter
                        ? 'No matching expenses'
                        : 'No expenses yet',
                    message: state.filters.hasAnyFilter
                        ? 'Try clearing or adjusting your search and filter selections.'
                        : 'Upload your first family expense to start tracking.',
                    actionLabel: state.filters.hasAnyFilter
                        ? 'Clear filters'
                        : 'Upload expense',
                    onAction: state.filters.hasAnyFilter
                        ? () {
                            _searchController.clear();
                            ref
                                .read(expensesProvider.notifier)
                                .clearAllFilters();
                          }
                        : () => showExpenseFormDialog(context, ref),
                  )
                else if (isWide) ...[
                  if (state.error != null) ...[
                    _InlineErrorBanner(
                      message: state.error!,
                      onRetry: () =>
                          ref.read(expensesProvider.notifier).refresh(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _ExpensesTable(
                    items: state.items,
                    total: state.total,
                    hasMore: state.hasMore,
                    isLoadingMore: state.isLoadingMore,
                    canClear: canClear,
                    onRowTap: (e) => showExpenseDetailDialog(context, ref, e),
                    onClearTap: (e) => showClearExpenseDialog(context, ref, e),
                    onLoadMore: () =>
                        ref.read(expensesProvider.notifier).loadMore(),
                  ),
                ] else ...[
                  if (state.error != null) ...[
                    _InlineErrorBanner(
                      message: state.error!,
                      onRetry: () =>
                          ref.read(expensesProvider.notifier).refresh(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _ExpensesCardList(
                    items: state.items,
                    total: state.total,
                    hasMore: state.hasMore,
                    isLoadingMore: state.isLoadingMore,
                    canClear: canClear,
                    onTap: (e) => showExpenseDetailDialog(context, ref, e),
                    onClearTap: (e) => showClearExpenseDialog(context, ref, e),
                    onLoadMore: () =>
                        ref.read(expensesProvider.notifier).loadMore(),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FiltersBar extends StatelessWidget {
  final bool isWide;
  final TextEditingController searchController;
  final ExpensesState state;
  final List<FamilyMember> members;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onMonthChanged;
  final ValueChanged<ExpenseStatus?> onStatusChanged;
  final ValueChanged<int?> onMemberChanged;

  const _FiltersBar({
    required this.isWide,
    required this.searchController,
    required this.state,
    required this.members,
    required this.onSearchChanged,
    required this.onMonthChanged,
    required this.onStatusChanged,
    required this.onMemberChanged,
  });

  @override
  Widget build(BuildContext context) {
    final months = <String>{
      ...state.availableMonths,
      if (state.filters.month != null && state.filters.month!.isNotEmpty)
        state.filters.month!,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    final searchField = TextField(
      controller: searchController,
      onChanged: onSearchChanged,
      decoration: const InputDecoration(
        hintText: 'Search by title or description',
        prefixIcon: Icon(Icons.search, size: 18, color: AppColors.muted),
      ),
    );

    final monthDropdown = DropdownButtonFormField<String?>(
      initialValue: state.filters.month,
      isExpanded: true,
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('All months', overflow: TextOverflow.ellipsis),
        ),
        for (final m in months)
          DropdownMenuItem<String?>(
            value: m,
            child: Text(formatMonthKey(m), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onMonthChanged,
    );

    final statusDropdown = DropdownButtonFormField<ExpenseStatus?>(
      initialValue: state.filters.status,
      isExpanded: true,
      items: const [
        DropdownMenuItem<ExpenseStatus?>(
          value: null,
          child: Text('All statuses'),
        ),
        DropdownMenuItem<ExpenseStatus?>(
          value: ExpenseStatus.pending,
          child: Text('Pending'),
        ),
        DropdownMenuItem<ExpenseStatus?>(
          value: ExpenseStatus.partial,
          child: Text('Partial'),
        ),
        DropdownMenuItem<ExpenseStatus?>(
          value: ExpenseStatus.cleared,
          child: Text('Cleared'),
        ),
      ],
      onChanged: onStatusChanged,
    );

    final memberDropdown = DropdownButtonFormField<int?>(
      initialValue: state.filters.memberId,
      isExpanded: true,
      items: [
        const DropdownMenuItem<int?>(
          value: null,
          child: Text('All members', overflow: TextOverflow.ellipsis),
        ),
        for (final m in members)
          DropdownMenuItem<int?>(
            value: m.id,
            child: Text(
              '${m.roleLabel} (${m.name})',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onMemberChanged,
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(flex: 5, child: searchField),
          const SizedBox(width: 12),
          SizedBox(width: 170, child: monthDropdown),
          const SizedBox(width: 12),
          SizedBox(width: 150, child: statusDropdown),
          const SizedBox(width: 12),
          SizedBox(width: 170, child: memberDropdown),
        ],
      );
    }

    return Column(
      children: [
        searchField,
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: monthDropdown),
            const SizedBox(width: 10),
            Expanded(child: statusDropdown),
          ],
        ),
        const SizedBox(height: 10),
        memberDropdown,
      ],
    );
  }
}

class _ExpensesTable extends StatelessWidget {
  final List<Expense> items;
  final int total;
  final bool hasMore;
  final bool isLoadingMore;
  final bool canClear;
  final ValueChanged<Expense> onRowTap;
  final ValueChanged<Expense> onClearTap;
  final VoidCallback onLoadMore;

  const _ExpensesTable({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.isLoadingMore,
    required this.canClear,
    required this.onRowTap,
    required this.onClearTap,
    required this.onLoadMore,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          // Header row
          Container(
            color: AppColors.tableHeader,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Expanded(flex: 22, child: Text('TITLE', style: t.labelMedium)),
                Expanded(
                    flex: 32, child: Text('DESCRIPTION', style: t.labelMedium)),
                Expanded(
                  flex: 14,
                  child: Text(
                    'AMOUNT',
                    style: t.labelMedium,
                    textAlign: TextAlign.right,
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                    flex: 14, child: Text('UPLOADED BY', style: t.labelMedium)),
                Expanded(flex: 11, child: Text('DATE', style: t.labelMedium)),
                Expanded(flex: 13, child: Text('STATUS', style: t.labelMedium)),
                const SizedBox(width: 82),
              ],
            ),
          ),
          const Divider(height: 1),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _ExpenseTableRow(
              expense: items[i],
              canClear: canClear,
              onTap: () => onRowTap(items[i]),
              onClear: () => onClearTap(items[i]),
            ),
          ],
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Text(
                  'Showing ${items.length} of $total expenses',
                  style: t.bodySmall,
                ),
                const Spacer(),
                if (hasMore)
                  OutlinedButton(
                    onPressed: isLoadingMore ? null : onLoadMore,
                    child: isLoadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Load more'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseTableRow extends StatelessWidget {
  final Expense expense;
  final bool canClear;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _ExpenseTableRow({
    required this.expense,
    required this.canClear,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final showClear = canClear && expense.status != ExpenseStatus.cleared;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Expanded(
              flex: 22,
              child: Text(
                expense.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 32,
              child: Text(
                expense.description.isEmpty ? '—' : expense.description,
                style: t.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    rupees(expense.amount),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  if (expense.status == ExpenseStatus.partial)
                    Text(
                      '${rupees(expense.remaining)} left',
                      style: t.labelSmall,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              flex: 14,
              child: Text(
                expense.uploadedBy,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 11,
              child: Text(
                formatShortDate(expense.date),
                style: t.bodySmall,
              ),
            ),
            Expanded(
              flex: 13,
              child: Align(
                alignment: Alignment.centerLeft,
                child: StatusChip.fromExpenseStatus(expense.status),
              ),
            ),
            SizedBox(
              width: 82,
              child: showClear
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize:
                              const Size(68, AppConstants.minTapTarget),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          side: const BorderSide(color: AppColors.border),
                          foregroundColor: AppColors.ink,
                        ),
                        onPressed: onClear,
                        child: const Text('Clear'),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpensesCardList extends StatelessWidget {
  final List<Expense> items;
  final int total;
  final bool hasMore;
  final bool isLoadingMore;
  final bool canClear;
  final ValueChanged<Expense> onTap;
  final ValueChanged<Expense> onClearTap;
  final VoidCallback onLoadMore;

  const _ExpensesCardList({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.isLoadingMore,
    required this.canClear,
    required this.onTap,
    required this.onClearTap,
    required this.onLoadMore,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          ExpenseCard(
            expense: items[i],
            onTap: () => onTap(items[i]),
            showClearButton:
                canClear && items[i].status != ExpenseStatus.cleared,
            onClear: () => onClearTap(items[i]),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Text('Showing ${items.length} of $total expenses', style: t.bodySmall),
            const Spacer(),
            if (hasMore)
              OutlinedButton(
                onPressed: isLoadingMore ? null : onLoadMore,
                child: isLoadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Load more'),
              ),
          ],
        ),
      ],
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _InlineErrorBanner({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppConstants.controlRadius),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.danger,
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _ExpensesSkeleton extends StatelessWidget {
  final bool isWide;
  const _ExpensesSkeleton({required this.isWide});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < (isWide ? 6 : 4); i++) ...[
            if (i > 0) const SizedBox(height: 16),
            const SkeletonBox(height: 22),
          ],
        ],
      ),
    );
  }
}
