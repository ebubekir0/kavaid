import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/embedded_words.dart';
import 'app_startup_service.dart';
import 'arabic_definitions.dart';
import 'database_service.dart';
import 'language_service.dart';

/// Sözlük (anlam) dilini değiştirir: tercihi kaydeder, arama fihristini bırakır ve açılış
/// akışını yeniden çalıştırır. Açılış akışı veri sürümünün değiştiğini görüp yerel sözlüğü
/// yeni dille kurar ("Sözlük hazırlanıyor" ekranı); uygulamayı kapatıp açmak gerekmez.
class DictionaryLanguage {
  DictionaryLanguage._();

  /// Geçerli sözlük dili; değişince uygulama ağacı yeniden kurulur (main.dart).
  static final ValueNotifier<String> current = ValueNotifier(EmbeddedWords.currentLang);

  /// Okunmuş dili [current]'e yansıtır (açılışta bir kez). Hiç kaydedilmemişse varsayılan
  /// (arayüz diline göre) dil o an kaydedilir: sonra arayüz dili değişse de sözlük dili
  /// kendiliğinden değişmez.
  static Future<void> load() async {
    await EmbeddedWords.adoptNewLang(LanguageService().uiLocale.languageCode);
    final lang = await EmbeddedWords.meaningLang();
    if (!await EmbeddedWords.hasSavedLang()) {
      await EmbeddedWords.setMeaningLang(lang, explicit: false);
    }
    current.value = lang;
  }

  /// [explicit] false ise kullanıcı seçmiş sayılmaz (arayüz dili değişince otomatik geçiş).
  static Future<void> change(String lang, {bool explicit = true}) async {
    final old = await EmbeddedWords.meaningLang();
    await EmbeddedWords.setMeaningLang(lang, explicit: explicit);
    if (old == lang) return;
    DatabaseService.restartSearch();
    await ArabicDefinitions.instance.initialize();
    unawaited(AppStartupService.instance.retry());
    current.value = lang;
  }

  /// Yalnız ilk açılıştaki tanıtım ekranı için: kullanıcı orada arayüz dilini değiştirip
  /// sözlük dilini henüz seçmediyse sözlük de yeni arayüz diline uygun dile geçer.
  /// Profildeki "Uygulama dili" bunu çağırmaz; orada iki dil birbirinden bağımsızdır.
  static Future<void> followUiLanguage(String uiLang) async {
    if (await EmbeddedWords.isExplicit()) return;
    await change(EmbeddedWords.defaultFor(uiLang), explicit: false);
  }
}
