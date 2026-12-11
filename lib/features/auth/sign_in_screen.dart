import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/router.dart';
import '../../widgets/brand_logo.dart';
import 'auth_controller.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _passwordFormKey = GlobalKey<FormState>();
  final _codeFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();

  bool _obscurePassword = true;
  bool _useSignInCode = false;
  bool _codeSent = false;
  String? _infoMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submitPassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;
    await ref.read(authProvider.notifier).signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
  }

  Future<void> _requestSignInCode() async {
    if (!_codeSent && !_codeFormKey.currentState!.validate()) return;
    final msg = await ref
        .read(authProvider.notifier)
        .requestSignInCode(email: _emailController.text);
    if (msg != null && mounted) {
      setState(() {
        _codeSent = true;
        _infoMessage = msg;
      });
    }
  }

  Future<void> _verifySignInCode() async {
    if (!_codeFormKey.currentState!.validate()) return;
    await ref.read(authProvider.notifier).verifySignInCode(
          email: _emailController.text,
          code: _codeController.text,
        );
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
                child: AutofillGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: BrandLogo()),
                      const SizedBox(height: 24),
                      Text('Sign in', style: t.headlineSmall),
                      const SizedBox(height: 4),
                      Text(
                        'Enter your account details to view your family ledger.',
                        style: t.bodySmall,
                      ),
                      const SizedBox(height: 18),

                      // Password vs Email Sign-in Code switcher
                      Row(
                        children: [
                          Expanded(
                            child: _ModeTab(
                              label: 'Password',
                              selected: !_useSignInCode,
                              onTap: () {
                                ref.read(authProvider.notifier).clearError();
                                setState(() {
                                  _useSignInCode = false;
                                  _infoMessage = null;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _ModeTab(
                              label: 'Sign-in code',
                              selected: _useSignInCode,
                              onTap: () {
                                ref.read(authProvider.notifier).clearError();
                                setState(() {
                                  _useSignInCode = true;
                                  _infoMessage = null;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      if (_infoMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.chipClearedBg,
                            borderRadius: BorderRadius.circular(
                              AppConstants.controlRadius,
                            ),
                            border: Border.all(
                              color: AppColors.green.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            _infoMessage!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.chipClearedText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (auth.errorMessage != null) ...[
                        _ErrorBanner(message: auth.errorMessage!),
                        const SizedBox(height: 16),
                      ],

                      if (!_useSignInCode)
                        _buildPasswordForm(auth, t)
                      else
                        _buildCodeForm(auth, t),

                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('New to Family Ledger?', style: t.bodySmall),
                          TextButton(
                            onPressed: auth.isBusy
                                ? null
                                : () {
                                    ref
                                        .read(authProvider.notifier)
                                        .clearError();
                                    context.go(AppRoutes.signUp);
                                  },
                            child: const Text('Create an account'),
                          ),
                        ],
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

  Widget _buildPasswordForm(AuthState auth, TextTheme t) {
    return Form(
      key: _passwordFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Email', style: t.titleMedium),
          const SizedBox(height: 6),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(hintText: 'you@example.com'),
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            validator: (value) {
              final v = (value ?? '').trim();
              if (v.isEmpty || !v.contains('@')) {
                return 'Enter a valid email address.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text('Password', style: t.titleMedium)),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 36),
                ),
                onPressed: auth.isBusy
                    ? null
                    : () {
                        ref.read(authProvider.notifier).clearError();
                        context.go(AppRoutes.forgotPassword);
                      },
                child: const Text('Forgot password?'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) => _submitPassword(),
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            decoration: InputDecoration(
              hintText: 'Enter your password',
              suffixIcon: IconButton(
                constraints: const BoxConstraints(
                  minWidth: AppConstants.minTapTarget,
                  minHeight: AppConstants.minTapTarget,
                ),
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                onPressed: () {
                  setState(() => _obscurePassword = !_obscurePassword);
                },
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.muted,
                ),
              ),
            ),
            validator: (value) {
              if ((value ?? '').isEmpty) {
                return 'Enter your password.';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: auth.isBusy ? null : _submitPassword,
            child: auth.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Sign in'),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeForm(AuthState auth, TextTheme t) {
    return Form(
      key: _codeFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Email', style: t.titleMedium),
          const SizedBox(height: 6),
          TextFormField(
            controller: _emailController,
            enabled: !_codeSent,
            keyboardType: TextInputType.emailAddress,
            textInputAction:
                _codeSent ? TextInputAction.next : TextInputAction.done,
            decoration: const InputDecoration(hintText: 'you@example.com'),
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            validator: (value) {
              final v = (value ?? '').trim();
              if (v.isEmpty || !v.contains('@')) {
                return 'Enter a valid email address.';
              }
              return null;
            },
          ),
          if (_codeSent) ...[
            const SizedBox(height: 16),
            Text('6-digit sign-in code', style: t.titleMedium),
            const SizedBox(height: 6),
            TextFormField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onFieldSubmitted: (_) => _verifySignInCode(),
              onChanged: (_) => ref.read(authProvider.notifier).clearError(),
              decoration: const InputDecoration(hintText: '123456'),
              validator: (value) {
                if ((value ?? '').trim().length != 6) {
                  return 'Enter the 6-digit code sent to your email.';
                }
                return null;
              },
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: auth.isBusy
                ? null
                : (_codeSent ? _verifySignInCode : _requestSignInCode),
            child: auth.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_codeSent ? 'Verify & sign in' : 'Send sign-in code'),
          ),
          if (_codeSent) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: auth.isBusy
                      ? null
                      : () {
                          setState(() {
                            _codeSent = false;
                            _codeController.clear();
                            _infoMessage = null;
                          });
                        },
                  child: const Text('Change email'),
                ),
                TextButton(
                  onPressed: auth.isBusy ? null : _requestSignInCode,
                  child: const Text('Resend code'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppConstants.controlRadius),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppConstants.minTapTarget),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.chipClearedBg : AppColors.background,
          borderRadius: BorderRadius.circular(AppConstants.controlRadius),
          border: Border.all(
            color: selected ? AppColors.green : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.greenDark : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppConstants.controlRadius),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
      ),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.danger,
        ),
      ),
    );
  }
}
