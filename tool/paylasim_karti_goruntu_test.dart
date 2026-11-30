// Kelime paylaşım görselini (WordShareCard) ve önizleme ekranını telefondaki yazılarla PNG'ye
// çizer (tasarımı gözle kontrol etmek için). Olağan test turunda çalışmaz; elle (PowerShell):
//
//   $env:FLUTTER_ROOT = '<flutter klasörü>'; $env:PAYLASIM_RENDER_DIR = '<çıktı klasörü>'
//   flutter test tool/paylasim_karti_goruntu_test.dart
//
// Yazılar: telefonda temadaki "Inter" yüklenmediği için (Inter-Regular.ttf aslında WOFF2)
// Latin metin sistem fontuyla (Roboto) çizilir; burada da Roboto kullanılır.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/services/word_share_service.dart';
import 'package:kavaid/widgets/word_share_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _out = Platform.environment['PAYLASIM_RENDER_DIR'];

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
  }
  await loader.load();
}

final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name, {double pixelRatio = 3}) async {
  final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  });
  File('$_out/$name.png').writeAsBytesSync(bytes!);
}

Future<void> _precache(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  await tester.runAsync(() => precacheImage(const AssetImage(WordShareCard.appIconAsset), context));
  await tester.pump();
}

const _kitap = WordModel(
  kelime: 'كتاب',
  harekeliKelime: 'كِتَابٌ',
  koku: 'كتب',
  anlam: 'kitap, mektup, yazı',
  dilbilgiselOzellikler: {'tur': 'İsim', 'cogulForm': 'كُتُبٌ'},
  ornekCumleler: [
    {'arapcaCumle': 'قَرَأْتُ كِتَابًا مُفِيدًا فِي الْمَكْتَبَةِ', 'turkceCeviri': 'Kütüphanede faydalı bir kitap okudum.'},
    {'arapcaCumle': 'هٰذَا الْكِتَابُ جَدِيدٌ', 'turkceCeviri': 'Bu kitap yenidir.'},
  ],
);

const _kataba = WordModel(
  kelime: 'كتب',
  harekeliKelime: 'كَتَبَ',
  koku: 'ك ت ب',
  anlam: 'yazdı, yazmak||HARFI_CER:عَلَى=farz kıldı',
  tip: 'Fiil',
  fiilCekimler: {
    'maziForm': 'كَتَبَ',
    'muzariForm': 'يَكْتُبُ',
    'mastarForm': 'كِتَابَةً',
    'emirForm': 'اُكْتُبْ',
  },
  ornekCumleler: [
    {'arapcaCumle': 'كَتَبَ الطَّالِبُ الدَّرْسَ فِي دَفْتَرِهِ', 'turkceCeviri': 'Öğrenci dersi defterine yazdı.'},
  ],
);

const _uzun = WordModel(
  kelime: 'اتبع',
  harekeliKelime: 'نَتَّبِعُ',
  koku: 'تبع',
  anlam: 'takip ediyoruz, uyuyoruz, izliyoruz, peşinden gidiyoruz||HARFI_CER:بِ=...e uymak, ...i benimsemek',
  tip: 'Fiil',
  fiilCekimler: {
    'maziForm': 'اِتَّبَعَ',
    'muzariForm': 'يَتَّبِعُ',
    'mastarForm': 'اِتِّبَاعٌ',
    'emirForm': 'اِتَّبِعْ',
  },
  ornekCumleler: [
    {'arapcaCumle': 'نَتَّبِعُ الْقَوَانِينَ فِي الْبَلَدِ.', 'turkceCeviri': 'Ülkedeki kanunlara uyuyoruz.'},
    {'arapcaCumle': 'نَتَّبِعُ خُطُوَاتِ الْمُعَلِّمِ.', 'turkceCeviri': 'Öğretmenin adımlarını takip ediyoruz.'},
  ],
);

const _fi = WordModel(kelime: 'في', harekeliKelime: 'فِي', anlam: 'içinde, -de, -da', tip: 'Harf');

Widget _app(Widget home, {bool rtl = false}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      // Uygulamanın teması gibi: fontFamily "Inter" (testte de telefondaki gibi Roboto'ya karşılık gelir).
      theme: ThemeData(fontFamily: 'Inter'),
      builder: (context, child) =>
          Directionality(textDirection: rtl ? TextDirection.rtl : TextDirection.ltr, child: child!),
      home: home,
    );

Future<void> _card(WidgetTester tester, WordModel word, ShareBackground bg, {bool rtl = false}) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(_app(rtl: rtl, Scaffold(
    body: SingleChildScrollView(
      child: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: _boundary,
          child: WordShareCard(word: word, background: bg),
        ),
      ),
    ),
  )));
  await _precache(tester);
}

void main() {
  testWidgets('paylaşım görselleri', skip: _out == null, (tester) async {
    final material = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = [
      '$material/Roboto-Regular.ttf',
      '$material/Roboto-Medium.ttf',
      '$material/Roboto-Bold.ttf',
    ];
    for (final family in ['Inter', 'Roboto', 'FlutterTest', 'Ahem']) {
      await _font(family, roboto);
    }
    await _font('ScheherazadeNew', [
      'assets/fonts/ScheherazadeNew-Regular.ttf',
      'assets/fonts/ScheherazadeNew-Medium.ttf',
      'assets/fonts/ScheherazadeNew-SemiBold.ttf',
      'assets/fonts/ScheherazadeNew-Bold.ttf',
    ]);
    await _font('MaterialIcons', ['$material/MaterialIcons-Regular.otf']);
    // Test ortamı gölgeleri bulanıklaştırmadan çizer; gerçek görünüm için açılır.
    debugDisableShadows = false;
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2340); // Samsung A16: 360 x 780
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Directory(_out!).createSync(recursive: true);

    // 1) İki zemin ve birkaç farklı kelime
    await _card(tester, _kataba, ShareBackground.white);
    await _shot(tester, '01-white');
    await _card(tester, _kataba, ShareBackground.blue);
    await _shot(tester, '02-blue');
    await _card(tester, _kitap, ShareBackground.white);
    await _shot(tester, '03-isim-white');
    await _card(tester, _uzun, ShareBackground.blue);
    await _shot(tester, '04-uzun-blue');
    await _card(tester, _fi, ShareBackground.white);
    await _shot(tester, '05-kisa-white');
    // 2) Önizleme ekranı
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Inter'),
      builder: (context, child) => RepaintBoundary(key: _boundary, child: child),
      home: Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => WordShareService.share(context, _kataba),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await _precache(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, '30-onizleme', pixelRatio: 1.5);
    await tester.tap(find.byKey(const ValueKey('bg-blue')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, '31-onizleme-mavi', pixelRatio: 1.5);

    // 3) Arapça arayüz
    await LanguageService().changeLanguage('ar');
    await _card(tester, _kataba, ShareBackground.white, rtl: true);
    await _shot(tester, '32-arapca-arayuz');
    await _card(tester, _kataba, ShareBackground.blue, rtl: true);
    await _shot(tester, '33-arapca-mavi');
    await LanguageService().changeLanguage('tr');
    // Test sonunda eski değerine dönmeli (framework denetler).
    debugDisableShadows = true;
  });
}
