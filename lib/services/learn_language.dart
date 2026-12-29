import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'dictionary_language.dart';

/// Öğren bölümünün dili: arayüz dili değil, sözlük anlam dili (DictionaryLanguage).
/// Türkçe anlamlar full_book.json içinde; diğer diller `assets/books/<kitap>/gloss_<dil>.json`.
/// Kitap/raf adları assets/books/books_meta.json. Plan: docs/OGREN_COK_DIL_PLANI.md
class LearnLanguage {
  LearnLanguage._();

  /// Anlam dosyası üretilen diller (Türkçe hariç).
  static const glossLangs = {'en', 'id', 'ms', 'ur', 'fr', 'bn'};

  static const _metaPath = 'assets/books/books_meta.json';
  static Map<String, dynamic>? _meta;
  static Future<Map<String, dynamic>>? _loading;

  /// Geçerli anlam dili.
  static String get lang => DictionaryLanguage.current.value;

  static bool get isTurkish => lang == 'tr';

  /// Öğren sekmesi bu anlam dilinde açık mı? Türkçe dışında en az bir kitabın anlamları
  /// denetimden geçmiş olmalı (books_meta.json available; check_book_glosses.py yazar).
  /// Meta açılışta main.dart'ta yüklenir.
  static bool get isEnabled => isTurkish || _available.isNotEmpty;

  /// Bu dilde açılabilecek kitaplar. Dilin kendi anlamları daha üretilmediyse İngilizce
  /// anlamlı kitaplar (metinler ve [loadGlosses] da İngilizceye düşer): sözlüğü yeni gelen
  /// dilde Öğren sekmesi kapanmaz.
  static List get _available {
    if (!glossLangs.contains(lang)) return const [];
    final all = _meta?['available'] as Map?;
    final own = all?[lang];
    return own is List && own.isNotEmpty ? own : all?['en'] as List? ?? const [];
  }

  static bool get isRtl => lang == 'ur';

  /// books_meta.json'u bir kez yükler.
  static Future<Map<String, dynamic>> loadMeta() {
    if (_meta != null) return Future.value(_meta);
    return _loading ??= rootBundle.loadString(_metaPath).then((s) {
      return _meta = json.decode(s) as Map<String, dynamic>;
    }).catchError((Object e) {
      debugPrint('❌ [LearnLanguage] books_meta.json okunamadı: $e');
      _loading = null;
      return _meta = <String, dynamic>{};
    });
  }

  /// Yüklenmişse meta (senkron); yüklenmemişse null.
  static Map<String, dynamic>? get meta => _meta;

  /// Kitap bu dilde gösterilebilir mi? Türkçede hep evet; diğerlerinde denetimden geçmiş olmalı.
  static bool isBookAvailable(String bookId) => isTurkish || _available.contains(bookId);

  static String _pick(Map? texts, String fallback) {
    if (texts == null) return fallback;
    final v = texts[lang] ?? texts['en'] ?? texts['tr'];
    return v is String && v.isNotEmpty ? v : fallback;
  }

  /// Kitabın adı/açıklaması/yazarı ([field]: title, description, author) bu dilde.
  static String bookText(String bookId, String field, String turkish) {
    if (isTurkish) return turkish;
    final book = (_meta?['books'] as Map?)?[bookId] as Map?;
    return _pick(book?[field] as Map?, turkish);
  }

  /// Raf adı bu dilde.
  static String shelfTitle(String shelfId, String turkish) {
    if (isTurkish) return turkish;
    final shelves = _meta?['shelves'] as List?;
    final shelf = shelves?.cast<Map>().where((s) => s['id'] == shelfId).firstOrNull;
    return _pick(shelf?['title'] as Map?, turkish);
  }

  /// Kitabın anlam listesi (full_book.json kelimeleriyle aynı sırada). Türkçede ya da dosya
  /// yoksa/uzunluk tutmazsa null; çağıran Türkçe anlama düşmez, İngilizceyi dener.
  static Future<List<String>?> loadGlosses(String bookId, int expectedLength) async {
    if (isTurkish) return null;
    for (final l in {lang, 'en'}) {
      try {
        final s = await rootBundle.loadString('assets/books/${bookId.toLowerCase()}/gloss_$l.json');
        final list = (json.decode(s)['glosses'] as List).map((e) => '$e').toList();
        if (list.length == expectedLength) return list;
        debugPrint('⚠️ [LearnLanguage] $bookId gloss_$l uzunluk ${list.length} ≠ $expectedLength');
      } catch (_) {
        // dosya yok: sıradaki dili dene
      }
    }
    return null;
  }
}
