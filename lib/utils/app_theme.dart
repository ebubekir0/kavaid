import 'package:flutter/material.dart';

/// Uygulamanın ana renkleri: üst çubuk, düğmeler, vurgular.
abstract final class AppTheme {
  static const Color accent = Color(0xFF007AFF);

  /// Koyu temada yazı ve simge için açık tonu.
  static const Color accentLight = Color(0xFF4DA3FF);

  /// Sözlük ana sayfasının düz arka planı.
  static Color homeBackground({required bool dark}) =>
      dark ? Color.lerp(const Color(0xFF1C1C1E), accent, 0.08)! : const Color(0xFFE0EFFF);
}
