import 'package:material_ui/material_ui.dart';
import '../core/app_colors.dart';
import '../models/expense.dart';

/// Pill-shaped badge displaying an expense status or activity/permission state.
class StatusChip extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const StatusChip({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  factory StatusChip.fromExpenseStatus(ExpenseStatus status, {Key? key}) {
    return switch (status) {
      ExpenseStatus.cleared => StatusChip(
          key: key,
          label: 'Cleared',
          backgroundColor: AppColors.chipClearedBg,
          foregroundColor: AppColors.chipClearedText,
        ),
      ExpenseStatus.partial => StatusChip(
          key: key,
          label: 'Partial',
          backgroundColor: AppColors.chipPartialBg,
          foregroundColor: AppColors.chipPartialText,
        ),
      ExpenseStatus.pending => StatusChip(
          key: key,
          label: 'Pending',
          backgroundColor: AppColors.chipPendingBg,
          foregroundColor: AppColors.chipPendingText,
        ),
    };
  }

  factory StatusChip.edited({Key? key, String label = 'Edited'}) => StatusChip(
        key: key,
        label: label,
        backgroundColor: AppColors.chipEditedBg,
        foregroundColor: AppColors.chipEditedText,
      );

  factory StatusChip.notAllowed({Key? key, String label = 'Not allowed'}) =>
      StatusChip(
        key: key,
        label: label,
        backgroundColor: AppColors.chipNotAllowedBg,
        foregroundColor: AppColors.chipNotAllowedText,
      );

  factory StatusChip.allowed({Key? key, String label = 'Allowed'}) =>
      StatusChip(
        key: key,
        label: label,
        backgroundColor: AppColors.chipClearedBg,
        foregroundColor: AppColors.chipClearedText,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: foregroundColor,
        ),
      ),
    );
  }
}
