import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/services/app_usage_service.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/services/word_share_service.dart';
import 'package:kavaid/widgets/search_result_card_parts.dart';
import 'package:kavaid/widgets/word_share_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kataba = WordModel(
  kelime: 'كتب',
  harekeliKelime: 'كَتَبَ',
  anlam: 'yazdı, yazmak||HARFI_CER:عَلَى=farz kıldı',
  koku: 'ك ت ب',
  fiilCekimler: {
    'maziForm': 'كَتَبَ',
    'muzariForm': 'يَكْتُبُ',
    'mastarForm': 'كِتَابَةً',
  },
);

const _katabaFull = WordModel(
  kelime: 'كتب',
  harekeliKelime: 'كَتَبَ',
  anlam: 'yazdı, yazmak',
  koku: 'ك ت ب',
  tip: 'Fiil',
  fiilCekimler: {
    'maziForm': 'كَتَبَ',
    'muzariForm': 'يَكْتُبُ',
    'mastarForm': 'كِتَابَةً',
  },
  ornekCumleler: [
    {'arapcaCumle': 'كَتَبَ الطَّالِبُ الدَّرْسَ', 'turkceCeviri': 'Öğrenci dersi yazdı.'},
  ],
);

/// Kart 360 genişlikte, boyu içeriğe göre uzar. Telefon boyutunda, uzun kart sığsın diye uzun ekran.
void _phoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  // Sitedeki slugOf (site/src/lib/arabic.js) ile aynı sonucu vermeli; yoksa paylaşılan bağlantı
  // yönlendirmeyle ya da 404 ile açılır.
  group('WordShareService.slugOf', () {
    test('harekeler silinir', () {
      expect(WordShareService.slugOf('كَتَبَ'), 'كتب');
      expect(WordShareService.slugOf('مَدْرَسَةٌ'), 'مدرسة');
    });

    test('boşluklar tire olur', () {
      expect(WordShareService.slugOf('كُرَةُ الْقَدَمِ'), 'كرة-القدم');
      expect(WordShareService.slugOf('  شُكْرًا   لَكَ '), 'شكرا-لك');
    });

    test('vasl elifi ve Farsça harfler Arapçaya çevrilir', () {
      expect(WordShareService.slugOf('ٱلْحَمْدُ'), 'الحمد');
      expect(WordShareService.slugOf('کتاب'), 'كتاب');
      expect(WordShareService.slugOf('علی'), 'علي');
    });

    test('noktalama ve Latin harfler atılır', () {
      expect(WordShareService.slugOf('شُكْرًا!'), 'شكرا');
      expect(WordShareService.slugOf('abc'), '');
    });
  });

  test('bağlantı sözlük diline ve kelimenin sayfasına gider', () {
    final lang = EmbeddedWords.currentLang;
    expect(
      WordShareService.urlOf(_kataba),
      'https://kavaid.app/$lang/word/${Uri.encodeComponent('كتب')}?ref=app',
    );
  });

  test('görselin yanında yalnız sitenin kısa adresi gider (uzun, kodlanmış kelime linki değil)', () {
    expect(WordShareService.shareText, 'https://kavaid.app');
  });

  test('paylaşılan anlam harf-i cerleri içermez', () {
    expect(WordShareService.meaningOf(_kataba), 'yazdı, yazmak');
  });

  group('Pakistan: İngilizce arayüzde sözlük Urduca açılır', () {
    test('cihaz ülkesi Pakistan', () {
      expect(EmbeddedWords.defaultFor('en', deviceCountry: 'PK'), 'ur');
    });

    test('başka ülke ya da başka arayüz dili etkilenmez', () {
      expect(EmbeddedWords.defaultFor('en', deviceCountry: 'US'), 'en');
      expect(EmbeddedWords.defaultFor('tr', deviceCountry: 'PK'), 'tr');
      expect(EmbeddedWords.defaultFor('id', deviceCountry: 'PK'), 'id');
      expect(EmbeddedWords.defaultFor('fr', deviceCountry: 'PK'), 'en');
    });
  });

  testWidgets('görsel kartın açık hâli: kelime, kök, anlam, çekimler, örnek; altta simge ve rozetler', (tester) async {
    _phoneView(tester);
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: WordShareCard(word: _katabaFull))),
    );

    expect(tester.takeException(), isNull);
    final size = tester.getSize(find.byType(WordShareCard));
    expect(size.width, WordShareCard.width);
    expect(size.height, greaterThanOrEqualTo(WordShareCard.minHeight));
    expect(find.text('كَتَبَ'), findsWidgets);
    expect(find.byKey(const ValueKey('word-root')), findsOneWidget);
    expect(find.textContaining('yazdı, yazmak', findRichText: true), findsOneWidget);
    expect(find.text('يَكْتُبُ'), findsOneWidget);
    expect(find.text('كَتَبَ الطَّالِبُ الدَّرْسَ'), findsOneWidget);
    expect(find.text('Öğrenci dersi yazdı.'), findsOneWidget);
    // Düğmeler görselde yok
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);
    // Köşede uygulama simgesi ve adı, mağaza rozetleri
    expect(find.text('Kavaid'), findsOneWidget);
    expect(find.text('kavaid.app'), findsOneWidget);
    expect(find.text('Google Play'), findsOneWidget);
    expect(find.text('App Store'), findsOneWidget);
  });

  testWidgets('yalnız beyaz ve mavi zemin var; ikisi de taşmadan çizilir', (tester) async {
    expect(ShareBackground.values, [ShareBackground.white, ShareBackground.blue]);
    _phoneView(tester);
    for (final background in ShareBackground.values) {
      await tester.pumpWidget(MaterialApp(
        home: Center(child: WordShareCard(word: _katabaFull, background: background)),
      ));
      expect(tester.takeException(), isNull, reason: background.name);
    }
  });

  testWidgets('altta marka adı arayüz dilinde: Türkçede Kavaid, Arapçada قواعد', (tester) async {
    _phoneView(tester);
    // changeLanguage seçimi kaydeder: sahte ayar deposu olmazsa test bekleyip kalır.
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => LanguageService().changeLanguage('tr'));
    for (final (lang, name) in [('tr', 'Kavaid'), ('ar', 'قواعد')]) {
      await tester.runAsync(() => LanguageService().changeLanguage(lang));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(const MaterialApp(home: Center(child: WordShareCard(word: _katabaFull))));
      expect(tester.widget<Text>(find.byKey(const ValueKey('share-brand'))).data, name, reason: lang);
      expect(tester.takeException(), isNull, reason: lang);
    }
  });

  testWidgets('görsel sözlükteki kartın kendisi: aynı parçalar; yazı tipi ya da yedek font verilmez', (tester) async {
    _phoneView(tester);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'TemaFontu'),
      home: const Center(child: WordShareCard(word: _katabaFull)),
    ));
    expect(find.byType(WordHeadline), findsOneWidget);
    expect(find.byType(MeaningText), findsOneWidget);
    expect(find.byType(ConjugationRow), findsOneWidget);
    expect(find.byType(ExampleSentences), findsOneWidget);
    // Latin yazılar temanın yazı stilini alır; Arapça yedek fontu Latin harflere bulaşmaz.
    for (final text in ['Öğrenci dersi yazdı.', 'kavaid.app', 'Google Play']) {
      final element = tester.element(find.text(text));
      final style = DefaultTextStyle.of(element).style.merge(tester.widget<Text>(find.text(text)).style);
      expect(style.fontFamily, 'TemaFontu', reason: text);
      expect(style.fontFamilyFallback, anyOf(isNull, isEmpty), reason: text);
    }
  });

  testWidgets('harf-i cerli anlam sözlükteki gibi anlamın devamında', (tester) async {
    _phoneView(tester);
    await tester.pumpWidget(const MaterialApp(home: Center(child: WordShareCard(word: _kataba))));
    expect(find.textContaining('yazdı, yazmak, عَلَى farz kıldı', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('yalnız anlamı olan kelimede boş çizgi kalmaz; uzun kelime taşmaz', (tester) async {
    const long = WordModel(
      kelime: 'استقبل',
      harekeliKelime: 'اِسْتَقْبَلَ',
      koku: 'ق ب ل',
      anlam: 'to receive, to welcome, to meet, to face the qibla, to greet someone arriving from a journey',
      fiilCekimler: {
        'maziForm': 'اِسْتَقْبَلَ',
        'muzariForm': 'يَسْتَقْبِلُ',
        'mastarForm': 'اِسْتِقْبَالًا',
        'emirForm': 'اِسْتَقْبِلْ',
      },
      ornekCumleler: [
        {
          'arapcaCumle': 'اِسْتَقْبَلَتِ الْعَائِلَةُ الضُّيُوفَ بِحَفَاوَةٍ كَبِيرَةٍ فِي بَيْتِهِمِ الْجَدِيدِ بَعْدَ الظُّهْرِ',
          'turkceCeviri': 'The family warmly welcomed the guests in their new house in the afternoon after lunch.',
        },
      ],
    );
    _phoneView(tester);
    await tester.pumpWidget(const MaterialApp(home: Center(child: WordShareCard(word: long))));
    expect(tester.takeException(), isNull);

    const onlyMeaning = WordModel(kelime: 'في', harekeliKelime: 'فِي', anlam: 'içinde');
    await tester.pumpWidget(const MaterialApp(home: Center(child: WordShareCard(word: onlyMeaning))));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(WordShareCard)).height, WordShareCard.minHeight);
  });

  testWidgets('paylaş önce önizleme açar; zemin seçilir', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => WordShareService.share(context, _kataba),
            child: const Text('aç'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();

    WordShareCard card() => tester.widget<WordShareCard>(find.byType(WordShareCard));
    expect(find.byKey(const ValueKey('share-confirm')), findsOneWidget);
    expect(find.byType(WordShareCard), findsOneWidget);
    // Varsayılan beyaz; mavi seçilince önizleme değişir. Açık/koyu kart düğmesi yok.
    expect(card().background, ShareBackground.white);
    expect(find.byKey(const ValueKey('card-dark')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('bg-blue')));
    await tester.pumpAndSettle();
    expect(card().background, ShareBackground.blue);
    expect(tester.takeException(), isNull);

    // Önizleme küçültülmüş olsa da paylaşılan görsel tam çözünürlükte (1080 piksel genişlik).
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.ancestor(of: find.byType(WordShareCard), matching: find.byType(RepaintBoundary)).first,
    );
    expect(tester.getRect(find.byType(WordShareCard)).width, lessThan(WordShareCard.width));
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: WordShareCard.pixelRatio));
    expect(image!.width, 1080);
    expect(image.height, greaterThanOrEqualTo(1080));
    image.dispose();
  });

  testWidgets('kayıtlı zemin seçili gelir; artık olmayan eski renk beyaza döner', (tester) async {
    SharedPreferences.setMockInitialValues({'share_card_background': 'blue'});
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => WordShareService.share(context, _kataba),
            child: const Text('aç'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();

    expect(tester.widget<WordShareCard>(find.byType(WordShareCard)).background, ShareBackground.blue);

    Navigator.of(tester.element(find.byType(WordShareCard))).pop();
    await tester.pumpAndSettle();
    SharedPreferences.setMockInitialValues({'share_card_background': 'sand'});
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    expect(tester.widget<WordShareCard>(find.byType(WordShareCard)).background, ShareBackground.white);
  });

  test('promosyon kodundan sonra değerlendirme kartı beklemeden açılır, bir kez', () async {
    SharedPreferences.setMockInitialValues({});
    final usage = AppUsageService();
    await usage.loadSaved();
    expect(usage.shouldShowRating, isFalse);

    await usage.unlockRatingPrompt();
    expect(usage.shouldShowRating, isTrue);

    // Karta dokunulduktan sonra yeni bir kod kartı geri getirmez.
    await usage.markRatingPromptClicked();
    await usage.unlockRatingPrompt();
    expect(usage.shouldShowRating, isFalse);
  });
}
