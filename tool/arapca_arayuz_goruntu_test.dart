// Arapça arayüz + İngilizce sözlük (Arapça–İngilizce) ekranlarını telefondaki yazılarla PNG'ye
// çizer (sağdan sola yerleşimi gözle kontrol etmek için). Olağan test turunda çalışmaz; elle:
//
//   ARAPCA_RENDER_DIR=<çıktı klasörü> FLUTTER_ROOT=<flutter klasörü> \
//     flutter test tool/arapca_arayuz_goruntu_test.dart
//
// Kelimeler gerçek sözlük verisinden (İngilizce paket) gelir. Latin yazılar Roboto ile çizilir;
// telefonun Arapça sistem fontu burada olmadığı için arayüz yazıları ARAPCA_FONT ile verilen
// fontla (yoksa ScheherazadeNew ile) çizilir.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/features/questions/dictionary_questions.dart';
import 'package:kavaid/features/questions/question_pills.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/screens/translation_screen.dart';
import 'package:kavaid/services/database_service.dart';
import 'package:kavaid/services/arabic_definitions.dart';
import 'package:kavaid/services/dictionary_language.dart';
import 'package:kavaid/services/emsile_meanings.dart';
import 'package:kavaid/services/english_dictionary.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/widgets/ai_answer_text.dart';
import 'package:kavaid/widgets/ai_chat_sheet.dart';
import 'package:kavaid/widgets/app_intro_screen.dart';
import 'package:kavaid/widgets/emsile_view.dart';
import 'package:kavaid/widgets/english_result_view.dart';
import 'package:kavaid/widgets/search_result_card.dart';
import 'package:kavaid/widgets/word_share_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fake_plugins.dart';

final _out = Platform.environment['ARAPCA_RENDER_DIR'];
final _boundary = GlobalKey();

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
  }
  await loader.load();
}

/// Yazı tipi belirtilmemiş metin telefonda sistem fontuyla, testte ise kutu olarak çizilir:
/// böyle metinlere Roboto verilir.
InlineSpan _withFont(InlineSpan span, String? inherited) {
  if (span is! TextSpan) return span;
  final family = span.style?.fontFamily ?? inherited;
  return TextSpan(
    text: span.text,
    style: (span.style ?? const TextStyle()).copyWith(
      fontFamily: family ?? 'Roboto',
      fontFamilyFallback: span.style?.fontFamilyFallback ?? const ['ArapcaArayuz'],
    ),
    children: [for (final child in span.children ?? const <InlineSpan>[]) _withFont(child, family)],
  );
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 400));
  for (final paragraph in tester.allRenderObjects.whereType<RenderParagraph>().toList()) {
    paragraph.text = _withFont(paragraph.text, null);
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400)); // boyu değişen kart yerine otursun
  final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  });
  File('$_out/$name.png').writeAsBytesSync(bytes!);
}

/// Şedde ve harekenin yazılış sırası veride değişebilir; karşılaştırırken sıra yok sayılır.
String _marksSorted(String s) =>
    s.replaceAllMapped(RegExp('[\u064B-\u0652]+'), (m) => (m[0]!.split('')..sort()).join());

/// Uygulamadaki gibi: tema, dil ve yön; içerik telefon genişliğinde.
Future<void> _pump(WidgetTester tester, Widget child, {bool dark = false}) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: LanguageService().uiLocale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      fontFamily: 'Inter',
      fontFamilyFallback: const ['ArapcaArayuz'],
    ),
    home: Scaffold(
      backgroundColor: dark ? Colors.black : const Color(0xFFF2F2F7),
      body: SingleChildScrollView(
        child: RepaintBoundary(
          key: _boundary,
          child: ColoredBox(color: dark ? Colors.black : const Color(0xFFF2F2F7), child: child),
        ),
      ),
    ),
  ));
  await tester.pump();
}

/// Yazı tipleri, telefon ekranı ve dil.
Future<void> _prepare(WidgetTester tester) async {
  final material = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  for (final family in ['Inter', 'Roboto', 'FlutterTest', 'Ahem']) {
    await _font(family, [for (final w in ['Regular', 'Medium', 'Bold']) '$material/Roboto-$w.ttf']);
  }
  const scheherazade = [
    'assets/fonts/ScheherazadeNew-Regular.ttf',
    'assets/fonts/ScheherazadeNew-Medium.ttf',
    'assets/fonts/ScheherazadeNew-SemiBold.ttf',
    'assets/fonts/ScheherazadeNew-Bold.ttf',
  ];
  await _font('ScheherazadeNew', scheherazade);
  final uiFont = Platform.environment['ARAPCA_FONT'];
  await _font('ArapcaArayuz', uiFont == null ? scheherazade : uiFont.split(':'));
  await _font('MaterialIcons', ['$material/MaterialIcons-Regular.otf']);
  // Test ortamı gölgeleri bulanıklaştırmadan çizer; gerçek görünüm için açılır.
  debugDisableShadows = false;
  tester.view.physicalSize = const Size(1080, 2340); // 360 x 780
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  Directory(_out!).createSync(recursive: true);

  SharedPreferences.setMockInitialValues({});
  await setUpFakePlugins();
  await LanguageService().changeLanguage(Platform.environment['ARAPCA_UI'] ?? 'ar');
  await DictionaryLanguage.load();
}

