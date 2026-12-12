import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/motion.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/status_chip.dart';
import 'auth_controller.dart';

class WaitingApprovalScreen extends ConsumerWidget {
  const WaitingApprovalScreen({super.key});

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This removes your pending join request and signs you out. You can sign up again later with a family code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authProvider.notifier).deleteMyAccount();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: Column(
        children: [
          Container(
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.divider)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                BrandLogo(
                  height: 30,
                  iconOnly: MediaQuery.sizeOf(context).width <
                      AppConstants.wideBreakpoint,
                ),
                const Spacer(),
                TextButton(
                  onPressed: auth.isBusy
                      ? null
                      : () => ref.read(authProvider.notifier).signOut(),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius:
                          BorderRadius.circular(AppConstants.cardRadius),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusChip(
                          label: 'Pending approval',
                          backgroundColor: AppColors.chipPendingBg,
                          foregroundColor: AppColors.chipPendingText,
                        ),
                        const SizedBox(height: 16),
                        Text('Waiting for approval', style: t.headlineSmall),
                        const SizedBox(height: 8),
                        Text(
                          'Hi ${user?.name ?? 'there'}, your request to join '
                          '${user?.familyName ?? 'your family'} as ${user?.roleLabel ?? 'a member'} '
                          'has been sent to the Family Head.',
                          style: t.bodyMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'You will get access to expenses, activity, and members as soon as they approve your request.',
                          style: t.bodySmall,
                        ),
                        if (auth.errorMessage != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            auth.errorMessage!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.danger,
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: auth.isBusy
                                ? null
                                : () => ref
                                    .read(authProvider.notifier)
                                    .refreshMe(),
                            child: auth.isBusy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Check approval status'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: auth.isBusy
                                ? null
                                : () => ref
                                    .read(authProvider.notifier)
                                    .signOut(),
                            child: const Text('Sign out'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: TextButton(
                            onPressed: auth.isBusy
                                ? null
                                : () => _confirmDelete(context, ref),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.danger,
                            ),
                            child: const Text('Cancel request & delete account'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
