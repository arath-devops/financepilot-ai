import 'package:material_ui/material_ui.dart';

/// Design tokens (doc section 8). Change brand values here only.
abstract final class AppTokens {
  static const brandSeed = Color(0xFF5B5BF6);
  static const brandViolet = Color(0xFF8B5CF6);
  static const brandCyan = Color(0xFF22D3EE);
  static const income = Color(0xFF16A34A);
  static const expense = Color(0xFFE11D48);

  /// Signature gradient: buttons, hero panels and highlights.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5B5BF6), Color(0xFF8B5CF6), Color(0xFFD946EF)],
  );

  /// App background (behind cards).
  static const bgLight = Color(0xFFF6F7FB);
  static const bgDark = Color(0xFF0A0D1A);
  static const surfaceDark = Color(0xFF12162A);

  static const space4 = 4.0;
  static const space8 = 8.0;
  static const space12 = 12.0;
  static const space16 = 16.0;
  static const space24 = 24.0;
  static const space32 = 32.0;

  static const radiusSm = 10.0;
  static const radiusMd = 16.0;
  static const radiusLg = 24.0;

  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 700);
}
