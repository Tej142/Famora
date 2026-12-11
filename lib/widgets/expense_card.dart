import 'package:material_ui/material_ui.dart';

import '../core/app_colors.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../models/expense.dart';
import 'status_chip.dart';

class ExpenseCard extends StatelessWidget {
  final Expense expense;
  final VoidCallback? onTap;
  final bool showClearButton;
  final VoidCallback? onClear;

  const ExpenseCard({
    super.key,
    required this.expense,
    this.onTap,
    this.showClearButton = false,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(expense.title, style: t.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      expense.description.isEmpty
                          ? 'No description'
                          : expense.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'by ${expense.uploadedBy} · ${formatShortDate(expense.date)}',
                      style: t.labelSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(rupees(expense.amount), style: t.titleMedium),
                  if (expense.status == ExpenseStatus.partial)
                    Text(
                      '${rupees(expense.remaining)} left',
                      style: t.labelSmall,
                    ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusChip.fromExpenseStatus(expense.status),
                      if (showClearButton && onClear != null) ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          height: AppConstants.minTapTarget,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize:
                                  const Size(0, AppConstants.minTapTarget),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              side: const BorderSide(color: AppColors.border),
                              foregroundColor: AppColors.ink,
                            ),
                            onPressed: onClear,
                            child: const Text('Clear'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
