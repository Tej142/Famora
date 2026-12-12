import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/earning.dart';
import '../../models/family_member.dart';
import '../../widgets/animated_amount.dart';
import '../../widgets/skeleton_box.dart';
import '../../widgets/status_chip.dart';
import '../auth/auth_controller.dart';
import '../expenses/expense_filter_logic.dart';
import '../expenses/expenses_controller.dart';
import 'earning_detail_dialog.dart';
import 'earning_form_dialog.dart';
import 'earnings_controller.dart';

class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});

  @override
  ConsumerState<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends ConsumerState<EarningsScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    final current = ref.read(earningsProvider);
    _searchController = TextEditingController(text: current.filters.search);
    final membersCurrent = ref.read(familyMembersFilterProvider);
    final shouldRefreshMembers =
        membersCurrent.hasValue || membersCurrent.hasError;
    if (current.hasFetchedOnce) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(earningsProvider.notifier).refresh();
        if (shouldRefreshMembers) ref.invalidate(familyMembersFilterProvider);
        ref.read(authProvider.notifier).syncUserSilently();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _subtitleText(EarningsState state) {
    final prefix =
        state.filters.month != null && state.filters.month!.isNotEmpty
            ? formatMonthKey(state.filters.month!)
            : 'All months';
    final count = state.listSummary.activeCount;
    final unit = count == 1 ? 'entry' : 'entries';
    return '$prefix · $count $unit · ${rupees(state.listSummary.earnedAmount)} earned · visible to the whole family';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(earningsProvider);
    final membersAsync = ref.watch(familyMembersFilterProvider);
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () => ref.read(earningsProvider.notifier).refresh(),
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
                          Text('Earnings', style: t.headlineSmall),
                          const SizedBox(height: 4),
                          Text(_subtitleText(state), style: t.bodySmall),
                        ],
                      ),
                    ),
                    if (isWide)
                      FilledButton.icon(
                        onPressed: () => showEarningFormDialog(context, ref),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add earning'),
                      ),
                  ],
                ),
                const SizedBox(height: 20),

                // 4 Summary Cards
                if (state.isLoading && !state.hasFetchedOnce)
                  _SummarySkeleton(isWide: isWide)
                else if (state.summary != null)
                  EarningsSummaryCards(
                    summary: state.summary!,
                    isWide: isWide,
                  ),
                const SizedBox(height: 20),

                // Filters bar
                _EarningsFiltersBar(
                  isWide: isWide,
                  searchController: _searchController,
                  state: state,
                  members: membersAsync.value ?? const [],
                  onSearchChanged: (v) =>
                      ref.read(earningsProvider.notifier).setSearch(v),
                  onMonthChanged: (m) =>
                      ref.read(earningsProvider.notifier).setMonth(m),
                  onSourceChanged: (s) =>
                      ref.read(earningsProvider.notifier).setSource(s),
                  onMemberChanged: (id) =>
                      ref.read(earningsProvider.notifier).setMemberId(id),
                ),
                const SizedBox(height: 16),

                if (state.isLoading && state.items.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),

                // Table / Cards / Empty / Error
                if (state.isLoading && !state.hasFetchedOnce)
                  _EarningsTableSkeleton(isWide: isWide)
                else if (state.error != null && state.items.isEmpty)
                  StateFeedbackCard(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load earnings',
                    message: state.error!,
                    actionLabel: 'Retry',
                    isError: true,
                    onAction: () =>
                        ref.read(earningsProvider.notifier).refresh(),
                  )
                else if (state.items.isEmpty)
                  StateFeedbackCard(
                    icon: Icons.account_balance_wallet_outlined,
                    title: state.filters.hasAnyFilter
                        ? 'No matching earnings'
                        : 'No earnings yet',
                    message: state.filters.hasAnyFilter
                        ? 'Try clearing or adjusting your search and filter selections.'
                        : 'Add your first family earning to track money in vs out.',
                    actionLabel: state.filters.hasAnyFilter
                        ? 'Clear filters'
                        : 'Add earning',
                    onAction: state.filters.hasAnyFilter
                        ? () {
                            _searchController.clear();
                            ref
                                .read(earningsProvider.notifier)
                                .clearAllFilters();
                          }
                        : () => showEarningFormDialog(context, ref),
                  )
                else if (isWide) ...[
                  if (state.error != null) ...[
                    _InlineErrorBanner(
                      message: state.error!,
                      onRetry: () =>
                          ref.read(earningsProvider.notifier).refresh(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _EarningsTable(
                    items: state.items,
                    total: state.total,
                    hasMore: state.hasMore,
                    isLoadingMore: state.isLoadingMore,
                    onRowTap: (e) => showEarningDetailDialog(context, ref, e),
                    onLoadMore: () =>
                        ref.read(earningsProvider.notifier).loadMore(),
                  ),
                ] else ...[
                  if (state.error != null) ...[
                    _InlineErrorBanner(
                      message: state.error!,
                      onRetry: () =>
                          ref.read(earningsProvider.notifier).refresh(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _EarningsCardList(
                    items: state.items,
                    total: state.total,
                    hasMore: state.hasMore,
                    isLoadingMore: state.isLoadingMore,
                    onTap: (e) => showEarningDetailDialog(context, ref, e),
                    onLoadMore: () =>
                        ref.read(earningsProvider.notifier).loadMore(),
                  ),
                ],

                if (state.summary != null &&
                    state.summary!.series.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  _EarnedVsPaidChartCard(
                    series: state.summary!.series,
                    isWide: isWide,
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

/// 4 summary cards matching `/screens/Earnings.png`:
/// Earned, Paid, Left now, and highlighted Free after bills.
class EarningsSummaryCards extends StatelessWidget {
  final EarningsSummaryData summary;
  final bool isWide;

  const EarningsSummaryCards({
    super.key,
    required this.summary,
    required this.isWide,
  });

  @override
  Widget build(BuildContext context) {
    final entryUnit = summary.entryCount == 1 ? 'entry' : 'entries';
    final cards = [
      _SummaryMetricCard(
        label: 'EARNED',
        amount: summary.earned,
        subtitle: '${summary.entryCount} $entryUnit this month',
      ),
      _SummaryMetricCard(
        label: 'PAID',
        amount: summary.paid,
        subtitle: 'Cleared expenses',
      ),
      _SummaryMetricCard(
        label: 'LEFT NOW',
        amount: summary.leftNow,
        subtitle: 'Earned minus paid',
        isDangerWhenNegative: true,
      ),
      _SummaryMetricCard(
        label: 'FREE AFTER BILLS',
        amount: summary.freeAfterBills,
        subtitle: 'Earned minus all uploaded bills',
        highlighted: true,
        isDangerWhenNegative: true,
      ),
    ];

    if (isWide) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: 14),
              Expanded(child: cards[i]),
            ],
          ],
        ),
      );
    }

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 10),
              Expanded(child: cards[1]),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: 10),
              Expanded(child: cards[3]),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  final String label;
  final int amount;
  final String subtitle;
  final bool highlighted;
  final bool isDangerWhenNegative;

  const _SummaryMetricCard({
    required this.label,
    required this.amount,
    required this.subtitle,
    this.highlighted = false,
    this.isDangerWhenNegative = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final isNegative = isDangerWhenNegative && amount < 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.currentCardBg : AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(
          color: highlighted ? AppColors.currentCardBorder : AppColors.border,
          width: highlighted ? 1.5 : 1,
        ),
        boxShadow: highlighted
            ? const [
                BoxShadow(
                  color: AppColors.currentCardShadow,
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: t.labelMedium),
          const SizedBox(height: 8),
          AnimatedAmount(
            value: amount,
            formatter: rupees,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: isNegative ? AppColors.danger : AppColors.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: t.bodySmall),
        ],
      ),
    );
  }
}

