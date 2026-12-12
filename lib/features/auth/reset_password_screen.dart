import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/router.dart';
import '../../widgets/brand_logo.dart';
import 'auth_controller.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  final String? initialToken;

  const ResetPasswordScreen({super.key, this.initialToken});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tokenController;
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _tokenController = TextEditingController(text: widget.initialToken ?? '');
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final msg = await ref.read(authProvider.notifier).confirmPasswordReset(
          token: _tokenController.text,
          newPassword: _passwordController.text,
        );
    if (msg != null && mounted) {
      setState(() => _successMessage = msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: _successMessage != null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(child: BrandLogo(height: 44)),
                          const SizedBox(height: 24),
                          Text('Password updated', style: t.headlineSmall),
                          const SizedBox(height: 8),
                          Text(_successMessage!, style: t.bodyMedium),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: () => context.go(AppRoutes.signIn),
                            child: const Text('Back to Sign in'),
                          ),
                        ],
                      )
                    : Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Center(child: BrandLogo(height: 44)),
                            const SizedBox(height: 24),
                            Text('Choose a new password',
                                style: t.headlineSmall),
                            const SizedBox(height: 4),
                            Text(
                              'Enter your new password below.',
                              style: t.bodySmall,
                            ),
                            const SizedBox(height: 20),
                            if (auth.errorMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.danger.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(
                                    AppConstants.controlRadius,
                                  ),
                                  border: Border.all(
                                    color:
                                        AppColors.danger.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  auth.errorMessage!,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.danger,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            if ((widget.initialToken ?? '').isEmpty) ...[
                              Text('Reset token', style: t.titleMedium),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _tokenController,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  hintText: 'Paste reset token from email',
                                ),
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? 'Enter your reset token.'
                                    : null,
                              ),
                              const SizedBox(height: 16),
                            ],
                            Text('New password', style: t.titleMedium),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                hintText: 'At least 8 characters',
                                suffixIcon: IconButton(
                                  tooltip: _obscure
                                      ? 'Show password'
                                      : 'Hide password',
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                              validator: (v) => (v ?? '').length < 8
                                  ? 'Password must be at least 8 characters.'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            Text('Confirm new password', style: t.titleMedium),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _confirmController,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: const InputDecoration(
                                hintText: 'Re-enter new password',
                              ),
                              validator: (v) => v != _passwordController.text
                                  ? 'Passwords do not match.'
                                  : null,
                            ),
                            const SizedBox(height: 24),
                            FilledButton(
                              onPressed: auth.isBusy ? null : _submit,
                              child: auth.isBusy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Reset password'),
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: TextButton(
                                onPressed: auth.isBusy
                                    ? null
                                    : () => context.go(AppRoutes.signIn),
                                child: const Text('Back to Sign in'),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
