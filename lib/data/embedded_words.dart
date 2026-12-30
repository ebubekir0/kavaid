import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' show PlatformDispatcher;

import 'package:archive/archive.dart' show XZDecoder;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/language_service.dart';
import 'embedded_words_meta.dart';
import 'lang_packs_meta.dart';

export 'embedded_words_meta.dart';

/// Uygulamayla gelen sözlük verisi.
///
/// Temel: `assets/data/sozluk.json.xz` (Arapça alanlar + Türkçe anlamlar; yalnız sözlük
/// sürümü değişince çözülür, her açılışta değil). Anlam dili
/// Türkçe değilse o dilin paketi (`assets/data/lang/<dil>.json.xz`, aynı kayıt sırasında)
/// temel verinin üzerine uygulanır: anlam ve örnek çevirileri o dile geçer. Arapça–Arapça'da
/// İngilizce paket uygulanır, Arapça madde ayrıca `dilbilgiselOzellikler['arDef']` içine konur.
/// Veri sürümü dille birlikte değiştiği için dil değişince yerel sözlük ve arama fihristi
/// o dille yeniden kurulur. Veriyi güncellemek: `tool/build_dictionary_asset.py`,
/// dil paketleri: `tool/i18n/build_lang_packs.py`.
class EmbeddedWords {
  EmbeddedWords._();

  static const String meaningLangKey = 'meaning_lang';
  static const String _explicitKey = 'meaning_lang_explicit';

  /// Test derlemesinin varsayılan anlam dili: `--dart-define=MEANING_LANG=en`.
  static const String _forcedMeaningLang = String.fromEnvironment('MEANING_LANG');

  /// Profil ekranındaki test seçicisi gösterilsin mi (test derlemesi).
  static const bool meaningLangSelectable = bool.hasEnvironment('MEANING_LANG');

  /// Seçilebilen anlam dilleri: Türkçe (yerleşik) + uygulamadaki paketler.
  static List<String> get availableLangs => ['tr', ...langPacks.keys];

  static String? _current;

  /// Son okunan anlam dili (senkron erişim; [meaningLang] en az bir kez çağrıldıktan sonra).
  static String get currentLang => _current ?? defaultFor(LanguageService().uiLocale.languageCode);

  /// Arayüz diline göre varsayılan anlam dili: o dilin paketi varsa o, Türkçe ise Türkçe,
  /// sözlüğü olmayan dillerde İngilizce. Arapça arayüzde de İngilizce (Arapça–İngilizce);
  /// Arapça–Arapça sözlüğü isteyen tanıtımda ya da Profil'de seçer.
  ///
  /// Pakistan istisnası: telefonların çoğu İngilizce ayarlı olduğu için arayüz İngilizce
  /// açılır, ama kullanıcı Arapça–Urduca sözlük bekler (mağaza girişi de bunu söyler).
  /// Cihaz ülkesi Pakistan ise İngilizce arayüzde sözlük Urduca açılır; kullanıcı
  /// Profil > Sözlük dili'nden değiştirirse seçimi korunur.
  /// [deviceCountry] testler içindir; verilmezse cihazın bölge ayarı okunur.
  static String defaultFor(String uiLang, {String? deviceCountry}) {
    if (availableLangs.contains(_forcedMeaningLang)) return _forcedMeaningLang;
    if (uiLang == 'tr') return 'tr';
    final country = deviceCountry ?? _deviceCountry;
    if (uiLang == 'en' && country == 'PK' && langPacks.containsKey('ur')) {
      return 'ur';
    }
    return uiLang != 'ar' && langPacks.containsKey(uiLang) ? uiLang : 'en';
  }

  /// Cihazın bölge ayarındaki ülke kodu (ör. en_PK → PK); yoksa null.
  static String? get _deviceCountry =>
      PlatformDispatcher.instance.locale.countryCode?.toUpperCase();

  static Future<String> meaningLang() async =>
      _current = await _savedLang() ?? defaultFor(LanguageService().uiLocale.languageCode);

  /// Anlam dili ayarlara kaydedilmiş mi (ilk açılışta [DictionaryLanguage.load] kaydeder).
  static Future<bool> hasSavedLang() async => await _savedLang() != null;

  /// Ayarlara kaydedilmiş dil; yoksa ya da tanınmıyorsa null.
  static Future<String?> _savedLang() async {
    final saved = (await SharedPreferences.getInstance()).getString(meaningLangKey);
    return saved != null && availableLangs.contains(saved) ? saved : null;
  }

  static const String _adoptedKey = 'meaning_lang_adopted_v1';

  /// 7.4.0'dan sonra sözlüğü gelen diller. Önceden bu arayüzlerin sözlüğü İngilizceydi.
  static const Set<String> _newLangs = {'fr', 'bn'};