/// Test sonunda eski değerlerine dönmeli (framework denetler).
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  debugDisableShadows = true;
  await LanguageService().changeLanguage('tr');
}

void main() {
  // Arapça–Arapça sözlük seçeneği: tanıtımdaki soru (normal ve küçük telefon) ve kartlar
  testWidgets('Arapça–Arapça görselleri', skip: _out == null, (tester) async {
    await _prepare(tester);
    for (final (name, height) in [('normal', 780.0), ('kucuk', 640.0)]) {
      for (final dark in [false, true]) {
        tester.view.physicalSize = Size(1080, height * 3);
        await _pump(tester, SizedBox(height: height, child: AppIntroScreen(isDarkMode: dark, onDone: () {})), dark: dark);
        await _shot(tester, '20-soru-$name${dark ? '-koyu' : ''}');
      }
    }
    tester.view.physicalSize = const Size(1080, 2340);

    SharedPreferences.setMockInitialValues({EmbeddedWords.meaningLangKey: 'ar'});
    await DictionaryLanguage.load();
    await ArabicDefinitions.instance.initialize();
    final words = (await tester.runAsync(EmbeddedWords.load))!;
    WordModel word(String headword) => WordModel.fromJson(
        words.firstWhere((w) => _marksSorted('${w['harekeliKelime']}') == _marksSorted(headword)));
    Widget card(String headword, {bool open = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: SearchResultCard(word: word(headword), onTap: () {}, initiallyExpanded: open),
        );
    await _pump(tester, Column(children: [for (final h in ['كِتَابٌ', 'كَتَبَ', 'رَغَّبَ', 'حَسَنٌ']) card(h)]));
    await _shot(tester, '21-kapali');
    await _pump(tester, card('كِتَابٌ', open: true));
    await _shot(tester, '22-acik-isim');
    await _pump(tester, card('كَتَبَ', open: true), dark: true);
    await _shot(tester, '23-acik-fiil-koyu');

    final sample = Platform.environment['ARAPCA_EMSILE'];
    if (sample != null) {
      final verbs = (jsonDecode(File(sample).readAsStringSync()) as List).cast<Map<String, dynamic>>();
      await tester.runAsync(EmsileMeanings.instance.ensureLoaded);
      // Testte veritabanı yok: maddeler paketten verilir
      for (final v in verbs) {
        for (final h in ['${v['mazi']}', '${((v['emsile_24'] as List).first as Map)['arapca']}']) {
          ArabicDefinitions.instance.setHeadword(
              h, words.where((w) => w['harekeliKelime'] == h).firstOrNull?['dilbilgiselOzellikler']?['arDef']);
        }
      }
      await _pump(
        tester,
        SizedBox(
          height: 760,
          child: CustomScrollView(slivers: [EmsileView(isDarkMode: false, verbs: verbs, isPremium: true)]),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await _shot(tester, '24-emsile');
      await tester.tap(find.text('كَتَبَ').first);
      await tester.pump();
      await _shot(tester, '25-emsile-acik');
    }

    SharedPreferences.setMockInitialValues({});
    await DictionaryLanguage.load();
    await ArabicDefinitions.instance.initialize();
    await _finish(tester);
  });

  // Yalnız bunlar için: flutter test … --name İngilizce
  testWidgets('İngilizce arama görselleri', skip: _out == null, (tester) async {
    await _prepare(tester);
    await tester.runAsync(DatabaseService.ensureSearchCacheReady);
    Widget view(EnglishResult result, {bool dark = false}) => Padding(
          padding: const EdgeInsets.fromLTRB(5, 8, 5, 8),
          child: EnglishResultView(
            result: result,
            isDarkMode: dark,
            onWord: (_) {},
            cardBuilder: (word, {required key, required open}) =>
                SearchResultCard(key: key, word: word, initiallyExpanded: open, onTap: () {}),
          ),
        );
    final queries = Platform.environment['ARAPCA_ARA']?.split(',') ??
        ['book', 'went', 'light', 'building', 'record', 'boo', 'look for', 'good'];
    for (final query in queries) {
      final result = (await tester.runAsync(() => EnglishDictionary.search(query)))!;
      for (final dark in [false, if (query == queries.first) true]) {
        await _pump(tester, dark: dark, view(result, dark: dark));
        await _shot(tester, '13-ingilizce-${query.replaceAll(' ', '-')}${dark ? '-koyu' : ''}');
      }
    }
    await _finish(tester);
  });

  testWidgets('Arapça arayüz görselleri', skip: _out == null, (tester) async {
    await _prepare(tester);
    final words = (await tester.runAsync(EmbeddedWords.load))!;
    WordModel word(String headword) => WordModel.fromJson(words.firstWhere(
          (w) => _marksSorted('${w['harekeliKelime']}') == _marksSorted(headword),
          orElse: () => throw StateError('$headword sözlükte yok'),
        ));

    Widget card(WordModel w, {bool open = false, String? query}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: SearchResultCard(word: w, onTap: () {}, initiallyExpanded: open, searchQuery: query),
        );

    final list = [
      for (final h in ['كِتَابٌ', 'كَتَبَ', 'رَغَّبَ', 'حَسَنٌ', 'مُسْتَشْفًى', 'صَفْرَاءُ', 'فِي']) word(h),
    ];
    for (final dark in [false, true]) {
      final suffix = dark ? '-koyu' : '';
      await _pump(tester, dark: dark, Column(children: [for (final w in list) card(w, query: 'book')]));
      await _shot(tester, '01-kapali$suffix');
      await _pump(tester, dark: dark, card(word('كِتَابٌ'), open: true));
      await _shot(tester, '02-acik-isim$suffix');
      await _pump(tester, dark: dark, card(word('كَتَبَ'), open: true));
      await _shot(tester, '03-acik-fiil$suffix');
    }
    await _pump(tester, card(word('اِعْتَمَدَ'), open: true));
    await _shot(tester, '04-acik-harfi-cer');

    for (final bg in ShareBackground.values) {
      await _pump(tester, Align(alignment: Alignment.topLeft, child: WordShareCard(word: word('كَتَبَ'), background: bg)));
      await tester.runAsync(
          () => precacheImage(const AssetImage(WordShareCard.appIconAsset), tester.element(find.byType(WordShareCard))));
      await _shot(tester, '05-paylasim-${bg.name}');
    }

    // Emsile (fiil çekimleri): örnek fiiller, uygulamanın emsile.db'sinden
    final sample = Platform.environment['ARAPCA_EMSILE'];
    if (sample != null) {
      final verbs = (jsonDecode(File(sample).readAsStringSync()) as List).cast<Map<String, dynamic>>();
      await tester.runAsync(EmsileMeanings.instance.ensureLoaded);
      await _pump(
        tester,
        SizedBox(
          height: 760,
          child: CustomScrollView(slivers: [EmsileView(isDarkMode: false, verbs: verbs, isPremium: true)]),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await _shot(tester, '06-emsile');
      await tester.tap(find.text('كَتَبَ').first);
      await tester.pump();
      await _shot(tester, '07-emsile-acik');
    }

    // Ana ekrandaki sorular
    const kinds = [
      (QuestionKind.reverse, 'كَتَبَ', 'to write'),
      (QuestionKind.sentenceReverse, 'مَا اسْمُكَ؟', 'What is your name?'),
      (QuestionKind.sentenceReverse, 'أُرِيدُ كُوبًا مِنَ الْمَاءِ.', 'I want a glass of water, please'),
      (QuestionKind.meaning, 'كِتَابٌ', ''),
      (QuestionKind.preposition, 'أَثَّرَ', ''),
      (QuestionKind.plural, 'كِتَابٌ', ''),
    ];
    for (final (i, chunk) in [kinds.sublist(0, 3), kinds.sublist(3)].indexed) {
      await _pump(
        tester,
        Padding(
          padding: const EdgeInsets.all(20),
          child: QuestionPills(
            isDarkMode: false,
            onAsk: (_) {},
            source: _Fixed([
              for (final (kind, arabic, meaning) in chunk)
                DictionaryQuestion(kind, arabic, shown: arabic, query: arabic, meaning: meaning),
            ]),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await _shot(tester, '08-sorular-${i + 1}');
    }

    // AI sohbetinin açılışı ve bir cevap (cevap metni örnek; sunucuya gidilmez)
    await _pump(tester, SizedBox(height: 620, child: AiChatSheet(word: word('كَتَبَ'), isDarkMode: false)));
    await _shot(tester, '09-sohbet');
    await _pump(
      tester,
      const Padding(
        padding: EdgeInsets.all(20),
        child: AiAnswerText(
          color: Color(0xFF1C1C1E),
          text: 'الفعل «كَتَبَ» يعني to write.\n\n'
              '- كَتَبَ الطَّالِبُ الدَّرْسَ. — The student wrote the lesson.\n'
              '- مَاذَا كَتَبْتَ؟ — What did you write?\n\n'
              'This line is only in English.',
        ),
      ),
    );
    await _shot(tester, '10-cevap');

    // Çeviri ekranının ilk açılışı
    await _pump(tester, const SizedBox(height: 760, child: TranslationScreen(isDarkMode: false)));
    await _shot(tester, '11-ceviri');

    // Tanıtım: ilk iki sayfa
    await _pump(tester, const SizedBox(height: 780, child: AppIntroScreen(isDarkMode: false)));
    await _shot(tester, '12-tanitim-1');
    for (var page = 2; page <= 5; page++) {
      await tester.tap(find.byKey(const Key('intro-next')));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        for (final image in tester.elementList(find.byType(Image))) {
          await precacheImage((image.widget as Image).image, image);
        }
      });
      await _shot(tester, '12-tanitim-$page');
    }

    await _finish(tester);
  });
}

/// Hep aynı üç soruyu veren kaynak.
class _Fixed extends DictionaryQuestions {
  _Fixed(this.questions);

  final List<DictionaryQuestion> questions;

  @override
  List<DictionaryQuestion> get ready => questions;
}
