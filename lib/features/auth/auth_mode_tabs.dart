import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';

/// Shared top toggle switching between Sign in and Sign up auth screens.
class AuthModeTabs extends StatelessWidget {
  final bool isSignUp;
  final VoidCallback onSelectSignIn;
  final VoidCallback onSelectSignUp;

  const AuthModeTabs({
    super.key,
    required this.isSignUp,
    required this.onSelectSignIn,
    required this.onSelectSignUp,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _TabPill(
            label: 'Sign in',
            selected: !isSignUp,
            onTap: isSignUp ? onSelectSignIn : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _TabPill(
            label: 'Sign up',
            selected: isSignUp,
            onTap: isSignUp ? null : onSelectSignUp,
          ),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _TabPill({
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
