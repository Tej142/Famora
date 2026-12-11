import 'package:material_ui/material_ui.dart';

/// Centralized color tokens for Family Ledger.
/// Never hardcode these hex values directly inside screens or widgets.
class AppColors {
  AppColors._();

  // Brand & Neutrals
  static const green = Color(0xFF2F7D4F);
  static const greenDark = Color(0xFF1F4D33);
  static const ink = Color(0xFF1C2B22);
  static const muted = Color(0xFF5F6F66);
  static const border = Color(0xFFE3E8E3);
  static const background = Color(0xFFF6F7F5);
  static const surface = Color(0xFFFFFFFF);
  static const tableHeader = Color(0xFFFAFBFA);
  static const divider = Color(0xFFE6EBE6);
  static const danger = Color(0xFF8A2C2C);

  // Current month card emphasis
  static const currentCardBg = Color(0xFFF4FAF5);
  static const currentCardBorder = Color(0xFF2F7D4F);
  static const currentCardShadow = Color.fromRGBO(47, 125, 79, 0.14);

  // Status chips (background / foreground)
  static const chipClearedBg = Color(0xFFE6F3EA);
  static const chipClearedText = Color(0xFF1F5C39);

  static const chipPartialBg = Color(0xFFFDF1D9);
  static const chipPartialText = Color(0xFF7A4E00);

  static const chipPendingBg = Color(0xFFEFEAFB);
  static const chipPendingText = Color(0xFF53389F);

  static const chipEditedBg = Color(0xFFE8EDF3);
  static const chipEditedText = Color(0xFF3D4F66);

  static const chipNotAllowedBg = Color(0xFFEEF1ED);
  static const chipNotAllowedText = Color(0xFF4F5F56);

  // Donut chart segments
  static const donutCleared = Color(0xFF2F7D4F);
  static const donutRemaining = Color(0xFFF59E0B);
  static const donutPending = Color(0xFF7C5CD6);
  static const donutTrack = Color(0xFFEEF1ED);
}
