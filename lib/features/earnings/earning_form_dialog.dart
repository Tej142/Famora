import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../models/api_exception.dart';
import '../../models/earning.dart';
import '../../models/family_member.dart';
import '../activity/activity_controller.dart';
import '../auth/auth_controller.dart';
import '../expenses/expenses_controller.dart';
import '../home/home_controller.dart';
import 'earnings_controller.dart';

Future<bool?> showEarningFormDialog(
  BuildContext context,
  WidgetRef ref, {
  Earning? existing,
}) {
  final isWide =
      MediaQuery.sizeOf(context).width >= AppConstants.wideBreakpoint;
  if (isWide) {
    return AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (_) => EarningFormDialog(existing: existing),
    );
  }
  return AppTransitions.showAppBottomSheet<bool>(
    context: context,
    builder: (_) => EarningFormDialog(existing: existing, asBottomSheet: true),
  );
}

Future<bool?> showVoidEarningDialog(
  BuildContext context,
  WidgetRef ref,
  Earning earning,
) {
  final isWide =
      MediaQuery.sizeOf(context).width >= AppConstants.wideBreakpoint;
  if (isWide) {
    return AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (_) => VoidEarningDialog(earning: earning),
    );
  }
  return AppTransitions.showAppBottomSheet<bool>(
    context: context,
    builder: (_) => VoidEarningDialog(earning: earning, asBottomSheet: true),
  );
}

class EarningFormDialog extends ConsumerStatefulWidget {
  final Earning? existing;
  final bool asBottomSheet;

  const EarningFormDialog({
    super.key,
    this.existing,
    this.asBottomSheet = false,
  });

  @override
  ConsumerState<EarningFormDialog> createState() => _EarningFormDialogState();
}

