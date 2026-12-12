import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/router.dart';
import '../../widgets/brand_logo.dart';
import 'auth_controller.dart';
import 'auth_mode_tabs.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _familyCodeController = TextEditingController();
  final _otpController = TextEditingController();

  String _selectedRole = AppConstants.familyRoles.first;
  bool _obscurePassword = true;
  bool _awaitingOtp = false;
  String? _infoMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _familyCodeController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _requestOtp() async {
    if (!_awaitingOtp && !_formKey.currentState!.validate()) return;
    final msg = await ref.read(authProvider.notifier).requestSignupOtp(
          name: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
          familyCode: _familyCodeController.text,
          role: _selectedRole,
        );
    if (msg != null && mounted) {
      setState(() {
        _awaitingOtp = true;
        _infoMessage = msg;
      });
    }
  }

  Future<void> _verifyOtp() async {
    if (!_otpFormKey.currentState!.validate()) return;
    await ref.read(authProvider.notifier).verifySignupOtp(
          email: _emailController.text,
          otp: _otpController.text,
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
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: _awaitingOtp
                    ? _buildOtpStep(auth, t)
                    : _buildDetailsStep(auth, t),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsStep(AuthState auth, TextTheme t) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: BrandLogo(height: 44)),
          const SizedBox(height: 20),
          AuthModeTabs(
            isSignUp: true,
            onSelectSignIn: () {
              ref.read(authProvider.notifier).clearError();
              context.go(AppRoutes.signIn);
            },
            onSelectSignUp: () {},
          ),
          const SizedBox(height: 24),
          Text('Create account', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Join your family on Famora using the code from your Family Head or admin.',
            style: t.bodySmall,
          ),
          const SizedBox(height: 24),
          if (auth.errorMessage != null) ...[
            _ErrorBanner(message: auth.errorMessage!),
            const SizedBox(height: 16),
          ],
          Text('Full name', style: t.titleMedium),
          const SizedBox(height: 6),
          TextFormField(
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: 'Ramesh'),
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) {
                return 'Enter your name.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          Text('Email', style: t.titleMedium),
          const SizedBox(height: 6),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: 'you@example.com'),
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            validator: (value) {
              final v = (value ?? '').trim();
              if (v.isEmpty || !v.contains('@') || !v.contains('.')) {
                return 'Enter a valid email address.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          Text('Password', style: t.titleMedium),
          const SizedBox(height: 6),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            decoration: InputDecoration(
              hintText: 'At least 8 characters',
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
              if ((value ?? '').length < 8) {
                return 'Password must be at least 8 characters.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          Text('Family code', style: t.titleMedium),
          const SizedBox(height: 6),
          TextFormField(
            controller: _familyCodeController,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              _UpperCaseTextFormatter(),
              LengthLimitingTextInputFormatter(14),
            ],
            decoration: const InputDecoration(hintText: 'XXXX-XXXX-XXXX'),
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            validator: (value) {
              final v = (value ?? '').trim().toUpperCase();
              if (!RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$')
                  .hasMatch(v)) {
                return 'Enter a valid code in XXXX-XXXX-XXXX format.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          Text('Your role in the family', style: t.titleMedium),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _selectedRole,
            isExpanded: true,
            items: AppConstants.familyRoles
                .map((role) => DropdownMenuItem(value: role, child: Text(role)))
                .toList(),
            onChanged: auth.isBusy
                ? null
                : (val) {
                    if (val != null) {
                      setState(() => _selectedRole = val);
                    }
                  },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: auth.isBusy ? null : _requestOtp,
            child: auth.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Send verification code'),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Already have an account?', style: t.bodySmall),
              TextButton(
                onPressed: auth.isBusy
                    ? null
                    : () {
                        ref.read(authProvider.notifier).clearError();
                        context.go(AppRoutes.signIn);
                      },
                child: const Text('Sign in'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOtpStep(AuthState auth, TextTheme t) {
    return Form(
      key: _otpFormKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: BrandLogo(height: 44)),
          const SizedBox(height: 24),
          Text('Verify your email', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Enter the 6-digit code sent to ${_emailController.text.trim()}.',
            style: t.bodySmall,
          ),
          const SizedBox(height: 20),
          if (_infoMessage != null) ...[
            _InfoBanner(message: _infoMessage!),
            const SizedBox(height: 12),
          ],
          if (auth.errorMessage != null) ...[
            _ErrorBanner(message: auth.errorMessage!),
            const SizedBox(height: 16),
          ],
          Text('Verification code (OTP)', style: t.titleMedium),
          const SizedBox(height: 6),
          TextFormField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onFieldSubmitted: (_) => _verifyOtp(),
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            decoration: const InputDecoration(hintText: '6-digit code'),
            validator: (value) {
              final v = (value ?? '').trim();
              if (v.length != 6) {
                return 'Enter the 6-digit code from your email.';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: auth.isBusy ? null : _verifyOtp,
            child: auth.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Verify & create account'),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: auth.isBusy
                    ? null
                    : () {
                        ref.read(authProvider.notifier).clearError();
                        setState(() {
                          _awaitingOtp = false;
                          _otpController.clear();
                          _infoMessage = null;
                        });
                      },
                child: const Text('Edit details'),
              ),
              TextButton(
                onPressed: auth.isBusy ? null : _requestOtp,
                child: const Text('Resend code'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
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

class _InfoBanner extends StatelessWidget {
  final String message;
  const _InfoBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.chipClearedBg,
        borderRadius: BorderRadius.circular(AppConstants.controlRadius),
        border: Border.all(color: AppColors.green.withValues(alpha: 0.35)),
      ),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.chipClearedText,
        ),
      ),
    );
  }
}
