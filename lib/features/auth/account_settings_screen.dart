import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/router.dart';
import '../../models/app_user.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/status_chip.dart';
import '../activity/activity_controller.dart';
import '../expenses/expenses_controller.dart';
import '../home/home_controller.dart';
import '../members/members_controller.dart';
import 'auth_controller.dart';

class AccountSettingsScreen extends ConsumerStatefulWidget {
  const AccountSettingsScreen({super.key});

  @override
  ConsumerState<AccountSettingsScreen> createState() =>
      _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends ConsumerState<AccountSettingsScreen> {
  final _profileFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? _selectedRole;
  int? _syncedUserId;
  bool _savingProfile = false;
  bool _savingPassword = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _syncFromUser(AppUser user) {
    if (_syncedUserId != user.id) {
      _syncedUserId = user.id;
      _nameController.text = user.name;
      _selectedRole = AppConstants.familyRoles.contains(user.roleLabel)
          ? user.roleLabel
          : AppConstants.familyRoles.first;
    }
  }

  Future<void> _saveProfile(AppUser user) async {
    if (!_profileFormKey.currentState!.validate()) return;
    setState(() => _savingProfile = true);

    final ok = await ref.read(authProvider.notifier).updateProfile(
          name: _nameController.text,
          role: user.isSuperAdmin ? null : _selectedRole,
        );

    if (!mounted) return;
    setState(() => _savingProfile = false);

    if (ok) {
      if (!user.isSuperAdmin) {
        ref.invalidate(membersOverviewProvider);
        ref.invalidate(familyMembersFilterProvider);
        ref.invalidate(expensesProvider);
        ref.invalidate(dashboardProvider);
        ref.invalidate(activityProvider);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
    } else {
      final err = ref.read(authProvider).errorMessage ?? 'Update failed.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
  }

  Future<void> _changePassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;
    setState(() => _savingPassword = true);

    final ok = await ref.read(authProvider.notifier).updateProfile(
          currentPassword: _currentPasswordController.text,
          newPassword: _newPasswordController.text,
        );

    if (!mounted) return;
    setState(() => _savingPassword = false);

    if (ok) {
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated.')),
      );
    } else {
      final err =
          ref.read(authProvider).errorMessage ?? 'Could not update password.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var deleting = false;
    String? error;

    await AppTransitions.showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Delete my account'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Your personal details will be removed and your access revoked immediately. Past family activity records are preserved for audit accuracy.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                if (error != null) ...[
                  Text(
                    error!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                    hintText: 'Enter your password',
                  ),
                  validator: (v) =>
                      (v ?? '').isEmpty ? 'Enter your password.' : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: deleting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: deleting
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setModalState(() {
                        deleting = true;
                        error = null;
                      });
                      final ok = await ref
                          .read(authProvider.notifier)
                          .deleteMyAccount(password: passwordController.text);
                      if (ok) {
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } else {
                        setModalState(() {
                          deleting = false;
                          error = ref.read(authProvider).errorMessage ??
                              'Could not delete account.';
                        });
                      }
                    },
              child: const Text('Delete account'),
            ),
          ],
        ),
      ),
    );
    passwordController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final t = Theme.of(context).textTheme;

    if (user == null) {
      return const SizedBox.shrink();
    }
    _syncFromUser(user);

    final body = SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (user.isSuperAdmin) ...[
                TextButton.icon(
                  onPressed: () => context.go(AppRoutes.admin),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Back to Admin Console'),
                ),
                const SizedBox(height: 8),
              ],
              Text('Profile & Account', style: t.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Manage your display name, family role label, password, and session.',
                style: t.bodySmall,
              ),
              const SizedBox(height: 20),

              // Editable Profile card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: Form(
                  key: _profileFormKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Profile details', style: t.titleLarge),
                      const SizedBox(height: 16),
                      Text('Name', style: t.titleMedium),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _nameController,
                        maxLength: 100,
                        decoration: const InputDecoration(
                          hintText: 'Your name',
                          counterText: '',
                        ),
                        validator: (v) => (v ?? '').trim().isEmpty
                            ? 'Enter your name.'
                            : null,
                      ),
                      if (!user.isSuperAdmin) ...[
                        const SizedBox(height: 16),
                        Text('Role label', style: t.titleMedium),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedRole,
                          isExpanded: true,
                          items: AppConstants.familyRoles
                              .map(
                                (r) => DropdownMenuItem(
                                  value: r,
                                  child: Text(r),
                                ),
                              )
                              .toList(),
                          onChanged: _savingProfile
                              ? null
                              : (val) {
                                  if (val != null) {
                                    setState(() => _selectedRole = val);
                                  }
                                },
                        ),
                      ],
                      const SizedBox(height: 20),
                      const Divider(height: 1),
                      const SizedBox(height: 16),
                      _ProfileRow('Email', user.email),
                      if (!user.isSuperAdmin) ...[
                        const Divider(height: 24),
                        _ProfileRow('Family', user.familyName ?? '—'),
                      ],
                      const Divider(height: 24),
                      _ProfileRow('Access level', user.displayAccessLevel),
                      if (!user.isSuperAdmin) ...[
                        const Divider(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: Text('Clearing permission',
                                  style: t.bodySmall),
                            ),
                            user.canClear
                                ? StatusChip.allowed()
                                : StatusChip.notAllowed(),
                          ],
                        ),
                      ],
                      if (user.joinedAt != null) ...[
                        const Divider(height: 24),
                        _ProfileRow('Joined', formatFullDate(user.joinedAt!)),
                      ],
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          FilledButton(
                            onPressed: (_savingProfile || auth.isBusy)
                                ? null
                                : () => _saveProfile(user),
                            child: _savingProfile
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Save profile'),
                          ),
                          OutlinedButton(
                            onPressed: auth.isBusy
                                ? null
                                : () =>
                                    ref.read(authProvider.notifier).signOut(),
                            child: const Text('Sign out'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Change password card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: Form(
                  key: _passwordFormKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Change password', style: t.titleLarge),
                      const SizedBox(height: 16),
                      Text('Current password', style: t.titleMedium),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _currentPasswordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          hintText: 'Enter current password',
                        ),
                        validator: (v) => (v ?? '').isEmpty
                            ? 'Enter your current password.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Text('New password', style: t.titleMedium),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _newPasswordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          hintText: 'At least 8 characters',
                        ),
                        validator: (v) => (v ?? '').length < 8
                            ? 'Password must be at least 8 characters.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Text('Confirm new password', style: t.titleMedium),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          hintText: 'Re-enter new password',
                        ),
                        validator: (v) => v != _newPasswordController.text
                            ? 'Passwords do not match.'
                            : null,
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton(
                        onPressed: (_savingPassword || auth.isBusy)
                            ? null
                            : _changePassword,
                        child: _savingPassword
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Update password'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Delete account card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Delete account',
                      style: t.titleLarge?.copyWith(color: AppColors.danger),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      user.isSuperAdmin
                          ? 'Super Admin accounts cannot be self-deleted from the app.'
                          : 'Permanently deactivate your account and sign out across all devices.',
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    if (!user.isSuperAdmin)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.danger),
                          foregroundColor: AppColors.danger,
                        ),
                        onPressed: auth.isBusy
                            ? null
                            : () => _confirmDeleteAccount(context),
                        child: const Text('Delete my account'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (user.isSuperAdmin) {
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
                  const BrandLogo(),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: () => ref.read(authProvider.notifier).signOut(),
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    return body;
  }
}

class _ProfileRow extends StatelessWidget {
  final String label;
  final String value;

  const _ProfileRow(this.label, this.value);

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
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}
