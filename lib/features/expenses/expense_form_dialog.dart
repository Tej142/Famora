import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/motion.dart';
import '../../models/api_exception.dart';
import '../../models/expense.dart';
import '../activity/activity_controller.dart';
import '../home/home_controller.dart';
import 'expenses_controller.dart';

Future<bool?> showExpenseFormDialog(
  BuildContext context,
  WidgetRef ref, {
  Expense? existing,
}) {
  final isWide =
      MediaQuery.sizeOf(context).width >= AppConstants.wideBreakpoint;
  if (isWide) {
    return AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (_) => ExpenseFormDialog(existing: existing),
    );
  }
  return AppTransitions.showAppBottomSheet<bool>(
    context: context,
    builder: (_) => ExpenseFormDialog(existing: existing, asBottomSheet: true),
  );
}

class ExpenseFormDialog extends ConsumerStatefulWidget {
  final Expense? existing;
  final bool asBottomSheet;
  const ExpenseFormDialog({
    super.key,
    this.existing,
    this.asBottomSheet = false,
  });

  @override
  ConsumerState<ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends ConsumerState<ExpenseFormDialog> {
  static const _suggestedCategories = [
    'Groceries',
    'Utilities',
    'Education',
    'Health',
    'Transport',
    'Household',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _amountController;
  late final TextEditingController _categoryController;

  bool _isSaving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleController = TextEditingController(text: e?.title ?? '');
    _descriptionController = TextEditingController(text: e?.description ?? '');
    _amountController = TextEditingController(
      text: e != null ? e.amount.toString() : '',
    );
    _categoryController = TextEditingController(text: e?.category ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _amountController.dispose();
    _categoryController.dispose();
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
      final repo = ref.read(expensesRepositoryProvider);
      if (_isEdit) {
        await repo.updateExpense(
          expenseId: widget.existing!.id,
          title: _titleController.text,
          description: _descriptionController.text,
          amount: amount,
          category: _categoryController.text,
        );
      } else {
        await repo.createExpense(
          title: _titleController.text,
          description: _descriptionController.text,
          amount: amount,
          category: _categoryController.text,
        );
      }

      ref.invalidate(dashboardProvider);
      ref.invalidate(activityProvider);
      await ref.read(expensesProvider.notifier).refresh();

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEdit ? 'Expense updated.' : 'Expense uploaded.',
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
                      child: Text(
                        _isEdit ? 'Edit expense' : 'Upload expense',
                        style: t.titleLarge,
                      ),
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
                const SizedBox(height: 4),
                Text(
                  _isEdit
                      ? 'Changes are permanently recorded in Activity.'
                      : 'Expenses are recorded in whole rupees.',
                  style: t.bodySmall,
                ),
                const SizedBox(height: 20),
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
                Text('Title', style: t.titleMedium),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _titleController,
                  textInputAction: TextInputAction.next,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    hintText: 'e.g. School books',
                    counterText: '',
                  ),
                  validator: (val) {
                    if ((val ?? '').trim().isEmpty) {
                      return 'Enter a title.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Text('Short description', style: t.titleMedium),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descriptionController,
                  maxLength: AppConstants.maxDescriptionLength,
                  maxLines: 2,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'Up to 100 characters',
                  ),
                  validator: (val) {
                    if ((val ?? '').trim().length >
                        AppConstants.maxDescriptionLength) {
                      return 'Description must be 100 characters or fewer.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Text('Amount (₹)', style: t.titleMedium),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    hintText: '1200',
                    prefixText: '₹ ',
                  ),
                  validator: (val) {
                    final n = int.tryParse((val ?? '').trim());
                    if (n == null || n < 1) {
                      return 'Enter a whole rupee amount of at least ₹1.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Text('Category (optional)', style: t.titleMedium),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _categoryController,
                  maxLength: 50,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Education, Groceries',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _suggestedCategories
                      .map(
                        (cat) => ActionChip(
                          label: Text(
                            cat,
                            style: const TextStyle(fontSize: 12),
                          ),
                          backgroundColor: AppColors.background,
                          side: const BorderSide(color: AppColors.border),
                          onPressed: _isSaving
                              ? null
                              : () {
                                  _categoryController.text = cat;
                                },
                        ),
                      )
                      .toList(),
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
                          : Text(_isEdit ? 'Save changes' : 'Upload expense'),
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
        constraints: const BoxConstraints(maxWidth: 480),
        child: content,
      ),
    );
  }
}
