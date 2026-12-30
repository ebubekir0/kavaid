import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:kavaid/services/database_service.dart';
import 'package:kavaid/services/dictionary_language.dart';
import 'package:kavaid/services/english_dictionary.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/widgets/english_result_view.dart';
import 'package:kavaid/widgets/search_result_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_plugins.dart';

/// Arapça arayüzde İngilizce arama: madde kartı, karşılıkların sözlük kartları, başka kelimeler.
/// Veriler uygulamanın gerçek sözlüğü ve dizini.
void main() {
  setUpAll(() async {
    await setUpFakePlugins();
    SharedPreferences.setMockInitialValues({EmbeddedWords.meaningLangKey: 'en'});
    await DatabaseService.ensureSearchCacheReady();
  });

  tearDown(() async => LanguageService().changeLanguage('tr'));

  Future<void> useUi(String ui, {String dictionary = 'en'}) async {
    SharedPreferences.setMockInitialValues({EmbeddedWords.meaningLangKey: dictionary});
    await LanguageService().changeLanguage(ui);
    await DictionaryLanguage.load();
  }

  test('yalnız Arapça arayüz + İngilizce sözlük + Latin harfli aramada', () async {
    await useUi('ar');
    expect(await EnglishDictionary.search('book'), isNotNull);
    for (final query in ['كتاب', 'كِتَابٌ', '123', '', 'qwxzv']) {
      expect(await EnglishDictionary.search(query), isNull, reason: query);
    }
    for (final (ui, dictionary) in [('en', 'en'), ('tr', 'tr'), ('tr', 'en'), ('ur', 'ur'), ('ar', 'ur'), ('ar', 'ar')]) {
      await useUi(ui, dictionary: dictionary);
      expect(await EnglishDictionary.search('book'), isNull, reason: '$ui + $dictionary');
    }
  });

  test('madde, örnekler ve karşılıkların kayıtları', () async {
    await useUi('ar');
    final result = (await EnglishDictionary.search('Book'))!;
    final card = result.cards.single;
    expect(card.entry.word, 'book');
    expect(card.formOf, isNull);
    expect(card.examples, isNotEmpty);
    for (final example in card.examples) {
      expect(example.english.toLowerCase(), contains('book'));
      expect(containsArabicLetters(example.arabic), isTrue);
    }
    // Karşılıklar maddedeki sırayla: önce isim, sonra fiil (maddede يَحْجِزُ, kaydı حَجَزَ)
    expect(result.words.values.map((w) => w.harekeliKelime), ['كِتَابٌ', 'حَجَزَ']);
    expect(result.others.map((e) => e.word), isNot(contains('book')));
  });

  test('maddede gösterilen kelime arama sonuçlarında tekrarlanmaz', () async {
    await useUi('ar');
    final result = (await EnglishDictionary.search('book'))!;
    final all = await DatabaseService.instance.searchWords('book');
    final rest = result.without(all);
    expect(all.map((w) => w.harekeliKelime), contains('كِتَابٌ'));
    expect(rest.map((w) => w.harekeliKelime), isNot(contains('كِتَابٌ')));
    expect(rest.length, inInclusiveRange(1, all.length - 1));
  });

  group('ekran', () {
    final spoken = <(String, Object?)>[];

    Future<EnglishResult> show(WidgetTester tester, String query, {ValueChanged<String>? onWord}) async {
      spoken.clear();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async {
        spoken.add((call.method, call.arguments));
        return call.method == 'isLanguageAvailable' ? true : 1;
      });
      addTearDown(() =>
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), null));
      await useUi('ar');
      final result = (await tester.runAsync(() => EnglishDictionary.search(query)))!;
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        locale: LanguageService().uiLocale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: CustomScrollView(slivers: [
            SliverList.list(children: [
              EnglishResultView(
                result: result,
                isDarkMode: false,
                onWord: onWord ?? (_) {},
                cardBuilder: (word, {required key, required open}) =>
                    SearchResultCard(key: key, word: word, initiallyExpanded: open, onTap: () {}),
              ),
            ]),
          ]),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      return result;
    }

    Finder inEntry(Finder f) => find.descendant(of: find.byType(EnglishEntryCard).first, matching: f);

    testWidgets('İngilizce kelime üstte, okunuşu yanında, türler Arapça', (tester) async {
      await show(tester, 'book');
      final head = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.byKey(const ValueKey('english-headword')),
        matching: find.byType(RichText),
        matchRoot: true,
      ));
      expect(head.text.toPlainText(), 'book  /bʊk/');
      expect(head.textDirection, TextDirection.ltr);
      expect(inEntry(find.text('اسم')), findsOneWidget);
      expect(inEntry(find.text('فعل')), findsOneWidget);
      expect(inEntry(find.text('كِتَابٌ')), findsOneWidget);
      expect(inEntry(find.text('يَحْجِزُ')), findsOneWidget);
      // Sözlük kartları maddenin altında
      expect(find.byType(SearchResultCard), findsNWidgets(2));
      expect(tester.getTopLeft(find.byType(SearchResultCard).first).dy,
          greaterThan(tester.getBottomLeft(find.byType(EnglishEntryCard)).dy - 5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('kelime ve örnek cümle İngilizce okunur', (tester) async {
      final result = await show(tester, 'book');
      await tester.tap(find.byKey(const ValueKey('english-speak')));
      await tester.pump(const Duration(seconds: 1));
      expect(spoken, contains(('setLanguage', 'en-US')));
      expect(spoken.last.$1, 'speak');
      expect('${spoken.last.$2}', contains('book'));
      await tester.tap(inEntry(find.byIcon(Icons.volume_up_rounded)).first);
      await tester.pump(const Duration(seconds: 1));
      expect('${spoken.last.$2}', contains(result.cards.single.examples.first.english));
    });

    testWidgets('karşılığa dokununca kelimenin kartı açılır, ikinci kez de', (tester) async {
      await show(tester, 'book');
      expect(find.text('كُتُبٌ'), findsNothing);
      for (var i = 0; i < 2; i++) {
        await tester.tap(inEntry(find.text('كِتَابٌ')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('كُتُبٌ'), findsOneWidget, reason: 'çoğulu açık kartta');
        tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('çekimli arama yalın maddeyi açar ve biçimi söyler', (tester) async {
      await show(tester, 'went');
      expect(find.text('went: صيغة من go'), findsOneWidget);
      expect(inEntry(find.textContaining('يَذْهَبُ')), findsOneWidget);
    });

    testWidgets('başka kelimeye dokununca o aranır', (tester) async {
      String? tapped;
      final result = await show(tester, 'boo', onWord: (w) => tapped = w);
      final other = result.others.firstWhere((e) => e.word == 'book');
      await tester.scrollUntilVisible(find.text(other.word), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('كلمات إنجليزية أخرى'), findsOneWidget);
      await tester.tap(find.text(other.word));
      expect(tapped, 'book');
    });
  });
}

bool containsArabicLetters(String s) => s.contains(RegExp('[ء-ي]'));
