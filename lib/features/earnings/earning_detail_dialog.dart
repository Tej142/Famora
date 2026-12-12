import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../models/earning.dart';
import '../../widgets/status_chip.dart';
import '../auth/auth_controller.dart';
import 'earning_form_dialog.dart';

Future<void> showEarningDetailDialog(
  BuildContext context,
  WidgetRef ref,
  Earning earning,
) {
  final isWide =
      MediaQuery.sizeOf(context).width >= AppConstants.wideBreakpoint;
  if (isWide) {
    return AppTransitions.showAppDialog<void>(
      context: context,
      builder: (_) => EarningDetailDialog(earning: earning),
    );
  }
  return AppTransitions.showAppBottomSheet<void>(
    context: context,
    builder: (_) => EarningDetailDialog(earning: earning, asBottomSheet: true),
  );
}

class EarningDetailDialog extends ConsumerWidget {
  final Earning earning;
  final bool asBottomSheet;

  const EarningDetailDialog({
    super.key,
    required this.earning,
    this.asBottomSheet = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final user = ref.watch(authProvider).user;
    final canManage = user != null &&
        !earning.isVoided &&
        (earning.addedByUserId == user.id || user.isFamilyHead);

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
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    earning.type == EarningType.monthly
                        ? StatusChip.monthly()
                        : StatusChip.oneTime(),
                    if (earning.isVoided) StatusChip.voided(),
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
          Text(earning.source, style: t.titleLarge),
          const SizedBox(height: 6),
          Text(
            plusRupees(earning.amount),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: earning.isVoided
                  ? AppColors.muted
                  : AppColors.chipClearedText,
              decoration:
                  earning.isVoided ? TextDecoration.lineThrough : null,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 14),
          _DetailRow(
            label: 'Earned by',
            value: earning.earnedByName.isNotEmpty
                ? '${earning.earnedByRole} (${earning.earnedByName})'
                : earning.earnedByRole,
          ),
          const SizedBox(height: 8),
          _DetailRow(
            label: 'Added by',
            value: earning.addedByName.isNotEmpty
                ? '${earning.addedByRole} (${earning.addedByName})'
                : earning.addedByRole,
          ),
          const SizedBox(height: 8),
          _DetailRow(
            label: 'Date received',
            value: formatFullDate(earning.receivedOn),
          ),
          if (earning.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            _DetailRow(label: 'Note', value: earning.note),
          ],
          if (earning.isVoided &&
              earning.voidReason != null &&
              earning.voidReason!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppConstants.controlRadius),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                'Void reason: ${earning.voidReason}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.danger,
                ),
              ),
            ),
          ],
          if (canManage) ...[
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: BorderSide(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    showVoidEarningDialog(context, ref, earning);
                  },
                  icon: const Icon(Icons.block_outlined, size: 16),
                  label: const Text('Void'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    showEarningFormDialog(context, ref, existing: earning);
                  },
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    if (asBottomSheet) return SafeArea(child: content);
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: content,
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}
