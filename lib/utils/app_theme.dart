import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Uygulamanın ana rengi: üst çubuk, düğmeler, vurgular (eskiden her yerde sabit 0xFF007AFF).
/// [light]: koyu temada yazı/simge için açık tonu.
enum AccentChoice {
  blue(Color(0xFF007AFF), Color(0xFF4DA3FF)),
  green(Color(0xFF16955A), Color(0xFF4CCB8B)),
  teal(Color(0xFF0E8C9A), Color(0xFF45C4D0)),
  purple(Color(0xFF7246D6), Color(0xFFA68BF0)),
  pink(Color(0xFFD63F74), Color(0xFFF27FA6)),
  orange(Color(0xFFE2680A), Color(0xFFFFA04D));

  const AccentChoice(this.color, this.light);

  final Color color;
  final Color light;
}

/// Kullanıcının seçtiği ana renk (Profil > Tema). main() ilk kareden önce [load] eder;
/// [accent] her yerden okunabilir.
class AppTheme extends ChangeNotifier {
  AppTheme._();
  static final AppTheme instance = AppTheme._();

  static const _accentKey = 'theme_accent_v1';

  AccentChoice _accentChoice = AccentChoice.blue;

  AccentChoice get accentChoice => _accentChoice;

  /// Ana renk.
  static Color get accent => instance._accentChoice.color;

  /// Ana rengin koyu temadaki açık tonu.
  static Color get accentLight => instance._accentChoice.light;

  /// Sözlük ana sayfasının düz arka planı: ana rengin açık tonu (varsayılan mavide açık mavi).
  /// Seçenek yok; desenli ve geçişli arka planlar istenmedi (25 Kas 2026).
  static Color homeBackground({required bool dark}) => dark
      ? Color.lerp(const Color(0xFF1C1C1E), accent, 0.08)!
      : Color.lerp(Colors.white, accent, 0.12)!;

  /// Alt bölümün (arama paneli + alt menü) ortak zemini: beyaza çok yakın, ana rengin izi.
  static Color get dockBackground => Color.lerp(Colors.white, accent, 0.045)!;

  void load(SharedPreferences prefs) {
    final accent = prefs.getString(_accentKey);
    _accentChoice = AccentChoice.values.firstWhere((a) => a.name == accent, orElse: () => AccentChoice.blue);
  }

  Future<void> setAccent(AccentChoice choice) async {
    if (choice == _accentChoice) return;
    _accentChoice = choice;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_accentKey, choice.name);
  }
}
