import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/data/lang_packs_meta.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, dynamic>> kitapIn(String lang) async {
    SharedPreferences.setMockInitialValues({'flutter.meaning_lang': lang});
    final words = await EmbeddedWords.load();
    expect(words.length, embeddedWordsCount);
    return words.firstWhere((w) => w['harekeliKelime'] == 'كِتَابٌ');
  }

  test('Türkçe: temel veri değişmez', () async {
    final w = await kitapIn('tr');
    expect(w['anlam'] as String, contains('kitap'));
  });

  for (final (lang, expected) in [('en', 'book'), ('id', 'buku'), ('ms', 'buku'), ('ur', 'کتاب'), ('fr', 'livre'), ('bn', 'বই')]) {
    test('$lang: anlam ve örnek çevirileri o dilde', () async {
      final w = await kitapIn(lang);
      expect((w['anlam'] as String).toLowerCase(), contains(expected));
      final examples = (w['ornekCumleler'] as List).cast<Map>();
      expect(examples, isNotEmpty);
      expect(examples.first['turkceCeviri'], isNot(contains('kitap')));
      expect(examples.first['arapcaCumle'], isNotEmpty);
    }, skip: langPacks.containsKey(lang) ? false : '$lang paketi daha üretilmedi');
  }

  test('Arapça–Arapça sözlük yok: dil listesinde, pakette ve oyunda Arapça bulunmaz', () {
    expect(
      EmbeddedWords.availableLangs,
      ['tr', 'en', 'id', 'ms', 'ur', for (final l in ['fr', 'bn']) if (langPacks.containsKey(l)) l],
    );
    expect(langPacks.keys, isNot(contains('ar')));
    expect(File('assets/data/lang/ar.json.xz').existsSync(), isFalse);
    expect(File('assets/data/oyun/ar.json').existsSync(), isFalse);
  });

  test('Kaldırılan ar kayıtlıysa sözlük İngilizcesiyle aynıdır, Arapça madde eklenmez', () async {
    final w = await kitapIn('ar');
    expect(w, await kitapIn('en'));
    expect((w['dilbilgiselOzellikler'] as Map).keys, isNot(contains('arDef')));
  });

  test('Dil paketi kayıt sırasını, id ve Arapça alanları değiştirmez', () async {
    SharedPreferences.setMockInitialValues({'flutter.meaning_lang': 'tr'});
    final base = await EmbeddedWords.load();
    SharedPreferences.setMockInitialValues({'flutter.meaning_lang': 'en'});
    final english = await EmbeddedWords.load();
    expect(english.length, base.length);
    for (var i = 0; i < base.length; i++) {
      final a = {...base[i]}..remove('anlam')..remove('ornekCumleler');
      final b = {...english[i]}..remove('anlam')..remove('ornekCumleler');
      expect('$b', '$a', reason: '$i. kayıt');
    }
  });

  test('her dilin veri sürümü farklı', () async {
    final versions = <String>{};
    for (final lang in EmbeddedWords.availableLangs) {
      SharedPreferences.setMockInitialValues({'flutter.meaning_lang': lang});
      versions.add(await EmbeddedWords.currentVersion());
    }
    expect(versions.length, EmbeddedWords.availableLangs.length);
  });
}
