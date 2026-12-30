import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/services/dictionary_language.dart';
import 'package:kavaid/services/arabic_definitions.dart';
import 'package:kavaid/services/emsile_meanings.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/widgets/ai_chat_sheet.dart';
import 'package:kavaid/widgets/emsile_view.dart';
import 'package:kavaid/widgets/search_result_card.dart';
import 'package:kavaid/widgets/search_result_card_parts.dart' show arabicDisplay;
import 'package:kavaid/widgets/word_share_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_plugins.dart';

/// Arapça arayüzün sözlüğü Arapça–İngilizce: İngilizce yazılar sağdan sola ekranda da kendi
/// yönünde (soldan sağa) ve kelimenin altında durur. Kelimeler uygulamanın gerçek verisinden.
void main() {
  setUpAll(setUpFakePlugins);

  tearDown(() async => LanguageService().changeLanguage('tr'));

  /// Arayüz dilini seçer; sözlük dili seçilmemiş kullanıcıda ondan gelir.
  Future<void> useUi(WidgetTester tester, String ui, {String? dictionary}) async {
    SharedPreferences.setMockInitialValues({
      EmbeddedWords.meaningLangKey: ?dictionary,
      if (dictionary != null) 'meaning_lang_explicit': true,
    });
    await LanguageService().changeLanguage(ui);
    await DictionaryLanguage.load();
  }

  Future<WordModel> word(WidgetTester tester, String headword) async {
    final words = (await tester.runAsync(EmbeddedWords.load))!;
    return WordModel.fromJson(words.firstWhere((w) => w['harekeliKelime'] == headword));
  }

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: LanguageService().uiLocale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: child),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  /// Metnin ilk harfinin solu ve son harfinin sağı (ekranda).
  (double, double) ends(WidgetTester tester, Finder text) {
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText), matchRoot: true),
    );
    final length = paragraph.text.toPlainText().length;
    Rect letter(int i) =>
        paragraph.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).first.toRect();
    double x(double dx) => paragraph.localToGlobal(Offset(dx, 0)).dx;
    return (x(letter(0).left), x(letter(length - 1).right));
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  group('kelime kartı', () {
    testWidgets('Arapça arayüz: İngilizce anlam ve çevrili örnekler, soldan sağa ve sağa yaslı', (tester) async {
      await useUi(tester, 'ar');
      expect(EmbeddedWords.currentLang, 'en');
      final kitab = await word(tester, 'كِتَابٌ');
      await pump(tester, SearchResultCard(word: kitab, onTap: () {}, initiallyExpanded: true));

      expect(find.text('اسم'), findsOneWidget); // kelime türü arayüz dilinde
      expect(find.text('كُتُبٌ'), findsOneWidget);

      final headword = tester.getTopRight(find.text('كِتَابٌ')).dx;
      final meaning = rich('book, letter, writing');
      final (start, end) = ends(tester, meaning);
      expect(start, lessThan(end));
      expect(end, closeTo(headword, 1), reason: 'anlam kelimenin altında, sağa yaslı');

      // Örnek cümle ve İngilizce çevirisi; noktası cümlenin sonunda (sağda)
      expect(find.text('قَرَأْتُ كِتَابًا مُفِيدًا.'), findsOneWidget);
      final translation = find.text('I read a useful book.');
      final (first, last) = ends(tester, translation);
      expect(first, lessThan(last));
      expect(last, closeTo(tester.getTopRight(find.text('قَرَأْتُ كِتَابًا مُفِيدًا.')).dx, 1));
      expect(tester.takeException(), isNull);
    });

    for (final (ui, meaning) in [('tr', 'kitap'), ('en', 'book, letter')]) {
      testWidgets('$ui arayüzü: anlam eskisi gibi sola yaslı', (tester) async {
        await useUi(tester, ui);
        final kitab = await word(tester, 'كِتَابٌ');
        await pump(tester, SearchResultCard(word: kitab, onTap: () {}, initiallyExpanded: true));

        final (start, end) = ends(tester, rich(meaning).first);
        expect(start, lessThan(end));
        expect(start, closeTo(tester.getTopLeft(find.text('كِتَابٌ')).dx, 1));
      });
    }

    testWidgets('Arapça–Arapça sözlük: Arapça açıklama gelir, İngilizce anlam ve çeviri görünmez', (tester) async {
      await useUi(tester, 'ar', dictionary: 'ar');
      await ArabicDefinitions.instance.initialize();
      addTearDown(() async {
        await useUi(tester, 'tr');
        await ArabicDefinitions.instance.initialize();
      });
      final kitab = await word(tester, 'كِتَابٌ');
      final senses = ArabicDefinitions.instance.of(kitab)!['senses'] as List;
      await pump(tester, SearchResultCard(word: kitab, onTap: () {}, initiallyExpanded: true));

      for (final sense in senses) {
        expect(find.text(arabicDisplay(sense['d'] as String)), findsOneWidget);
      }
      expect(find.text('كُتُبٌ'), findsOneWidget);
      expect(rich('book'), findsNothing);
      expect(tester.takeException(), isNull);

      await pump(tester, SingleChildScrollView(child: Center(child: WordShareCard(word: kitab))));
      expect(find.text(arabicDisplay(senses.first['d'] as String)), findsOneWidget);
      expect(rich('book'), findsNothing);
    });

    testWidgets('Urduca anlam sağdan sola kalır', (tester) async {
      await useUi(tester, 'ur');
      expect(EmbeddedWords.currentLang, 'ur');
      final kitab = await word(tester, 'كِتَابٌ');
      await pump(tester, SearchResultCard(word: kitab, onTap: () {}));

      final meaning = tester.widget<RichText>(rich('کتاب').first);
      expect(meaning.textDirection, TextDirection.rtl);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('paylaşım görseli: İngilizce anlam ve örnek çevirisi doğru yönde', (tester) async {
    await useUi(tester, 'ar');
    final kitab = await word(tester, 'كِتَابٌ');
    await pump(tester, SingleChildScrollView(child: Center(child: WordShareCard(word: kitab))));

    for (final text in [rich('book, letter, writing'), find.text('I read a useful book.')]) {
      final (start, end) = ends(tester, text);
      expect(start, lessThan(end));
    }
    expect(find.text('أمثلة على الاستخدام'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('çekim tablosu', () {
    // emsile.db'deki kayıt (ilk 8 sığa)
    const kataba = {
      'id': 4819,
      'mazi': 'كَتَبَ',
      'muzari': 'يَكْتُبُ',
      'anlamlar': ['yazdı', 'kaydetti'],
      'emsile_24': [
        {'sira': 1, 'isim': 'Fiil-i Mâzi', 'arapca': 'كَتَبَ'},
        {'sira': 2, 'isim': 'Fiil-i Muzâri', 'arapca': 'يَكْتُبُ'},
        {'sira': 3, 'isim': 'Masdar', 'arapca': 'كِتَابَةً'},
        {'sira': 4, 'isim': 'İsm-i Fâil', 'arapca': 'كَاتِبٌ'},
        {'sira': 5, 'isim': 'İsm-i Mef’ûl', 'arapca': 'مَكْتُوبٌ'},
        {'sira': 6, 'isim': 'Cehd-i Mutlak', 'arapca': 'لَمْ يَكْتُبْ'},
        {'sira': 7, 'isim': 'Cehd-i Müstağrak', 'arapca': 'لَمَّا يَكْتُبْ'},
        {'sira': 8, 'isim': 'Nefy-i Hâl', 'arapca': 'مَا يَكْتُبُ'},
      ],
      'cekimler': <String, dynamic>{},
    };

    testWidgets('uzun anlam kelimesi ortasından bölünmez', (tester) async {
      await useUi(tester, 'ar');
      await tester.runAsync(EmsileMeanings.instance.ensureLoaded);
      final fahima = {...kataba, 'id': 4649, 'mazi': 'فَهِمَ', 'muzari': 'يَفْهَمُ'};
      final ajama = {...kataba, 'id': 470, 'mazi': 'أَعْجَمَ', 'muzari': 'يُعْجِمُ'};
      await pump(
        tester,
        CustomScrollView(slivers: [EmsileView(isDarkMode: false, isPremium: true, verbs: [fahima, ajama])]),
      );
      for (final meaning in ['TO UNDERSTAND', 'TO MAKE INCOMPREHENSIBLE']) {
        final text = tester.renderObject<RenderParagraph>(find.text(meaning));
        expect(text.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(text.constraints.maxWidth));
        expect(text.didExceedMaxLines, isFalse, reason: meaning);
      }
    });

    testWidgets('Arapça–Arapça sözlük: anlam Arapça maddeden, maddesi olmayan fiilde İngilizce', (tester) async {
      await useUi(tester, 'ar', dictionary: 'ar');
      await ArabicDefinitions.instance.initialize();
      addTearDown(() async {
        await useUi(tester, 'tr');
        await ArabicDefinitions.instance.initialize();
      });
      final arDef = (await word(tester, 'كَتَبَ')).dilbilgiselOzellikler!['arDef'] as Map;
      ArabicDefinitions.instance
        ..setHeadword('كَتَبَ', arDef)
        ..setHeadword('فَهِمَ', null);
      await tester.runAsync(EmsileMeanings.instance.ensureLoaded);
      final fahima = {...kataba, 'id': 4649, 'mazi': 'فَهِمَ', 'muzari': 'يَفْهَمُ', 'emsile_24': const []};
      await pump(
        tester,
        CustomScrollView(slivers: [EmsileView(isDarkMode: false, isPremium: true, verbs: [kataba, fahima])]),
      );
      expect(find.text(((arDef['s'] as List).first as List).first as String), findsOneWidget);
      expect(find.text('TO WRITE'), findsNothing);
      expect(find.text('TO UNDERSTAND'), findsOneWidget);
    });

    for (final (ui, meaning, chip) in [('ar', 'TO WRITE', 'to record'), ('tr', 'YAZDI', 'kaydetti')]) {
      testWidgets('$ui arayüzü: fiil sağda ve önce mâzi, anlam sözlük dilinde solda', (tester) async {
        await useUi(tester, ui);
        await tester.runAsync(EmsileMeanings.instance.ensureLoaded);
        await pump(
          tester,
          CustomScrollView(
            slivers: [EmsileView(isDarkMode: false, isPremium: true, verbs: const [kataba])],
          ),
        );

        double x(Finder f) => tester.getCenter(f).dx;
        expect(x(find.text('كَتَبَ')), greaterThan(x(find.text('يَكْتُبُ'))));
        expect(x(find.text('يَكْتُبُ')), greaterThan(x(find.text(meaning))));

        await tester.tap(find.text(meaning));
        await tester.pumpAndSettle();
        expect(find.text(chip), findsOneWidget); // açılan kartın üstündeki anlamlar

        // İkinci satırın dört kartı sağdan sola, araları eşit
        final centers = [
          for (final form in ['مَكْتُوبٌ', 'لَمْ يَكْتُبْ', 'لَمَّا يَكْتُبْ', 'مَا يَكْتُبُ']) x(find.text(form)),
        ];
        final steps = [for (var i = 1; i < 4; i++) centers[i - 1] - centers[i]];
        expect(steps.first, greaterThan(60));
        for (final step in steps) {
          expect(step, closeTo(steps.first, 0.5));
        }
        // Satır kapansın: açık kartlar uygulama boyunca akılda tutulur
        await tester.tap(find.text(meaning).first);
        await tester.pumpAndSettle();
      });
    }
  });

  group('sohbet başlığı', () {
    test('her dilde kelimenin yeri var', () {
      for (final locale in AppLocalizations.supportedLocales) {
        expect(lookupAppLocalizations(locale).hakkinda('كَتَبَ'), contains('كَتَبَ'), reason: '$locale');
      }
    });

    testWidgets('Arapçada "حول" kelimeden önce okunur; anlam İngilizce', (tester) async {
      await useUi(tester, 'ar');
      final kataba = await word(tester, 'كَتَبَ');
      await pump(tester, AiChatSheet(word: kataba, isDarkMode: false));

      expect(rich('حول كَتَبَ'), findsOneWidget);
      final (start, end) = ends(tester, rich('to write, to record'));
      expect(start, lessThan(end));
      expect(find.text('أسئلة سريعة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
