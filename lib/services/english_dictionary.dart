import 'package:flutter/foundation.dart';

import '../data/embedded_words.dart';
import '../models/word_model.dart';
import 'database_service.dart';
import 'english_index.dart';
import 'language_service.dart';
import 'search_ranking.dart';

/// Örnek cümle: İngilizcesi ve Arapçası.
typedef EnglishExample = ({String english, String arabic});

/// Gösterilecek İngilizce madde ([EnglishMatch]) ve örnekleri.
typedef EnglishCard = ({EnglishEntry entry, List<EnglishExample> examples, String? formOf});

/// İngilizce aramanın sonucu.
@immutable
class EnglishResult {
  const EnglishResult({required this.cards, required this.words, required this.others});

  final List<EnglishCard> cards;

  /// Maddelerdeki karşılıkların sözlük kayıtları, maddedeki sırayla: kayıt numarası → kelime.
  final Map<int, WordModel> words;

  /// Aranan yazıyla başlayan başka İngilizce kelimeler.
  final List<EnglishEntry> others;

  bool get isEmpty => cards.isEmpty && others.isEmpty;

  /// [results] içinden bu maddede zaten gösterilmeyenler.
  List<WordModel> without(List<WordModel> results) {
    final shown = {for (final w in words.values) ..._keysOf(w)};
    return [
      for (final w in results)
        if (!_keysOf(w).any(shown.contains)) w,
    ];
  }

  static List<String> _keysOf(WordModel word) => [
        (word.harekeliKelime ?? word.kelime).trim(),
        if (nounLemmaKey(word) case final key?) 'l:$key',
      ];
}

/// Arapça arayüzde İngilizce arama: İngilizce kelime madde başı olur, altında türüne göre Arapça
/// karşılıkları ve örnekleri gelir. Arapça aramada ve diğer arayüz dillerinde kullanılmaz.
class EnglishDictionary {
  EnglishDictionary._();

  static const _maxOthers = 6;

  static bool get active =>
      LanguageService().uiLocale.languageCode == 'ar' && EmbeddedWords.currentLang == 'en';

  /// İlk aramada beklenmesin diye dizini önceden açar.
  static void warmUp() {
    if (active) EnglishIndex.load();
  }

  /// Uygulanmıyorsa (Arapça yazı, başka dil) ya da hiçbir madde yoksa null.
  static Future<EnglishResult?> search(String query) async {
    if (!active || containsArabic(query) || !query.contains(RegExp('[A-Za-z]'))) return null;
    try {
      return await _search(query);
    } catch (e) {
      debugPrint('❌ EnglishDictionary: $e'); // Sözlük araması bundan etkilenmesin
      return null;
    }
  }

  static Future<EnglishResult?> _search(String query) async {
    final index = await EnglishIndex.load();
    if (index == null) return null;

    final matches = index.find(query);
    final entries = [for (final m in matches) m.entry];
    final equivalents = {
      for (final e in entries)
        for (final g in e.groups)
          for (final item in g.items) ?item.record,
    };
    final records = {
      ...equivalents,
      for (final e in entries)
        for (final x in e.examples) x.record,
    }.toList();
    final words = Map.fromIterables(records, await DatabaseService.instance.wordsAt(records));

    final result = EnglishResult(
      cards: [
        for (final m in matches)
          (
            entry: m.entry,
            examples: [for (final x in m.entry.examples) ?_example(words[x.record], x.index)],
            formOf: m.formOf,
          ),
      ],
      words: {for (final i in equivalents) i: ?words[i]},
      others: index.startingWith(query, limit: _maxOthers, except: entries.map((e) => e.word)),
    );
    return result.isEmpty ? null : result;
  }

  static EnglishExample? _example(WordModel? word, int index) {
    final examples = word?.ornekCumleler ?? const [];
    if (index >= examples.length) return null;
    final english = examples[index]['turkceCeviri'], arabic = examples[index]['arapcaCumle'];
    return english is String && arabic is String ? (english: english, arabic: arabic) : null;
  }
}
