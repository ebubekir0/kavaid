import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/features/questions/dictionary_questions.dart';
import 'package:kavaid/features/questions/question_pills.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/services/database_service.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/services/search_ranking.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Sözlükte denenen soruların payı: normalde on ikide biri. Kelime listesi yeniden üretilince hepsi:
// flutter test --dart-define=SORU_PAY=3 --dart-define=SORU_PARCA=0 (sonra 1 ve 2) test/dictionary_questions_test.dart
const _shards = int.fromEnvironment('SORU_PAY', defaultValue: 12);
const _shard = int.fromEnvironment('SORU_PARCA');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var now = DateTime(2026, 12, 26, 9);
  WordModel word(String w, String? meaning) => WordModel(
    kelime: w,
    harekeliKelime: w,
    anlam: meaning,
    ornekCumleler: const [
      {'arapcaCümle': 'فَتَحَ الْوَلَدُ الْبَابَ.', 'turkceAnlam': 'Çocuk kapıyı açtı.'},
    ],
    bulunduMu: true,
  );
  DictionaryQuestions source({String? meaning = 'okul, mektep'}) =>
      DictionaryQuestions(lookUp: (w) async => word(w, meaning), now: () => now);
  List<(QuestionKind, String)> ids(List<DictionaryQuestion> list) => [for (final q in list) (q.kind, q.arabic)];

  setUp(() {
    now = DateTime(2026, 12, 26, 9);
    SharedPreferences.setMockInitialValues({});
  });

  test('Üç soru üç ayrı gruptan gelir, bir kelime iki kez geçmez', () async {
    final questions = source();
    for (var i = 0; i < 40; i++) {
      final list = await questions.renew();
      expect(list.map((q) => q.word).toSet(), hasLength(3));
      for (final (group, q) in list.indexed) {
        expect(QuestionKind.groups[group], contains(q.kind));
      }
    }
  });

  test('Bütün çeşitler gruplarda bir kez, harf-i cer iki kez yer alır', () {
    expect(QuestionKind.groups.expand((g) => g), unorderedEquals([...QuestionKind.values, QuestionKind.preposition]));
  });

  test('Harf-i cer sorusu ikinci yenilemede çıkar ve iki kat sık sorulur', () async {
    final questions = source();
    final rounds = [for (var i = 0; i < 22; i++) (await questions.renew()).map((q) => q.kind).toList()];
    expect(rounds[1], contains(QuestionKind.preposition));
    expect(rounds.where((r) => r.contains(QuestionKind.preposition)), hasLength(4));
  });

  test('Arapça arayüz ve İngilizce sözlük: bütün çeşitler sorulur, İngilizce karşılık Arapça soruda geçer', () async {
    addTearDown(() async {
      await LanguageService().changeLanguage('tr');
      await EmbeddedWords.setMeaningLang('tr');
    });
    await LanguageService().changeLanguage('ar');
    await EmbeddedWords.setMeaningLang('en');
    final questions = DictionaryQuestions(
      lookUp: (w) async => word(w, 'to write, to record||إِلَى=to write to'),
      now: () => now,
    );
    final asked = <QuestionKind>{};
    final reversed = <String>[];
    for (var i = 0; i < 60; i++) {
      for (final q in await questions.renew()) {
        asked.add(q.kind);
        if (q.kind == QuestionKind.reverse) reversed.add(q.text(l10n));
      }
    }
    expect(reversed, isNotEmpty);
    expect(reversed.toSet().single.replaceAll(RegExp('[\u2066-\u2069]'), ''), 'كيف نقول «to write» بالعربية؟');
    // Cümlesi bu denemede bulunamayan soru aynı cümlenin anlamını sorar
    expect(asked, containsAll(QuestionKind.values.where((k) => k != QuestionKind.sentenceReverse)));
  });

  test('sağdan sola arayüzde İngilizce karşılık kendi yönünde ayrı tutulur', () async {
    addTearDown(() => LanguageService().changeLanguage('tr'));
    const question = DictionaryQuestion(
      QuestionKind.sentenceReverse,
      'مَا اسْمُكَ؟',
      shown: 'مَا اسْمُكَ؟',
      query: 'مَا اسْمُكَ؟',
      meaning: 'What is your name?',
    );
    await LanguageService().changeLanguage('ar');
    expect(question.text(l10n), 'كيف نقول «\u2066What is your name?\u2069» بالعربية؟');
    for (final ui in ['en', 'tr']) {
      await LanguageService().changeLanguage(ui);
      expect(question.text(l10n), contains('What is your name?'));
      expect(question.text(l10n), isNot(contains('\u2066')), reason: ui);
    }
  });

  test('Arapça–Arapça sözlükte cevabı çeviri olan sorular sorulmaz, harf-i cer sorulur', () async {
    addTearDown(() async {
      await LanguageService().changeLanguage('tr');
      await EmbeddedWords.setMeaningLang('tr');
    });
    await LanguageService().changeLanguage('ar');
    await EmbeddedWords.setMeaningLang('ar');
    final questions = source();
    final asked = <QuestionKind>{};
    for (var i = 0; i < 22; i++) {
      asked.addAll((await questions.renew()).map((q) => q.kind));
    }
    expect(asked, containsAll([QuestionKind.meaning, QuestionKind.preposition]));
    for (final kind in asked) {
      expect(kind.needsTranslation, isFalse, reason: '$kind');
    }
  });

  test('Arapça arayüzde Türkçe ya da Urduca sözlük seçiliyse soruda çeviri gösterilmez', () async {
    addTearDown(() async {
      await LanguageService().changeLanguage('tr');
      await EmbeddedWords.setMeaningLang('tr');
    });
    await LanguageService().changeLanguage('ar');
    for (final dictionary in ['tr', 'ur']) {
      SharedPreferences.setMockInitialValues({});
      await EmbeddedWords.setMeaningLang(dictionary);
      final questions = source();
      for (var i = 0; i < 12; i++) {
        for (final q in await questions.renew()) {
          expect(q.kind.showsTranslation, isFalse, reason: '$dictionary ${q.text(l10n)}');
        }
      }
    }
  });

  test('Geliş gidişte ve uygulama yeniden açılınca sorular aynı kalır; Yenile ya da 4 saat değiştirir', () async {
    final questions = source();
    final first = await questions.current();
    now = now.add(const Duration(hours: 3, minutes: 59));
    expect(await questions.current(), same(first));
    expect(ids(await source().current()), ids(first));

    final renewed = await questions.renew();
    expect(ids(renewed).toSet().intersection(ids(first).toSet()), isEmpty);
    expect(await questions.current(), same(renewed));
    expect(ids(await source().current()), ids(renewed), reason: 'Yenilenen sorular saklanır');

    now = now.add(DictionaryQuestions.lifetime);
    expect(ids(await questions.current()).toSet().intersection(ids(renewed).toSet()), isEmpty);
  });

  test('400 yenilemede hiçbir soru yinelenmez', () async {
    final questions = source();
    final seen = <(QuestionKind, String)>{};
    for (var i = 0; i < 400; i++) {
      for (final q in await questions.renew()) {
        // Çevirisi bulunamayan sorular da bu ikisine düşer
        if (q.kind == QuestionKind.meaning || q.kind == QuestionKind.sentenceMeaning) continue;
        expect(seen.add((q.kind, q.arabic)), isTrue, reason: '$i. yenileme: ${q.kind} ${q.arabic}');
      }
    }
  });

  test('Arayüz dili değişince sorular yenilenir; sözlüğü başka dilde olana çeviri gösterilmez', () async {
    final language = LanguageService();
    addTearDown(() => language.changeLanguage('tr'));
    final questions = source();
    await language.changeLanguage('tr');
    final turkish = await questions.current();
    for (final code in ['de', 'fr', 'ru', 'uz', 'az', 'bn']) {
      await language.changeLanguage(code);
      expect(questions.ready, isEmpty);
      expect(await questions.current(), isNot(same(turkish)));
      for (var i = 0; i < 12; i++) {
        for (final q in await questions.renew()) {
          expect(q.kind.showsTranslation, isFalse, reason: '$code ${q.text(l10n)}');
        }
      }
    }
  });

  test('Çeviri yoksa ya da uzunsa anlamdan sorulmaz', () async {
    for (final meaning in [null, '', 'bir işi yapmak için gereken bütün şeyler']) {
      SharedPreferences.setMockInitialValues({});
      final questions = source(meaning: meaning);
      for (var i = 0; i < 12; i++) {
        expect((await questions.renew()).map((q) => q.kind), isNot(contains(QuestionKind.reverse)));
      }
    }
  });

  test('Her dilde her soru çeşidi Arapçanın yerini gösterir', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final t = lookupAppLocalizations(locale);
      for (final kind in QuestionKind.values) {
        final q = DictionaryQuestion(kind, 'كِتَابٌ', meaning: 'kitap');
        final reverse = kind == QuestionKind.reverse || kind == QuestionKind.sentenceReverse;
        expect(DictionaryQuestion.slot.allMatches(q.template(t)), hasLength(reverse ? 0 : 1), reason: '$locale $kind');
        expect(q.text(t), contains(reverse ? 'kitap' : 'كِتَابٌ'));
      }
    }
  });

  test('Sorular sözlükte ilk sırada kendi kartını, kök soruları kök listesini bulur; cevap kartta yazar', () async {
    await DatabaseService.ensureSearchCacheReady();
    final all = (await source().pools()).values.expand((pool) => pool).toList();
    final byQuery = <String, List<DictionaryQuestion>>{};
    for (final q in all) {
      byQuery.putIfAbsent(q.query, () => []).add(q);
    }
    final wrong = <String>[];
    for (final (index, MapEntry(key: query, value: questions)) in byQuery.entries.indexed) {
      if (index % _shards != _shard) continue;
      final ranked = await DatabaseService.instance.searchWordsRanked(query);
      final types = {for (final r in ranked) r.word: r.matchType};
      final shown = groupSearchResults([for (final r in ranked) r.word], (w) => types[w]);
      if (!questions.first.opensCard) {
        if (shown.length < 4) wrong.add(query);
        continue;
      }
      final card = shown.firstOrNull;
      if (card is! WordModel || card.harekeliKelime != query) {
        wrong.add(query);
        continue;
      }
      final verb = card.fiilCekimler ?? const {};
      final sentences = [for (final o in card.ornekCumleler!) '${o['arapcaCumle'] ?? o['arapcaCümle']}'];
      for (final q in questions) {
        final ok = switch (q.kind) {
          QuestionKind.singular => '${card.dilbilgiselOzellikler!['cogulForm']}'.contains(q.arabic),
          QuestionKind.pastOf => verb['muzariForm'] == q.arabic,
          QuestionKind.verbOf => verb['mastarForm'] == q.arabic,
          QuestionKind.imperative || QuestionKind.conjugation => '${verb['emirForm']}'.isNotEmpty,
          QuestionKind.preposition || QuestionKind.phrase => card.harfiCerler.isNotEmpty,
          QuestionKind.sentenceMeaning || QuestionKind.sentenceReverse => sentences.any((s) => s.contains(q.arabic)),
          _ => true,
        };
        if (!ok) wrong.add('${q.kind.name} ${q.arabic}');
      }
    }
    expect(wrong, isEmpty);
  });

  test('Örnek cümlesi bozuk tek kayıt aramayı boşa düşürmez', () async {
    final found = await DatabaseService.instance.searchWords('neşter');
    expect(found.map((w) => w.harekeliKelime), contains('مِبْضَعٌ'));
  });

  group('Haplar', () {
    late DictionaryQuestions questions;
    DictionaryQuestion? asked;

    Future<void> open(WidgetTester tester, {double textScale = 1}) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          child: Scaffold(
            body: SingleChildScrollView(
              child: QuestionPills(isDarkMode: false, onAsk: (q) => asked = q, source: questions),
            ),
          ),
        ),
      ),
    );

    // Haplar; Yenile düğmesi sayılmaz.
    final pills = find.byWidgetPredicate((w) => w is InkWell && w.customBorder is StadiumBorder && w.child is Container);
    List<double> fades(WidgetTester tester) => [
      for (final f in tester.widgetList<FadeTransition>(
        find.descendant(of: find.byType(QuestionPills), matching: find.byType(FadeTransition)),
      ))
        f.opacity.value,
    ];

    testWidgets('Yenile yeni soruları yukarıdan aşağı belirterek getirir; dönüşte aynı kalır', (tester) async {
      questions = source();
      await tester.runAsync(questions.current);
      final first = questions.ready;
      await open(tester);
      expect(pills, findsNWidgets(3));
      expect(fades(tester), everyElement(1), reason: 'Hazır sorular dönüşte animasyonsuz durur');
      await tester.tap(pills.first);
      expect(asked, same(first.first));

      await tester.tap(find.text(l10n.soruYenile));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(questions.ready, isNot(same(first)));
      final [top, middle, bottom] = fades(tester);
      expect(top, greaterThan(middle));
      expect(middle, greaterThan(bottom));
      await tester.pumpAndSettle();
      expect(fades(tester), everyElement(1));

      final renewed = questions.ready;
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await tester.tap(pills.last);
      expect(asked, same(renewed.last), reason: 'Sekme değişip dönünce yenilenmez');
    });

    testWidgets('Büyük yazıda ve dar ekranda taşmaz', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      questions = source();
      await tester.runAsync(questions.current);
      await open(tester, textScale: 1.6);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