class _EarningFormDialogState extends ConsumerState<EarningFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _source;
  late TextEditingController _amountController;
  late TextEditingController _noteController;
  late DateTime _receivedOn;
  late EarningType _type;
  int? _earnedByUserId;

  bool _isSaving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final currentUser = ref.read(authProvider).user;
    _source = e?.source ?? earningSources.first;
    _amountController = TextEditingController(
      text: e != null ? e.amount.toString() : '',
    );
    _noteController = TextEditingController(text: e?.note ?? '');
    final now = DateTime.now();
    _receivedOn = e?.receivedOn ?? DateTime(now.year, now.month, now.day);
    _type = e?.type ?? EarningType.oneTime;
    _earnedByUserId = e?.earnedByUserId ?? currentUser?.id;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _receivedOn.isAfter(today) ? today : _receivedOn,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
    );
    if (picked != null && mounted) {
      setState(() => _receivedOn = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = int.parse(_amountController.text.trim());

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final repo = ref.read(earningsRepositoryProvider);
      if (_isEdit) {
        await repo.updateEarning(
          earningId: widget.existing!.id,
          source: _source,
          note: _noteController.text,
          amount: amount,
          receivedOn: _receivedOn,
          type: _type,
          earnedByUserId: _earnedByUserId,
        );
      } else {
        await repo.createEarning(
          source: _source,
          note: _noteController.text,
          amount: amount,
          receivedOn: _receivedOn,
          type: _type,
          earnedByUserId: _earnedByUserId,
        );
      }

      ref.invalidate(dashboardProvider);
      ref.invalidate(activityProvider);
      await ref.read(earningsProvider.notifier).refresh();

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEdit ? 'Earning updated.' : 'Earning added.'),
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
    final currentUser = ref.watch(authProvider).user;
    final isHead = currentUser?.isFamilyHead ?? false;
    final members = ref.watch(familyMembersFilterProvider).value ?? const [];

    final memberItems = <FamilyMember>[
      ...members,
      if (currentUser != null && members.every((m) => m.id != currentUser.id))
        FamilyMember(
          id: currentUser.id,
          name: currentUser.name,
          email: currentUser.email,
          roleLabel: currentUser.roleLabel,
          accessLevel: currentUser.accessLevel,
          canClear: currentUser.canClear,
          status: currentUser.status,
          createdAt: currentUser.createdAt,
          joinedAt: currentUser.joinedAt,
        ),
    ];

    final selectedMemberId = memberItems.any((m) => m.id == _earnedByUserId)
        ? _earnedByUserId
        : (memberItems.isNotEmpty ? memberItems.first.id : null);

    final body = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        widget.asBottomSheet
            ? MediaQuery.viewInsetsOf(context).bottom + 24
            : 24,
      ),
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
                    _isEdit ? 'Edit earning' : 'Add earning',
                    style: t.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: AppColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppConstants.controlRadius),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.3),
                  ),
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
              const SizedBox(height: 14),
            ],
            Text('Source', style: t.titleMedium),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _source,
              isExpanded: true,
              items: [
                for (final s in earningSources)
                  DropdownMenuItem<String>(value: s, child: Text(s)),
              ],
              onChanged: _isSaving
                  ? null
                  : (v) {
                      if (v != null) setState(() => _source = v);
                    },
            ),
            const SizedBox(height: 14),
            Text('Amount (₹)', style: t.titleMedium),
            const SizedBox(height: 6),
            TextFormField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                hintText: '45000',
                prefixText: '₹ ',
              ),
              validator: (v) {
                final raw = (v ?? '').trim();
                final parsed = int.tryParse(raw);
                if (parsed == null || parsed <= 0) {
                  return 'Enter a whole rupee amount greater than 0.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            Text('Date received', style: t.titleMedium),
            const SizedBox(height: 6),
            Semantics(
              button: true,
              label: 'Select received date',
              child: InkWell(
                borderRadius: BorderRadius.circular(AppConstants.controlRadius),
                onTap: _isSaving ? null : _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    suffixIcon: Icon(
                      Icons.calendar_today_outlined,
                      size: 18,
                      color: AppColors.muted,
                    ),
                  ),
                  child: Text(
                    formatFullDate(_receivedOn),
                    style: const TextStyle(fontSize: 14, color: AppColors.ink),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('Who earned it', style: t.titleMedium),
            const SizedBox(height: 6),
            if (isHead && memberItems.isNotEmpty)
              DropdownButtonFormField<int>(
                initialValue: selectedMemberId,
                isExpanded: true,
                items: [
                  for (final m in memberItems)
                    DropdownMenuItem<int>(
                      value: m.id,
                      child: Text(
                        '${m.roleLabel} (${m.name})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _isSaving
                    ? null
                    : (v) => setState(() => _earnedByUserId = v),
              )
            else
              InputDecorator(
                decoration: const InputDecoration(),
                child: Text(
                  currentUser != null
                      ? '${currentUser.roleLabel} (${currentUser.name})'
                      : 'Me',
                  style: const TextStyle(fontSize: 14, color: AppColors.muted),
                ),
              ),
            const SizedBox(height: 14),
            Text('Type', style: t.titleMedium),
            const SizedBox(height: 6),
            _EarningTypeToggle(
              value: _type,
              enabled: !_isSaving,
              onChanged: (next) => setState(() => _type = next),
            ),
            const SizedBox(height: 14),
            Text('Note (optional)', style: t.titleMedium),
            const SizedBox(height: 6),
            TextFormField(
              controller: _noteController,
              maxLength: AppConstants.maxDescriptionLength,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'e.g. December salary',
              ),
              validator: (v) {
                if ((v ?? '').trim().length >
                    AppConstants.maxDescriptionLength) {
                  return 'Maximum 100 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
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
                      : Text(_isEdit ? 'Save changes' : 'Add earning'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (widget.asBottomSheet) return SafeArea(child: body);
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: body,
      ),
    );
  }
}

class _EarningTypeToggle extends StatelessWidget {
  final EarningType value;
  final bool enabled;
  final ValueChanged<EarningType> onChanged;

  const _EarningTypeToggle({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final type in EarningType.values) ...[
          if (type != EarningType.values.first) const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              button: true,
              selected: value == type,
              label: '${type.label} earning type',
              child: InkWell(
                borderRadius: BorderRadius.circular(AppConstants.controlRadius),
                onTap: enabled ? () => onChanged(type) : null,
                child: AnimatedContainer(
                  duration: AppMotion.effectiveDuration(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  constraints: const BoxConstraints(
                    minHeight: AppConstants.minTapTarget,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: value == type
                        ? AppColors.chipClearedBg
                        : AppColors.surface,
                    borderRadius:
                        BorderRadius.circular(AppConstants.controlRadius),
                    border: Border.all(
                      color: value == type
                          ? AppColors.green
                          : AppColors.border,
                      width: value == type ? 1.5 : 1,
                    ),
                  ),
                  child: Text(
                    type.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: value == type
                          ? AppColors.chipClearedText
                          : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class VoidEarningDialog extends ConsumerStatefulWidget {
  final Earning earning;
  final bool asBottomSheet;

  const VoidEarningDialog({
    super.key,
    required this.earning,
    this.asBottomSheet = false,
  });

  @override
  ConsumerState<VoidEarningDialog> createState() => _VoidEarningDialogState();
}

class _VoidEarningDialogState extends ConsumerState<VoidEarningDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await ref.read(earningsRepositoryProvider).voidEarning(
            earningId: widget.earning.id,
            reason: _reasonController.text,
          );
      ref.invalidate(dashboardProvider);
      ref.invalidate(activityProvider);
      await ref.read(earningsProvider.notifier).refresh();

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Earning voided.')),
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
    final body = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        widget.asBottomSheet
            ? MediaQuery.viewInsetsOf(context).bottom + 24
            : 24,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Void earning?', style: t.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Voiding "${widget.earning.source}" (${rupees(widget.earning.amount)}) excludes it from totals while keeping it visible in the audit log.',
              style: t.bodySmall,
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text('Reason', style: t.titleMedium),
            const SizedBox(height: 6),
            TextFormField(
              controller: _reasonController,
              maxLength: 200,
              maxLines: 2,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'e.g. Entered twice by mistake',
              ),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) {
                  return 'Enter a reason for voiding this earning.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.danger,
                  ),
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
                      : const Text('Void earning'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (widget.asBottomSheet) return SafeArea(child: body);
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: body,
      ),
    );
  }
}
