import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/services/english_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// İngilizce–Arapça dizin (tool/i18n/build_en_index.py üretir). Dizin sözlük kayıtlarını sıra
/// numarasıyla gösterir: sözlük verisi değişip dizin yeniden üretilmezse bu testler düşer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late EnglishIndex index;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'flutter.meaning_lang': 'en'});
    index = EnglishIndex.decode(File(EnglishIndex.asset).readAsBytesSync(), EnglishIndex.dictionaryVersion)!;
  });

  List<String> found(String query) => [for (final m in index.find(query)) m.entry.word];
  // Şedde ile harekenin yazılış sırası görünüşü değiştirmez
  String marksSorted(String s) =>
      s.replaceAllMapped(RegExp('[\u064B-\u0652]+'), (m) => (m[0]!.split('')..sort()).join());
  List<String> arabic(String query, [String? type]) => [
        for (final g in index.find(query).first.entry.groups)
          if (type == null || g.type == type) ...g.items.map((i) => i.text),
      ];

  test('başka sözlük sürümünün dizini kullanılmaz', () {
    expect(EnglishIndex.decode(File(EnglishIndex.asset).readAsBytesSync(), 'eski_en_surum'), isNull);
  });

  test('sürüm, sözlüğün sürümüyle aynı yazılır', () async {
    expect(EnglishIndex.dictionaryVersion, await EmbeddedWords.currentVersion());
  });

  test('her karşılık ve örnek sözlükte gösterdiği kayıtta', () async {
    final words = await EmbeddedWords.load();
    // Karttaki yazılış sade hâldir (el- takısı, son hareke, şedde sırası); harfler kaydınkiyle aynı olmalı
    String letters(String s) => s
        .replaceAll(RegExp('[ً-ْٰـ]'), '')
        .replaceAll('ٱ', 'ا')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll(RegExp('[ؤئ]'), 'ء')
        .replaceFirst(RegExp('^ال'), '')
        .replaceFirst(RegExp(r'ينا?$'), 'ون'); // kayıt مُسْلِمِينَ, kart مُسْلِمُونَ
    // يَنْظُرُ إِلَى: fiilin ardındaki harf-i cer kaydın başlığında değil, harf-i cer bilgisindedir
    final harf = RegExp(' (?:بِـ|لِـ|عَلَى|إِلَى|عَنْ|مِنْ|فِي|مَعَ|بَيْنَ|حَوْلَ|ضِدَّ)\$');
    var entries = 0, examples = 0;
    final wrong = <String>[];
    for (final entry in index.entries) {
      entries++;
      expect(entry.groups, isNotEmpty, reason: entry.word);
      for (final item in entry.groups.expand((g) => g.items)) {
        expect(item.text.trim(), isNotEmpty, reason: entry.word);
        final record = item.record;
        if (record == null) continue;
        final word = words[record];
        final spellings = [
          word['harekeliKelime'],
          word['kelime'],
          (word['dilbilgiselOzellikler'] as Map?)?['cogulForm'],
          ...?(word['fiilCekimler'] as Map?)?.values,
        ].nonNulls.expand((s) => '$s'.split(RegExp('[،,/ ]+'))).map(letters);
        final text = entry.groups.any((g) => (g.type == 'v' || g.type == 'a') && g.items.contains(item))
            ? item.text.replaceFirst(harf, '')
            : item.text;
        final same = text.split(' ').map(letters).every((w) => spellings.any((s) => s == w || s.contains(w)));
        if (!same) wrong.add('${entry.word}: ${item.text} ≠ ${word['harekeliKelime']} ($record)');
      }
      for (final x in entry.examples) {
        examples++;
        final example = (words[x.record]['ornekCumleler'] as List)[x.index] as Map;
        expect('${example['turkceCeviri']}'.trim(), isNotEmpty, reason: entry.word);
        expect('${example['arapcaCumle']}'.trim(), isNotEmpty, reason: entry.word);
      }
    }
    expect(wrong, isEmpty);
    expect(entries, greaterThan(15000));
    expect(examples, greaterThan(10000));
  });

  test('edatlı fiil, Arapça fiilin aldığı harf-i cerle', () {
    const expected = {
      'look at': 'يَنْظُرُ إِلَى', 'listen to': 'يَسْتَمِعُ إِلَى', 'wait for': 'يَنْتَظِرُ', 'search for': 'يَبْحَثُ عَنْ',
      'depend on': 'يَعْتَمِدُ عَلَى', 'believe in': 'يُؤْمِنُ بِـ', 'suffer from': 'يُعَانِي مِنْ', 'go to': 'يَذْهَبُ إِلَى',
      'come from': 'يَأْتِي مِنْ', 'sit down': 'يَجْلِسُ', 'talk about': 'يَتَحَدَّثُ عَنْ', 'agree with': 'يَتَّفِقُ مَعَ',
    };
    expect({for (final q in expected.keys) q: marksSorted(arabic(q, 'v').first)},
        expected.map((k, v) => MapEntry(k, marksSorted(v))));
    // Çekimlisi öbeğin kendisini, maddesi olmayan edatlı biçim fiilin maddesini açar
    expect(found('looking at'), ['look at']);
    expect(found('impose on'), ['impose']);
    expect(found('kind of'), isEmpty);
  });

  test('sık aranan kelimeler: doğru karşılık başta', () {
    const expected = {
      'book': 'كِتَابٌ', 'water': 'مَاءٌ', 'house': 'بَيْتٌ', 'school': 'مَدْرَسَةٌ', 'airport': 'مَطَارٌ',
      'key': 'مِفْتَاحٌ', 'window': 'نَافِذَةٌ', 'doctor': 'طَبِيبٌ', 'car': 'سَيَّارَةٌ', 'man': 'رَجُلٌ',
      'good': 'جَيِّدٌ', 'big': 'كَبِيرٌ', 'beautiful': 'جَمِيلٌ', 'now': 'الْآنَ',
      'write': 'يَكْتُبُ', 'eat': 'يَأْكُلُ', 'go': 'يَذْهَبُ', 'see': 'يَرَى', 'I': 'أَنَا',
    };
    for (final MapEntry(key: english, value: word) in expected.entries) {
      expect(marksSorted(arabic(english).first), marksSorted(word), reason: english);
    }
  });

  test('fiil şimdiki zamanla verilir, tür kümeleri ayrıdır', () {
    expect(arabic('book', 'n'), ['كِتَابٌ']);
    expect(arabic('book', 'v'), ['يَحْجِزُ']);
    expect(arabic('light', 'n').first, 'ضَوْءٌ');
    expect(arabic('light', 'a').first, 'خَفِيفٌ');
  });

  test('çekimli biçim yalın hâlini de açar', () {
    const expected = {
      // düzensiz
      'went': ['go'], 'children': ['children', 'child'], 'saw': ['see', 'saw'], 'better': ['better', 'good'],
      // kurallı
      'books': ['books', 'book'], 'boxes': ['box'], 'stopped': ['stop'], 'hoping': ['hope'], 'running': ['running', 'run'],
      'biggest': ['big'], 'writes': ['write'], 'building': ['building', 'build'],
      // yazım farkı
      'colour': ['color'], 'colours': ['colors', 'color'], 'honoured': ['honor'], 'travelled': ['travel'],
    };
    for (final MapEntry(key: typed, value: words) in expected.entries) {
      expect(found(typed), words, reason: typed);
    }
    // Yalın maddede hangi biçimin arandığı söylenir; yazım farkında söylenmez
    expect([for (final m in index.find('building')) m.formOf], [null, 'building']);
    expect(index.find('Went').single.formOf, 'went');
    expect(index.find('colour').single.formOf, isNull);
  });

  test('to / a / the ile yazılınca o tür başta', () {
    expect(index.find('to book').first.entry.groups.map((g) => g.type), ['v', 'n']);
    expect(index.find('the book').first.entry.groups.map((g) => g.type), ['n', 'v']);
    expect(found('  The  House. '), ['house']);
    expect(found('kitab'), isEmpty);
    expect(found(''), isEmpty);
  });

  test('aynı harflerle başlayan başka kelimeler, yaygın olan önce', () {
    final words = [for (final e in index.startingWith('Schoo', limit: 3)) e.word];
    expect(words.first, 'school');
    expect(index.startingWith('book', limit: 6, except: ['book']).map((e) => e.word), isNot(contains('book')));
    expect(index.startingWith('boo', limit: 30).map((e) => e.word), allOf(contains('bookstore'), isNot(contains('books'))));
    expect(index.startingWith('zzz', limit: 6), isEmpty);
    expect(index.startingWith('', limit: 6), isEmpty);
  });

  test('okunuş: yaygın kelimelerde var, türe göre değişen ayrı yazılır', () {
    expect(index.find('book').first.entry.ipa, 'bʊk');
    final record = index.find('record').first.entry;
    expect({record.ipa, ...record.groups.map((g) => g.ipa)}, containsAll(['rəˈkɔːrd', 'ˈrekərd']));
  });
}
