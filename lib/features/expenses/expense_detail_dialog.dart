import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../models/expense.dart';
import '../../widgets/status_chip.dart';
import '../auth/auth_controller.dart';
import 'clear_expense_dialog.dart';
import 'expense_form_dialog.dart';
import 'expenses_controller.dart';

Future<void> showExpenseDetailDialog(
  BuildContext context,
  WidgetRef ref,
  Expense expense,
) {
  final isWide =
      MediaQuery.sizeOf(context).width >= AppConstants.wideBreakpoint;
  if (isWide) {
    return AppTransitions.showAppDialog<void>(
      context: context,
      builder: (_) => ExpenseDetailDialog(initialExpense: expense),
    );
  }
  return AppTransitions.showAppBottomSheet<void>(
    context: context,
    builder: (_) => ExpenseDetailDialog(
      initialExpense: expense,
      asBottomSheet: true,
    ),
  );
}

class ExpenseDetailDialog extends ConsumerStatefulWidget {
  final Expense initialExpense;
  final bool asBottomSheet;
  const ExpenseDetailDialog({
    super.key,
    required this.initialExpense,
    this.asBottomSheet = false,
  });

  @override
  ConsumerState<ExpenseDetailDialog> createState() =>
      _ExpenseDetailDialogState();
}

class _ExpenseDetailDialogState extends ConsumerState<ExpenseDetailDialog> {
  Expense? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fetched = await ref
          .read(expensesRepositoryProvider)
          .fetchExpenseDetail(widget.initialExpense.id);
      if (mounted) {
        setState(() {
          _detail = fetched;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final exp = _detail ?? widget.initialExpense;
    final user = ref.watch(authProvider).user;

    final canEdit = user != null &&
        exp.uploadedById == user.id &&
        exp.clearedAmount == 0;
    final canClear = user != null &&
        user.canClear &&
        exp.status != ExpenseStatus.cleared;

    final content = SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusChip.fromExpenseStatus(exp.status),
                        const SizedBox(height: 10),
                        Text(exp.title, style: t.titleLarge),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                exp.description.isEmpty ? 'No description' : exp.description,
                style: t.bodyMedium,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius:
                      BorderRadius.circular(AppConstants.controlRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    _MetaRow('Total amount', rupees(exp.amount), bold: true),
                    const SizedBox(height: 6),
                    _MetaRow('Cleared', rupees(exp.clearedAmount)),
                    const SizedBox(height: 6),
                    _MetaRow('Remaining', rupees(exp.remaining)),
                    const SizedBox(height: 6),
                    _MetaRow(
                      'Uploaded by',
                      '${exp.uploadedByName.isNotEmpty ? '${exp.uploadedByName} · ' : ''}${exp.uploadedBy}',
                    ),
                    const SizedBox(height: 6),
                    _MetaRow('Uploaded on', formatShortDateTime(exp.date)),
                    if (exp.category != null && exp.category!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _MetaRow('Category', exp.category!),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('CLEARING HISTORY', style: t.labelMedium),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(),
                )
              else if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger, fontSize: 13),
                )
              else if (exp.clearings.isEmpty)
                Text('No clearings recorded yet.', style: t.bodySmall)
              else
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius:
                        BorderRadius.circular(AppConstants.controlRadius),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < exp.clearings.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${exp.clearings[i].clearedByRole} (${exp.clearings[i].clearedByName})',
                                      style: t.titleMedium,
                                    ),
                                    if (exp.clearings[i].note != null &&
                                        exp.clearings[i].note!.isNotEmpty)
                                      Text(
                                        exp.clearings[i].note!,
                                        style: t.bodySmall,
                                      ),
                                    Text(
                                      formatShortDateTime(
                                          exp.clearings[i].createdAt),
                                      style: t.labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                rupees(exp.clearings[i].amount),
                                style: t.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (canEdit || canClear) ...[
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (canEdit)
                      OutlinedButton(
                        onPressed: () async {
                          final nav = Navigator.of(context);
                          final updated = await showExpenseFormDialog(
                            context,
                            ref,
                            existing: exp,
                          );
                          if (updated == true && mounted) {
                            nav.pop();
                          }
                        },
                        child: const Text('Edit expense'),
                      ),
                    if (canEdit && canClear) const SizedBox(width: 12),
                    if (canClear)
                      FilledButton(
                        onPressed: () async {
                          final nav = Navigator.of(context);
                          final cleared = await showClearExpenseDialog(
                            context,
                            ref,
                            exp,
                          );
                          if (cleared == true && mounted) {
                            nav.pop();
                          }
                        },
                        child: const Text('Clear expense'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );

    if (widget.asBottomSheet) {
      return SafeArea(
        top: false,
        child: content,
      );
    }

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: content,
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _MetaRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}
