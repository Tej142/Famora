import 'package:material_ui/material_ui.dart';

/// Brand logo displaying either the full Famora wordmark or the standalone icon.
class BrandLogo extends StatelessWidget {
  /// Target height in logical pixels; width scales from the asset aspect ratio.
  final double height;

  /// Shows only the square icon mark (used in narrow navigation bars).
  final bool iconOnly;

  /// Uses the light-colored logo variant intended for dark backgrounds.
  final bool onDark;

  const BrandLogo({
    super.key,
    this.height = 30,
    this.iconOnly = false,
    this.onDark = false,
  });

  @override
  Widget build(BuildContext context) {
    if (iconOnly) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(
          'assets/logos/icon-192.png',
          width: height,
          height: height,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          semanticLabel: 'Famora',
        ),
      );
    }

    return Image.asset(
      onDark
          ? 'assets/logos/famora-logo-white.png'
          : 'assets/logos/famora-logo.png',
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Famora',
    );
  }
}
