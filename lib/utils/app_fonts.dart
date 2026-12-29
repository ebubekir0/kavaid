import 'package:flutter/painting.dart';

/// Uygulamanın yazı tipleri. Hepsi uygulamanın içindedir (pubspec.yaml); telefonun kendi yazı
/// tipine bel bağlanmaz ki yazılar her telefonda aynı görünsün.
///
/// Çoğu yazı bunları temadan alır. Temayı almayan yerler (RichText kökü, AppBar başlığı, düğme ve
/// sekme yazısı stilleri) [base]'i açıkça kullanır.
abstract final class AppFonts {
  static const String family = 'Roboto';

  /// Roboto'da olmayan harfler: Arapça/Urduca ve Bengalce.
  static const List<String> fallback = ['NotoNaskhArabicUI', 'NotoSansBengaliUI'];

  static const TextStyle base = TextStyle(fontFamily: family, fontFamilyFallback: fallback);
}
