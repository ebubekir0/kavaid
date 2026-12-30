import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/data/lang_packs_meta.dart';
import 'package:kavaid/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Her sözlük dilinde arama: o dilde yazılan yaygın kelimeler doğru Arapça
/// karşılığı ilk sıralarda bulmalı. Süreler bilgi için yazdırılır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('telefon dili → varsayılan sözlük dili', () {
    expect(EmbeddedWords.defaultFor('tr'), 'tr');
    for (final lang in ['en', 'id', 'ms', 'ur']) {
      expect(EmbeddedWords.defaultFor(lang), lang);
    }
    // Arapça arayüz ve kendi sözlüğü olmayan arayüz dilleri İngilizce sözlükle açılır
    for (final lang in ['ar', 'de', 'ru', 'az', 'uz']) {
      expect(EmbeddedWords.defaultFor(lang), 'en');
    }
    for (final lang in ['fr', 'bn']) {
      expect(EmbeddedWords.defaultFor(lang), langPacks.containsKey(lang) ? lang : 'en');
    }
  });

  // dil -> (sorgu -> ilk 5 sonuçta beklenen başlık)
  const cases = {
    'tr': {'kitap': 'كِتَابٌ', 'su': 'مَاءٍ', 'yazmak': 'كَتَبَ'},
    // Arap kullanıcı İngilizce de yazar Arapça da (harekeli, hemzesiz, ة yerine ه)
    'en': {
      'book': 'كِتَابٌ', 'water': 'مَاءٍ', 'write': 'كَتَبَ', 'School': 'مَدْرَسَةٌ',
      'كتاب': 'كِتَابٌ', 'ماء': 'مَاءٍ', 'كتب': 'كَتَبَ',
      'كِتَابٌ': 'كِتَابٌ', 'انسان': 'إِنْسَانٌ', 'مدرسه': 'مَدْرَسَةٌ',
    },
    'id': {'buku': 'كِتَابٌ', 'air': 'مَاءٍ', 'menulis': 'كَتَبَ'},
    'ms': {'buku': 'كِتَابٌ', 'air': 'مَاءٍ', 'menulis': 'كَتَبَ'},
    // Urduca klavye ک/ی yazar; Arapça başlıkta da aranır
    'ur': {'کتاب': 'كِتَابٌ', 'پانی': 'مَاءٍ', 'لکھنا': 'كَتَبَ'},
    // Fransızca aksansız ve büyük harfle de yazılır
    'fr': {
      'livre': 'كِتَابٌ', 'eau': 'مَاءٍ', 'écrire': 'كَتَبَ', 'ecrire': 'كَتَبَ', 'École': 'مَدْرَسَةٌ',
    },
    'bn': {'বই': 'كِتَابٌ', 'পানি': 'مَاءٍ', 'লেখা': 'كَتَبَ'},
    // Arapça–Arapça: İngilizce yazınca da bulunur
    'ar': {'كتاب': 'كِتَابٌ', 'ماء': 'مَاءٍ', 'كتب': 'كَتَبَ', 'book': 'كِتَابٌ'},
  };

  for (final MapEntry(key: lang, value: queries) in cases.entries) {
    test('$lang: yaygın kelimeler doğru karşılığı bulur', () async {
      SharedPreferences.setMockInitialValues({'flutter.meaning_lang': lang});
      DatabaseService.restartSearch();
      await DatabaseService.ensureSearchCacheReady();

      final times = <String>[];
      for (final MapEntry(key: query, value: expected) in queries.entries) {
        final sw = Stopwatch()..start();
        final results = await DatabaseService.instance.searchWords(query);
        times.add('$query ${sw.elapsedMilliseconds}ms');
        final top = results.take(5).map((w) => w.harekeliKelime).toList();
        expect(top, contains(expected), reason: '$lang "$query" → $top');
        // Temel karşılık ilk sırada (emir kipi ya da mastar önüne geçmesin)
        expect(top.first, expected, reason: '$lang "$query" → $top');
      }
      // ignore: avoid_print
      print('$lang: ${times.join(', ')}');
    }, skip: lang == 'tr' || langPacks.containsKey(lang) ? false : '$lang paketi daha üretilmedi');
  }
}
