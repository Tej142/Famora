import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/dashboard_data.dart';
import '../../widgets/animated_amount.dart';

/// Monthly overview card matching `screens/Home.png`:
/// - Current month card uses green border + tinted surface + soft shadow + "Current" pill
/// - 140px donut chart (stroke 16) with percentage cleared in center
/// - Legend (Cleared, Remaining, Pending) and Waiting/Last-cleared list
class MonthCard extends StatelessWidget {
  final DashboardMonth month;
  final VoidCallback onViewAll;

  const MonthCard({
    super.key,
    required this.month,
    required this.onViewAll,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final isCurrent = month.isCurrent;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isCurrent ? AppColors.currentCardBg : AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(
          color: isCurrent ? AppColors.currentCardBorder : AppColors.border,
          width: isCurrent ? 1.5 : 1,
        ),
        boxShadow: isCurrent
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
        children: [
          // Header: Month title with thin dark-green underline + Current pill + View all ->
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IntrinsicWidth(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(month.label, style: t.titleLarge),
                          const SizedBox(height: 3),
                          Container(
                            height: 2,
                            color: AppColors.greenDark,
                          ),
                        ],
                      ),
                    ),
                    if (isCurrent)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.green,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Current',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: 'View all expenses for ${month.label}',
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onViewAll,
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
          const SizedBox(height: 4),
          Text(
            '${rupees(month.clearedAmount)} of ${rupees(month.totalAmount)} cleared',
            style: t.bodySmall,
          ),
          const SizedBox(height: 20),

          // Donut + Legend
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 140,
                height: 140,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        startDegreeOffset: -90,
                        sectionsSpace: 0,
                        centerSpaceRadius: 54,
                        sections: _buildSections(),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${month.percentCleared}%',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const Text(
                          'cleared',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendRow(
                      color: AppColors.donutCleared,
                      label: 'Cleared',
                      amount: month.clearedAmount,
                    ),
                    const SizedBox(height: 10),
                    _LegendRow(
                      color: AppColors.donutRemaining,
                      label: 'Remaining',
                      amount: month.remainingAmount,
                    ),
                    const SizedBox(height: 10),
                    _LegendRow(
                      color: AppColors.donutPending,
                      label: 'Pending',
                      amount: month.pendingAmount,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Earned / Paid / Left now strip
          _EarningsStrip(
            earned: month.earned,
            paid: month.paid,
            leftNow: month.leftNow,
            isCurrent: isCurrent,
          ),
          const SizedBox(height: 18),

          // Bottom list: WAITING TO BE CLEARED or LAST CLEARED
          if (month.waitingItems.isNotEmpty) ...[
            Text(
              'WAITING TO BE CLEARED',
              style: t.labelMedium,
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            for (var i = 0; i < month.waitingItems.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${month.waitingItems[i].title} · ${rupees(month.waitingItems[i].remainingAmount)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Uploaded by ${month.waitingItems[i].uploadedByRole} · ${formatShortDate(month.waitingItems[i].createdAt)}',
                      style: t.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ] else if (month.lastClearedItems.isNotEmpty) ...[
            Text(
              'LAST CLEARED',
              style: t.labelMedium,
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            for (var i = 0; i < month.lastClearedItems.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${month.lastClearedItems[i].title} · ${rupees(month.lastClearedItems[i].amount)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Cleared by ${month.lastClearedItems[i].clearedByRole} · ${formatShortDate(month.lastClearedItems[i].clearedAt)}',
                      style: t.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ] else ...[
            Text(
              'NO EXPENSES YET',
              style: t.labelMedium,
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No expenses uploaded this month.',
                style: t.bodySmall,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<PieChartSectionData> _buildSections() {
    if (month.totalAmount <= 0) {
      return [
        PieChartSectionData(
          color: AppColors.donutTrack,
          value: 1,
          radius: 16,
          showTitle: false,
        ),
      ];
    }

    final sections = <PieChartSectionData>[];
    if (month.clearedAmount > 0) {
      sections.add(
        PieChartSectionData(
          color: AppColors.donutCleared,
          value: month.clearedAmount.toDouble(),
          radius: 16,
          showTitle: false,
        ),
      );
    }
    if (month.remainingAmount > 0) {
      sections.add(
        PieChartSectionData(
          color: AppColors.donutRemaining,
          value: month.remainingAmount.toDouble(),
          radius: 16,
          showTitle: false,
        ),
      );
    }
    if (month.pendingAmount > 0) {
      sections.add(
        PieChartSectionData(
          color: AppColors.donutPending,
          value: month.pendingAmount.toDouble(),
          radius: 16,
          showTitle: false,
        ),
      );
    }
    if (sections.isEmpty) {
      sections.add(
        PieChartSectionData(
          color: AppColors.donutTrack,
          value: 1,
          radius: 16,
          showTitle: false,
        ),
      );
    }
    return sections;
  }
}

class _LegendRow extends StatelessWidget {
  final Color color;
  final String label;
  final int amount;

  const _LegendRow({
    required this.color,
    required this.label,
    required this.amount,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          rupees(amount),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}

class _EarningsStrip extends StatelessWidget {
  final int earned;
  final int paid;
  final int leftNow;
  final bool isCurrent;

  const _EarningsStrip({
    required this.earned,
    required this.paid,
    required this.leftNow,
    required this.isCurrent,
  });

  @override
  Widget build(BuildContext context) {
    final pillBg = isCurrent ? AppColors.surface : AppColors.background;
    final items = [
      (
        label: 'Earned',
        value: earned,
        color: AppColors.chipClearedText,
      ),
      (
        label: 'Paid',
        value: paid,
        color: AppColors.ink,
      ),
      (
        label: 'Left now',
        value: leftNow,
        color: leftNow < 0 ? AppColors.danger : AppColors.ink,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(AppConstants.controlRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    items[i].label,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  AnimatedAmount(
                    value: items[i].value,
                    formatter: rupees,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: items[i].color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
