import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'constants.dart';

/// Central motion tokens for Famora.
/// Tune [pageDuration] and [pageCurve] here to adjust every page transition.
class AppMotion {
  AppMotion._();

  static const Duration pageDuration = Duration(milliseconds: 280);
  static const Curve pageCurve = Curves.easeInOut;
  static const double pageScaleBegin = 0.98;

  static const Duration dialogDuration = Duration(milliseconds: 240);
  static const double dialogScaleBegin = 0.96;

  static const Duration sheetDuration = Duration(milliseconds: 260);

  /// Returns true when the platform or user requested reduced motion.
  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Returns [Duration.zero] when reduced motion is enabled.
  static Duration effectiveDuration(
    BuildContext context, [
    Duration duration = pageDuration,
  ]) =>
      reduceMotion(context) ? Duration.zero : duration;
}

/// Reusable transition builders and modal presentation helpers.
class AppTransitions {
  AppTransitions._();

  /// Fade-through page used by every route in [GoRouter].
  static CustomTransitionPage<void> page(
    GoRouterState state,
    Widget child, {
    BuildContext? context,
  }) {
    final duration = context != null
        ? AppMotion.effectiveDuration(context, AppMotion.pageDuration)
        : AppMotion.pageDuration;
    return CustomTransitionPage<void>(
      key: state.pageKey,
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      transitionsBuilder: buildFadeThrough,
      child: child,
    );
  }

  /// Calm fade-through: outgoing stays visible until incoming begins fading in
  /// with a subtle 0.98 -> 1.0 scale. Animates only opacity and scale.
  static Widget buildFadeThrough(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduceMotion(context)) {
      return child;
    }

    final inOpacity = animation.drive(
      CurveTween(curve: const Interval(0.10, 1.0, curve: AppMotion.pageCurve)),
    );
    final inScale = animation.drive(
      Tween<double>(begin: AppMotion.pageScaleBegin, end: 1.0).chain(
        CurveTween(curve: const Interval(0.10, 1.0, curve: AppMotion.pageCurve)),
      ),
    );
    final outOpacity = secondaryAnimation.drive(
      Tween<double>(begin: 1.0, end: 0.0).chain(
        CurveTween(curve: const Interval(0.15, 0.60, curve: AppMotion.pageCurve)),
      ),
    );

    return FadeTransition(
      opacity: outOpacity,
      child: FadeTransition(
        opacity: inOpacity,
        child: ScaleTransition(
          scale: inScale,
          child: ColoredBox(
            color: AppColors.background,
            child: child,
          ),
        ),
      ),
    );
  }

  /// Presents a dialog with a calm fade + 0.96 -> 1.0 scale transition.
  static Future<T?> showAppDialog<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
  }) {
    final duration =
        AppMotion.effectiveDuration(context, AppMotion.dialogDuration);
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: duration,
      pageBuilder: (ctx, _, _) => builder(ctx),
      transitionBuilder: (ctx, animation, _, child) {
        if (AppMotion.reduceMotion(ctx)) {
          return child;
        }
        final curved = animation.drive(
          CurveTween(curve: AppMotion.pageCurve),
        );
        final scale = animation.drive(
          Tween<double>(begin: AppMotion.dialogScaleBegin, end: 1.0).chain(
            CurveTween(curve: AppMotion.pageCurve),
          ),
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: scale,
            child: child,
          ),
        );
      },
    );
  }

  /// Presents a modal bottom sheet that slides up smoothly on narrow screens.
  static Future<T?> showAppBottomSheet<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool isScrollControlled = true,
  }) {
    final duration =
        AppMotion.effectiveDuration(context, AppMotion.sheetDuration);
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppConstants.cardRadius),
        ),
      ),
      sheetAnimationStyle: AnimationStyle(
        duration: duration,
        reverseDuration: duration,
        curve: AppMotion.pageCurve,
      ),
      builder: builder,
    );
  }
}

/// Applies the same fade-through transition to any route pushed via [Navigator].
class FadeThroughPageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeThroughPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return AppTransitions.buildFadeThrough(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