class _EarningsFiltersBar extends StatelessWidget {
  final bool isWide;
  final TextEditingController searchController;
  final EarningsState state;
  final List<FamilyMember> members;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onMonthChanged;
  final ValueChanged<String?> onSourceChanged;
  final ValueChanged<int?> onMemberChanged;

  const _EarningsFiltersBar({
    required this.isWide,
    required this.searchController,
    required this.state,
    required this.members,
    required this.onSearchChanged,
    required this.onMonthChanged,
    required this.onSourceChanged,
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
        hintText: 'Search by source or note',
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

    final sourceDropdown = DropdownButtonFormField<String?>(
      initialValue: state.filters.source,
      isExpanded: true,
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('All sources', overflow: TextOverflow.ellipsis),
        ),
        for (final s in earningSources)
          DropdownMenuItem<String?>(
            value: s,
            child: Text(s, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onSourceChanged,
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
          SizedBox(width: 150, child: sourceDropdown),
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
            Expanded(child: sourceDropdown),
          ],
        ),
        const SizedBox(height: 10),
        memberDropdown,
      ],
    );
  }
}

class _EarningsTable extends StatelessWidget {
  final List<Earning> items;
  final int total;
  final bool hasMore;
  final bool isLoadingMore;
  final ValueChanged<Earning> onRowTap;
  final VoidCallback onLoadMore;

