import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/data/lang_packs_meta.dart';
import 'package:kavaid/services/emsile_meanings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Emsile (çekim) bölümünde fiil anlamları sözlük dilinde; Türkçe kalmamalı.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // emsile.db: 4819 = كَتَبَ (yazdı; sözlükte fiil maddesi var),
  // 1 = ءَامَنَ (iman etti; bu yazılışla fiil maddesi yok, İngilizce dışında masdarı إِيمَانًا'nın anlamı gelir)
  const ketebe = 4819, amene = 1;

  for (final (lang, write) in [
    ('en', 'write'),
    ('id', 'menulis'),
    ('ms', 'menulis'),
    ('ur', 'لکھنا'),
    ('fr', 'écri'),
    ('bn', 'লেখা'),
  ]) {
    test('$lang: anlamlar o dilde, anlamla arama fiili bulur', () async {
      SharedPreferences.setMockInitialValues({'flutter.meaning_lang': lang});
      await EmbeddedWords.meaningLang();
      final meanings = EmsileMeanings.instance;
      expect(meanings.usesPack, isTrue);
      await meanings.ensureLoaded();

      final ketebeMeanings = meanings.of(ketebe)!;
      expect(ketebeMeanings.join(' ').toLowerCase(), contains(write));
      expect(ketebeMeanings.join(' '), isNot(contains('yazdı')));
      final ameneMeanings = meanings.of(amene)!;
      expect(ameneMeanings, isNotEmpty);
      expect(ameneMeanings.join(' '), isNot(contains('iman etti')));

      expect(meanings.search(write).take(10), contains(ketebe));
    }, skip: langPacks.containsKey(lang) ? false : '$lang paketi daha üretilmedi');
  }

  group('İngilizce anlamlar', () {
    final meanings = EmsileMeanings.instance;
    setUp(() async {
      SharedPreferences.setMockInitialValues({'flutter.meaning_lang': 'en'});
      await EmbeddedWords.meaningLang();
      await meanings.ensureLoaded();
    });

    test('hepsi mastar biçiminde: masdar ("with understanding") ya da çekimli ("he opens") kalmaz', () {
      var count = 0;
      for (var id = 1; id <= 5596; id++) {
        final list = meanings.of(id);
        if (list == null) continue;
        count++;
        expect(list, isNotEmpty, reason: '$id');
        expect(list.toSet().length, list.length, reason: '$id: $list');
        for (final m in list) {
          expect(m, matches(RegExp(r"^to [a-zA-Z]")), reason: '$id');
          expect(m, isNot(matches(RegExp(r'\b(he|she|his|her|him|they|their|was|were)\b'))), reason: '$id');
        }
      }
      expect(count, greaterThanOrEqualTo(5122));
    });

    for (final (id, verb, meaning) in [
      (4649, 'فَهِمَ', 'to understand'), // sözlükte masdarı ve muzarisi var
      (1721, 'بَحَثَ', 'to search for'),
      (4553, 'فَتَحَ', 'to open'),
      (4844, 'كَسَرَ', 'to break'),
      (127, 'أَجْلَسَ', 'to seat'), // sözlükte yalnız أَجْلَسْتُ var
      (598, 'أَقْلَى', 'to fry'), // yalnız masdarı var
      (34, 'أَبَحَّ', 'to become hoarse'), // "his voice became hoarse"
    ]) {
      test('$verb: $meaning', () => expect(meanings.of(id)!.first, meaning));
    }

    test('aramada kelimeyi ilk anlamı olarak taşıyan fiil başta', () {
      expect(meanings.search('understand').first, 4649); // فَهِمَ
      expect(meanings.search('open').take(3), contains(4553)); // فَتَحَ
      expect(meanings.search('to understand').first, 4649);
    });
  });

  test('Türkçe paket kullanmaz', () async {
    SharedPreferences.setMockInitialValues({'flutter.meaning_lang': 'tr'});
    await EmbeddedWords.meaningLang();
    expect(EmsileMeanings.instance.usesPack, isFalse);
  });

  test('Arapça–Arapça: Arapça maddesi olmayan fiiller ve arama için İngilizce paket yüklenir', () async {
    SharedPreferences.setMockInitialValues({'flutter.meaning_lang': 'ar'});
    await EmbeddedWords.meaningLang();
    await EmsileMeanings.instance.ensureLoaded();
    expect(EmsileMeanings.instance.of(ketebe), contains('to write'));
    expect(EmsileMeanings.instance.search('understand').first, 4649);
  });
}