  /// Sözlüğü yeni gelen dille kullananları bir kez kendi sözlüklerine geçirir: arayüzü Fransızca
  /// ya da Bengalce olup varsayılan İngilizce sözlükte kalmış kullanıcı. Sözlük dilini kendisi
  /// seçmişse dokunulmaz.
  static Future<void> adoptNewLang(String uiLang) async {
    // Paket yoksa geçiş harcanmış sayılmaz; sözlük geldiği sürümde yapılır.
    if (!_newLangs.every(langPacks.containsKey)) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_adoptedKey) ?? false) return;
    await prefs.setBool(_adoptedKey, true);
    if (!_newLangs.contains(uiLang)) return;
    if (prefs.getString(meaningLangKey) != 'en' || await isExplicit()) return;
    await setMeaningLang(uiLang, explicit: false);
  }

  /// Kullanıcı sözlük dilini kendisi seçtiyse true. Yalnız tanıtım ekranında önemlidir:
  /// orada seçmediyse sözlük dili, seçilen arayüz dilini izler.
  static Future<bool> isExplicit() async =>
      (await SharedPreferences.getInstance()).getBool(_explicitKey) ?? false;

  static Future<void> setMeaningLang(String lang, {bool explicit = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(meaningLangKey, lang);
    if (explicit) await prefs.setBool(_explicitKey, true);
    _current = lang;
  }

  /// Seçili anlam dilinin veri sürümü. Dil değişince sürüm de değiştiği için
  /// yerel sözlük açılışta o dilin verisiyle yeniden kurulur.
  static Future<String> currentVersion() async {
    final lang = await meaningLang();
    final pack = langPacks[lang];
    if (pack == null) return embeddedWordsVersion;
    final english = lang == 'ar' ? '_${langPacks['en']!.version}' : '';
    return '${embeddedWordsVersion}_${lang}_${pack.version}$english';
  }

  static Future<Uint8List> _asset(String path) async {
    final data = await rootBundle.load(path);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Sözlüğün ham baytları: temel veri, anlamların paketi (Türkçede null, Arapça–Arapça'da
  /// İngilizce) ve Arapça maddeler (yalnız Arapça–Arapça'da).
  /// Ana izolede çağrılmalı (rootBundle); çözme işi [decode] ile arka planda yapılır.
  static Future<List<Uint8List?>> loadSources() async {
    final lang = await meaningLang();
    final arabic = lang == 'ar';
    final meanings = langPacks[arabic ? 'en' : lang];
    return [
      await _asset(embeddedWordsAsset),
      meanings == null ? null : await _asset(meanings.asset),
      arabic ? await _asset(langPacks['ar']!.asset) : null,
    ];
  }

  /// [loadSources] çıktısını kelime listesine çözer. Ağır bir iş olduğu için arka plan
  /// izolesinde çağrılmalı.
  static List<Map<String, dynamic>> decode(List<Uint8List?> sources) {
    final words = List<Map<String, dynamic>>.from(_decodeList(sources[0]!));
    if (sources[1] case final meanings?) _applyTranslations(words, _decodeList(meanings));
    if (sources[2] case final arabic?) _applyArabic(words, _decodeList(arabic));
    return words;
  }

  static List<dynamic> _decodeList(Uint8List xz) =>
      jsonDecode(utf8.decode(XZDecoder().decodeBytes(xz))) as List<dynamic>;

  /// Dil paketi: [anlam, [örnek çevirileri]]. Sonucu olmayan kayıt Türkçe kalır.
  static void _applyTranslations(List<Map<String, dynamic>> words, List<dynamic> items) {
    for (var i = 0; i < words.length && i < items.length; i++) {
      final item = items[i];
      if (item is! List) continue;
      final word = words[i];
      word['anlam'] = item[0] as String;
      final translations = item[1] as List;
      final examples = <Map<String, dynamic>>[];
      var j = 0;
      for (final o in word['ornekCumleler'] as List? ?? const []) {
        if (o is! Map || j >= translations.length) continue;
        examples.add({
          'arapcaCumle': o['arapcaCümle'] ?? o['arapcaCumle'] ?? '',
          'turkceCeviri': translations[j++] as String,
        });
      }
      word['ornekCumleler'] = examples;
    }
  }

  /// Arapça madde: {"s": [[tanım, örnek]], "p": [[kalıp, anlam]]} (ArabicDefinitions okur).
  static void _applyArabic(List<Map<String, dynamic>> words, List<dynamic> items) {
    for (var i = 0; i < words.length && i < items.length; i++) {
      final item = items[i];
      if (item is! Map) continue;
      words[i]['dilbilgiselOzellikler'] = <String, dynamic>{
        ...?words[i]['dilbilgiselOzellikler'] as Map?,
        'arDef': item,
      };
    }
  }

  /// Sözlüğü okur ve arka planda çözer.
  static Future<List<Map<String, dynamic>>> load() async {
    final sources = await loadSources();
    return Isolate.run(() => decode(sources));
  }
}
