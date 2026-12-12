import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/router.dart';
import '../../models/activity_entry.dart';
import '../../models/dashboard_data.dart';
import '../../widgets/activity_dot.dart';
import '../../widgets/skeleton_box.dart';
import '../auth/auth_controller.dart';
import '../expenses/expense_form_dialog.dart';
import 'home_controller.dart';
import 'month_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    final current = ref.read(dashboardProvider);
    if (current.hasValue || current.hasError) {
      Future.microtask(() {
        if (!mounted) return;
        ref.invalidate(dashboardProvider);
        ref.read(authProvider.notifier).syncUserSilently();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashAsync = ref.watch(dashboardProvider);
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () => ref.refresh(dashboardProvider.future),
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Home', style: t.headlineSmall),
                          const SizedBox(height: 4),
                          Text(
                            'Money in, money out, and what is left each month',
                            style: t.bodySmall,
                          ),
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
                dashAsync.when(
                  skipLoadingOnRefresh: true,
                  skipLoadingOnReload: true,
                  loading: () => _HomeSkeleton(width: constraints.maxWidth),
                  error: (err, _) => StateFeedbackCard(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load overview',
                    message: err.toString(),
                    actionLabel: 'Retry',
                    isError: true,
                    onAction: () => ref.invalidate(dashboardProvider),
                  ),
                  data: (data) => _HomeContent(data: data),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HomeContent extends StatelessWidget {
  final DashboardData data;
  const _HomeContent({required this.data});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (data.months.isEmpty)
          const StateFeedbackCard(
            icon: Icons.receipt_long_outlined,
            title: 'No expenses yet',
            message: 'Upload your first family expense to see monthly charts here.',
          )
        else
          _MonthGrid(months: data.months),
        const SizedBox(height: 24),
        _RecentActivityCard(entries: data.recentActivity),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  final List<DashboardMonth> months;
  const _MonthGrid({required this.months});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 16.0;
        final cols = math.max(
          1,
          ((constraints.maxWidth + spacing) / (320 + spacing)).floor(),
        );
        final rows = <Widget>[];
        for (var i = 0; i < months.length; i += cols) {
          final slice = months.sublist(i, math.min(i + cols, months.length));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < cols; j++) ...[
                    if (j > 0) const SizedBox(width: spacing),
                    Expanded(
                      child: j < slice.length
                          ? MonthCard(
                              month: slice[j],
                              onViewAll: () => context.go(
                                '${AppRoutes.expenses}?month=${slice[j].month}',
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
          if (i + cols < months.length) {
            rows.add(const SizedBox(height: spacing));
          }
        }
        return Column(children: rows);
      },
    );
  }
}

class _RecentActivityCard extends StatelessWidget {
  final List<ActivityEntry> entries;
  const _RecentActivityCard({required this.entries});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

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
            children: [
              Expanded(child: Text('Family activity', style: t.titleLarge)),
              Semantics(
                button: true,
                label: 'View all family activity',
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => context.go(AppRoutes.activity),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    child: const Text(
                      'View all →',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.greenDark,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('No family activity yet.', style: t.bodySmall),
            )
          else
            for (var i = 0; i < entries.length; i++) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ActivityDot(action: entries[i].action),
                    const SizedBox(width: 12),
                    Expanded(child: ActivityInlineText(entry: entries[i])),
                    const SizedBox(width: 12),
                    Text(
                      formatShortDateTime(entries[i].createdAt),
                      style: t.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  final double width;
  const _HomeSkeleton({required this.width});

  @override
  Widget build(BuildContext context) {
    final cols = math.max(1, ((width + 16) / (320 + 16)).floor()).clamp(1, 3);
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < cols; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 150, height: 22),
                      SizedBox(height: 8),
                      SkeletonBox(width: 190, height: 14),
                      SizedBox(height: 20),
                      Row(
                        children: [
                          SkeletonBox(width: 136, height: 136, radius: 68),
                          SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              children: [
                                SkeletonBox(height: 16),
                                SizedBox(height: 10),
                                SkeletonBox(height: 16),
                                SizedBox(height: 10),
                                SkeletonBox(height: 16),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 160, height: 20),
              SizedBox(height: 16),
              SkeletonBox(height: 18),
              SizedBox(height: 12),
              SkeletonBox(height: 18),
              SizedBox(height: 12),
              SkeletonBox(height: 18),
            ],
          ),
        ),
      ],
    );
  }
}