  const _EarningsTable({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.isLoadingMore,
    required this.onRowTap,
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
          Container(
            color: AppColors.tableHeader,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Expanded(flex: 16, child: Text('SOURCE', style: t.labelMedium)),
                Expanded(flex: 34, child: Text('NOTE', style: t.labelMedium)),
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
                  flex: 14,
                  child: Text('EARNED BY', style: t.labelMedium),
                ),
                Expanded(flex: 10, child: Text('DATE', style: t.labelMedium)),
                Expanded(flex: 14, child: Text('TYPE', style: t.labelMedium)),
              ],
            ),
          ),
          const Divider(height: 1),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _EarningTableRow(
              earning: items[i],
              onTap: () => onRowTap(items[i]),
            ),
          ],
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Text(
                  'Showing ${items.length} of $total entries',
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

class _EarningTableRow extends StatelessWidget {
  final Earning earning;
  final VoidCallback onTap;

  const _EarningTableRow({
    required this.earning,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: '${earning.source} ${plusRupees(earning.amount)} earned by ${earning.earnedByRole}',
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Expanded(
                flex: 16,
                child: Text(
                  earning.source,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: earning.isVoided ? AppColors.muted : AppColors.ink,
                    decoration: earning.isVoided
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                flex: 34,
                child: Text(
                  earning.note.isEmpty ? '—' : earning.note,
                  style: t.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                flex: 14,
                child: Text(
                  plusRupees(earning.amount),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: earning.isVoided
                        ? AppColors.muted
                        : AppColors.chipClearedText,
                    decoration: earning.isVoided
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 14,
                child: Text(
                  earning.earnedByRole,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                flex: 10,
                child: Text(
                  formatShortDate(earning.receivedOn),
                  style: t.bodySmall,
                  maxLines: 1,
                ),
              ),
              Expanded(
                flex: 14,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      earning.type == EarningType.monthly
                          ? StatusChip.monthly()
                          : StatusChip.oneTime(),
                      if (earning.isVoided) StatusChip.voided(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EarningsCardList extends StatelessWidget {
  final List<Earning> items;
  final int total;
  final bool hasMore;
  final bool isLoadingMore;
  final ValueChanged<Earning> onTap;
  final VoidCallback onLoadMore;

  const _EarningsCardList({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.isLoadingMore,
    required this.onTap,
    required this.onLoadMore,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _EarningMobileCard(
            earning: items[i],
            onTap: () => onTap(items[i]),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Text('Showing ${items.length} of $total entries', style: t.bodySmall),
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

class _EarningMobileCard extends StatelessWidget {
  final Earning earning;
  final VoidCallback onTap;

  const _EarningMobileCard({required this.earning, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: '${earning.source} ${plusRupees(earning.amount)}',
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppConstants.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        earning.source,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: earning.isVoided
                              ? AppColors.muted
                              : AppColors.ink,
                          decoration: earning.isVoided
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    Text(
                      plusRupees(earning.amount),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: earning.isVoided
                            ? AppColors.muted
                            : AppColors.chipClearedText,
                        decoration: earning.isVoided
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ],
                ),
                if (earning.note.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    earning.note,
                    style: t.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${earning.earnedByRole} · ${formatShortDate(earning.receivedOn)}',
                        style: t.labelSmall,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        earning.type == EarningType.monthly
                            ? StatusChip.monthly()
                            : StatusChip.oneTime(),
                        if (earning.isVoided) StatusChip.voided(),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EarnedVsPaidChartCard extends StatelessWidget {
  final List<EarningChartPoint> series;
  final bool isWide;

  const _EarnedVsPaidChartCard({
    required this.series,
    required this.isWide,
  });

  double _computeMaxY() {
    var peak = 0;
    for (final p in series) {
      peak = math.max(peak, math.max(p.earned, p.paid));
    }
    if (peak <= 0) return 80000;
    // Round up to a clean 20k/40k/10k ceiling with 2 ticks
    final step = peak <= 20000
        ? 10000
        : peak <= 80000
            ? 40000
            : 50000;
    final ceilVal = ((peak + step - 1) ~/ step) * step;
    return math.max(ceilVal, step * 2).toDouble();
  }

  String _formatK(double value) {
    if (value == 0) return '0k';
    final k = value / 1000;
    return k == k.roundToDouble() ? '${k.toInt()}k' : '${k.toStringAsFixed(1)}k';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final maxY = _computeMaxY();
    final interval = maxY / 2;
    final barWidth = isWide ? 28.0 : 14.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Earned vs paid', style: t.titleLarge),
                    const SizedBox(height: 4),
                    Text('Last 6 months, in rupees', style: t.bodySmall),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  _LegendDot(color: AppColors.green, label: 'Earned'),
                  SizedBox(width: 16),
                  _LegendDot(color: AppColors.donutRemaining, label: 'Paid'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 210,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                minY: 0,
                alignment: BarChartAlignment.spaceAround,
                groupsSpace: isWide ? 28 : 12,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: interval,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.divider,
                    strokeWidth: 1,
                  ),
                ),
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.ink,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final point = series[group.x];
                      final kind = rodIndex == 0 ? 'Earned' : 'Paid';
                      return BarTooltipItem(
                        '${point.label} · $kind\n${rupees(rod.toY.round())}',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      interval: interval,
                      getTitlesWidget: (val, _) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          _formatK(val),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= series.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            series[idx].label,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < series.length; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 6,
                      barRods: [
                        BarChartRodData(
                          toY: series[i].earned.toDouble(),
                          color: AppColors.green,
                          width: barWidth,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                        BarChartRodData(
                          toY: series[i].paid.toDouble(),
                          color: AppColors.donutRemaining,
                          width: barWidth,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _InlineErrorBanner({required this.message, required this.onRetry});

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
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _SummarySkeleton extends StatelessWidget {
  final bool isWide;
  const _SummarySkeleton({required this.isWide});

  @override
  Widget build(BuildContext context) {
    if (isWide) {
      return const Row(
        children: [
          Expanded(child: SkeletonBox(height: 112)),
          SizedBox(width: 14),
          Expanded(child: SkeletonBox(height: 112)),
          SizedBox(width: 14),
          Expanded(child: SkeletonBox(height: 112)),
          SizedBox(width: 14),
          Expanded(child: SkeletonBox(height: 112)),
        ],
      );
    }
    return const Column(
      children: [
        Row(
          children: [
            Expanded(child: SkeletonBox(height: 104)),
            SizedBox(width: 10),
            Expanded(child: SkeletonBox(height: 104)),
          ],
        ),
        SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: SkeletonBox(height: 104)),
            SizedBox(width: 10),
            Expanded(child: SkeletonBox(height: 104)),
          ],
        ),
      ],
    );
  }
}

class _EarningsTableSkeleton extends StatelessWidget {
  final bool isWide;
  const _EarningsTableSkeleton({required this.isWide});

  @override
  Widget build(BuildContext context) {
    if (isWide) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: const Column(
          children: [
            SkeletonBox(height: 28),
            SizedBox(height: 16),
            SkeletonBox(height: 28),
            SizedBox(height: 16),
            SkeletonBox(height: 28),
            SizedBox(height: 16),
            SkeletonBox(height: 28),
          ],
        ),
      );
    }
    return const Column(
      children: [
        SkeletonBox(height: 92),
        SizedBox(height: 10),
        SkeletonBox(height: 92),
        SizedBox(height: 10),
        SkeletonBox(height: 92),
      ],
    );
  }
}
