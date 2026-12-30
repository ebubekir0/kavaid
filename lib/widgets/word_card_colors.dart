import 'package:flutter/material.dart';
import 'package:kavaid/utils/app_theme.dart';

/// Sözlük kartının renkleri. Uygulamada açık/koyu temadan gelir ([light], [dark]);
/// paylaşım görselinde vurgu rengi seçilen zemine göre değiştirilir ([copyWith]) ve
/// [WordCardColorScope] ile kart parçalarına (search_result_card_parts.dart) verilir.
@immutable
class WordCardColors {
  const WordCardColors({
    required this.isDark,
    required this.surface,
    required this.border,
    required this.divider,
    required this.primary,
    required this.secondary,
    required this.root,
    required this.section,
    required this.sectionBorder,
    required this.hairline,
    required this.exampleText,
    required this.quote,
    required this.quoteText,
    required this.accent,
    required this.accentText,
  });

  /// Koyu zemin mi? Vurgu renginin saydamlığı buna göre seçilir.
  final bool isDark;

  /// Kartın zemini ve kenarı.
  final Color surface;
  final Color border;

  /// Açık kartta başlık ile ayrıntılar arasındaki çizgi.
  final Color divider;

  /// Kelime, tanım (ana yazı).
  final Color primary;

  /// Anlam ve çeviriler (soluk yazı).
  final Color secondary;

  /// Kelimenin yanındaki kök.
  final Color root;

  /// Çoğul, çekim ve örnek kutularının zemini ve kenarı.
  final Color section;
  final Color sectionBorder;

  /// Örnekler ve harf-i cer başlığındaki ince çizgi.
  final Color hairline;

  /// Arapça örnek cümle.
  final Color exampleText;

  /// Arapça maddede örnek balonu zemini ve yazısı.
  final Color quote;
  final Color quoteText;

  /// Bölüm etiketleri, harf-i cerler, seslendirme simgesi.
  final Color accent;

  /// Tür etiketi ve haplardaki yazı (koyu temada açık mavi).
  final Color accentText;

  /// Vurgu renginin hafif zemini (tür etiketi, düğmeler).
  Color accentSoft([double light = 0.1, double darkAlpha = 0.2]) =>
      accent.withValues(alpha: isDark ? darkAlpha : light);

  /// Açık temadaki kart; vurgu rengi kullanıcının seçtiği ana renk (AppTheme).
  static WordCardColors get light =>
      _light.copyWith(accent: AppTheme.accent, accentText: AppTheme.accent);

  /// Koyu temadaki kart; vurgu rengi ana renk, yazıdaki vurgu onun açık tonu.
  static WordCardColors get dark =>
      _dark.copyWith(accent: AppTheme.accent, accentText: AppTheme.accentLight);

  static const _light = WordCardColors(
    isDark: false,
    surface: Colors.white,
    border: Color(0xFFD0D0D0),
    divider: Color(0xFFD1D1D6),
    primary: Color(0xFF1C1C1E),
    secondary: Color(0xFF6D6D70),
    root: Color(0xFF9A9AA0),
    section: Color(0xFFF5F6F8),
    sectionBorder: Color(0xFFDCDCE0),
    hairline: Color(0xFFE3E3E8),
    exampleText: Color(0xFF1C1C1E),
    quote: Color(0xFFF2F5FA),
    quoteText: Color(0xFF5A6478),
    accent: Color(0xFF007AFF),
    accentText: Color(0xFF007AFF),
  );

  static const _dark = WordCardColors(
    isDark: true,
    surface: Color(0xFF1C1C1E),
    border: Color(0xFF48484A),
    divider: Color(0xFF48484A),
    primary: Colors.white,
    secondary: Color(0xFF8E8E93),
    root: Color(0xFF8A8A8F),
    section: Color(0xFF2C2C2E),
    sectionBorder: Color(0x9948484A),
    hairline: Color(0x8048484A),
    exampleText: Color(0xFFE5E5EA),
    quote: Color(0xFF2C2C2E),
    quoteText: Color(0xFFAEAEB2),
    accent: Color(0xFF007AFF),
    accentText: Color(0xFF4DA3FF),
  );

  /// Verilen alanlar değiştirilmiş kopya.
  WordCardColors copyWith({Color? section, Color? sectionBorder, Color? accent, Color? accentText}) =>
      WordCardColors(
        isDark: isDark,
        surface: surface,
        border: border,
        divider: divider,
        primary: primary,
        secondary: secondary,
        root: root,
        section: section ?? this.section,
        sectionBorder: sectionBorder ?? this.sectionBorder,
        hairline: hairline,
        exampleText: exampleText,
        quote: quote,
        quoteText: quoteText,
        accent: accent ?? this.accent,
        accentText: accentText ?? this.accentText,
      );

  /// Ağaçta [WordCardColorScope] varsa onun renkleri, yoksa temaya göre [light] / [dark].
  static WordCardColors of(BuildContext context, bool isDarkMode) =>
      WordCardColorScope.maybeOf(context) ?? (isDarkMode ? dark : light);
}

/// Altındaki kart parçalarına [colors] renklerini verir (paylaşım görseli).
class WordCardColorScope extends InheritedWidget {
  const WordCardColorScope({super.key, required this.colors, required super.child});

  final WordCardColors colors;

  static WordCardColors? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WordCardColorScope>()?.colors;

  @override
  bool updateShouldNotify(WordCardColorScope oldWidget) => colors != oldWidget.colors;
}
