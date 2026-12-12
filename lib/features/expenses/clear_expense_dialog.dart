import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../models/api_exception.dart';
import '../../models/expense.dart';
import '../activity/activity_controller.dart';
import '../home/home_controller.dart';
import 'expenses_controller.dart';

Future<bool?> showClearExpenseDialog(
  BuildContext context,
  WidgetRef ref,
  Expense expense,
) {
  final isWide =
      MediaQuery.sizeOf(context).width >= AppConstants.wideBreakpoint;
  if (isWide) {
    return AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (_) => ClearExpenseDialog(expense: expense),
    );
  }
  return AppTransitions.showAppBottomSheet<bool>(
    context: context,
    builder: (_) => ClearExpenseDialog(expense: expense, asBottomSheet: true),
  );
}

class ClearExpenseDialog extends ConsumerStatefulWidget {
  final Expense expense;
  final bool asBottomSheet;
  const ClearExpenseDialog({
    super.key,
    required this.expense,
    this.asBottomSheet = false,
  });

  @override
  ConsumerState<ClearExpenseDialog> createState() => _ClearExpenseDialogState();
}

class _ClearExpenseDialogState extends ConsumerState<ClearExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  final _noteController = TextEditingController();
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.expense.remaining.toString(),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = int.parse(_amountController.text.trim());

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await ref.read(expensesRepositoryProvider).clearExpense(
            expenseId: widget.expense.id,
            amount: amount,
            note: _noteController.text,
          );
      ref.invalidate(dashboardProvider);
      ref.invalidate(activityProvider);
      await ref.read(expensesProvider.notifier).refresh();

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Cleared ${rupees(amount)} on "${widget.expense.title}".',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final exp = widget.expense;

    final content = SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Clear expense', style: t.titleLarge),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close, color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius:
                        BorderRadius.circular(AppConstants.controlRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(exp.title, style: t.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Uploaded by ${exp.uploadedBy} · Total ${rupees(exp.amount)} · ${rupees(exp.remaining)} remaining',
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.08),
                      borderRadius:
                          BorderRadius.circular(AppConstants.controlRadius),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Text('Amount to clear (₹)', style: t.titleMedium),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    prefixText: '₹ ',
                    helperText:
                        'Enter between ₹1 and ${rupees(exp.remaining)} (partial or full).',
                  ),
                  validator: (val) {
                    final n = int.tryParse((val ?? '').trim());
                    if (n == null || n < 1 || n > exp.remaining) {
                      return 'Amount must be between ₹1 and ${rupees(exp.remaining)}.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Text('Note (optional)', style: t.titleMedium),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _noteController,
                  maxLength: 200,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Paid via UPI',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _isSaving ? null : _submit,
                      child: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Confirm clearing'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

    if (widget.asBottomSheet) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: content,
        ),
      );
    }

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: content,
      ),
    );
  }
}
