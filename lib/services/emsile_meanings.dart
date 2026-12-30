import 'dart:convert';
import 'dart:isolate';

import 'package:archive/archive.dart' show XZDecoder;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/embedded_words.dart';
import 'search_ranking.dart' show containsArabic, foldLatin, normalizeArabic;

/// Emsile (çekim) bölümündeki fiil anlamları sözlük dilinde.
///
/// emsile.db'deki anlamlar Türkçe. Türkçe dışındaki sözlük dillerinde
/// `assets/data/lang/emsile_<dil>.json.xz` kullanılır: anlam o dilin sözlüğünde aynı
/// fiilin (yoksa masdarının ya da muzarisinin) maddesinden gelir, kartla aynıdır; İngilizcede
/// hep mastar biçimindedir ("to open"). Maddesi olmayan fiilde boş kalır
/// (tool/i18n/build_emsile_packs.py).
/// Kendi sözlüğü olmayan arayüz dilleri (Arapça dahil) İngilizce sözlükle açıldığı için
/// İngilizceyi görür. Arapça–Arapça'da anlam fiilin Arapça maddesinden gelir (EmsileView);
/// İngilizce paket maddesi olmayan fiiller ve İngilizce arama içindir.
class EmsileMeanings {
  EmsileMeanings._();

  static final EmsileMeanings instance = EmsileMeanings._();

  static const _langs = {'en', 'id', 'ms', 'ur', 'fr', 'bn'};

  /// Paket yüklenince artar; görünüm yeniden çizilir.
  final ValueNotifier<int> version = ValueNotifier(0);

  String? _lang;
  Map<int, List<String>> _byId = const {};
  Map<int, String> _folded = const {};
  Future<void>? _loading;

  /// Geçerli sözlük dilinin paketi.
  static String get _currentPack {
    final lang = EmbeddedWords.currentLang;
    return lang == 'ar' ? 'en' : lang;
  }

  /// Bu sözlük dilinde çekim anlamları paketten mi gelir?
  bool get usesPack => _langs.contains(_currentPack);

  /// Geçerli sözlük dilinin paketi yüklü değilse yükler (aynı anda bir kez).
  Future<void> ensureLoaded() {
    final lang = _currentPack;
    if (!_langs.contains(lang) || lang == _lang) return Future.value();
    return _loading ??= _load(lang).whenComplete(() => _loading = null);
  }

  Future<void> _load(String lang) async {
    try {
      final data = await rootBundle.load('assets/data/lang/emsile_$lang.json.xz');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final parsed = await Isolate.run(() => _decode(bytes));
      if (_currentPack != lang) return;
      _byId = parsed.$1;
      _folded = parsed.$2;
      _lang = lang;
      version.value++;
    } catch (e) {
      debugPrint('EmsileMeanings: $lang yüklenemedi: $e');
    }
  }

  static (Map<int, List<String>>, Map<int, String>) _decode(Uint8List xz) {
    final map = jsonDecode(utf8.decode(XZDecoder().decodeBytes(xz))) as Map<String, dynamic>;
    final byId = <int, List<String>>{};
    final folded = <int, String>{};
    for (final MapEntry(:key, :value) in map.entries) {
      final id = int.parse(key);
      final meanings = [for (final m in value as List) m.toString()];
      byId[id] = meanings;
      folded[id] = meanings.map(_fold).join('\n');
    }
    return (byId, folded);
  }

  static String _fold(String text) =>
      containsArabic(text) ? normalizeArabic(text) : foldLatin(text);

  /// Fiilin anlamları; paket yüklü değilse ya da fiil pakette yoksa null.
  List<String>? of(int id) => _lang == _currentPack ? _byId[id] : null;

  /// Anlamında [query] geçen fiiller, en iyi eşleşme başta: anlamın kendisi,
  /// anlamın başı, bir kelimenin başı, içinde geçen. Eşitlikte fiilin ilk anlamı öne geçer:
  /// "understand" önce فَهِمَ, sonra bunu üçüncü anlamı olarak taşıyan أَبْصَرَ.
  List<int> search(String query, {int limit = 300}) {
    if (_lang != _currentPack) return const [];
    final q = _fold(query.trim());
    if (q.isEmpty) return const [];
    final ranked = <(int, int, int)>[];
    for (final MapEntry(key: id, value: text) in _folded.entries) {
      if (!text.contains(q)) continue;
      var best = 4, position = 0;
      for (final (i, m) in text.split('\n').indexed) {
        if (!m.contains(q)) continue;
        final part = m.startsWith('to ') && !q.startsWith('to ') ? m.substring(3) : m;
        final r = part == q
            ? 0
            : part.startsWith(q)
                ? 1
                : (part.contains(' $q') ? 2 : 3);
        if (r < best) (best, position) = (r, i);
      }
      ranked.add((best, position, id));
    }
    ranked.sort((a, b) {
      if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
      return a.$2 != b.$2 ? a.$2.compareTo(b.$2) : a.$3.compareTo(b.$3);
    });
    return [for (final r in ranked.take(limit)) r.$3];
  }
}
