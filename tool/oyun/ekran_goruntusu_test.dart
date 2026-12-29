// Oyun ekranını gerçek font ve arka planlarla PNG'ye çizer (tasarımı gözle kontrol etmek için).
// Olağan test turunda çalışmaz; elle çalıştırılır (PowerShell):
//
//   $env:FLUTTER_ROOT = '<flutter klasörü>'; $env:OYUN_RENDER_DIR = '<çıktı klasörü>'
//   flutter test tool/oyun/ekran_goruntusu_test.dart
//
// Çıktı: ilk açılış, sürükleme, çözülmüş kelime, bölüm sonu, bütün sahneler, Arapça ve Urduca.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/screens/game/game_screen.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/services/word_game_service.dart';
import 'package:kavaid/widgets/game/letter_wheel.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _out = Platform.environment['OYUN_RENDER_DIR'];

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
  }
  await loader.load();
}

final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  });
  File('$_out/$name.png').writeAsBytesSync(bytes!);
}

Future<void> _open(
  WidgetTester tester,
  String lang,
  Map<String, Object> saved, {
  bool dark = false,
  bool rtl = false,
}) async {
  SharedPreferences.setMockInitialValues(saved);
  await tester.runAsync(() => WordGameService.loadLevels(lang));
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) =>
        Directionality(textDirection: rtl ? TextDirection.rtl : TextDirection.ltr, child: child!),
    home: Scaffold(
      body: RepaintBoundary(
        key: _boundary,
        child: GameScreen(
          key: ValueKey('$lang-$saved'),
          isDarkMode: dark,
          lang: lang,
          bottomPadding: 110,
          now: () => DateTime(2026, 11, 13),
        ),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump();
  final context = tester.element(find.byType(GameScreen));
  await tester.runAsync(() async {
    for (final f in ['night', 'emerald', 'dusk', 'sea', 'desert', 'olive', 'flowers', 'parchment']) {
      await precacheImage(AssetImage('assets/share_backgrounds/$f.jpg'), context);
    }
  });
  await tester.pump(const Duration(milliseconds: 600));
}

List<Offset> _path(WidgetTester tester, List<String> letters) {
  final wheel = tester.widget<LetterWheel>(find.byType(LetterWheel));
  final origin = tester.getTopLeft(find.byType(LetterWheel));
  final used = <int>{};
  return [
    for (final letter in letters)
      () {
        final i = List.generate(wheel.letters.length, (k) => k)
            .firstWhere((k) => wheel.letters[k] == letter && !used.contains(k));
        used.add(i);
        return origin + LetterWheel.centerOf(i, wheel.letters.length, wheel.size);
      }(),
  ];
}

void main() {
  testWidgets('oyun ekranı görüntüleri', skip: _out == null, (tester) async {
    await _font('Roboto', ['assets/fonts/Roboto-Regular.ttf', 'assets/fonts/Roboto-Medium.ttf', 'assets/fonts/Roboto-Bold.ttf']);
    await _font('ScheherazadeNew', [
      'assets/fonts/ScheherazadeNew-Regular.ttf',
      'assets/fonts/ScheherazadeNew-Medium.ttf',
      'assets/fonts/ScheherazadeNew-SemiBold.ttf',
      'assets/fonts/ScheherazadeNew-Bold.ttf',
    ]);
    await _font('ArefRuqaa', ['assets/fonts/ArefRuqaa-Bold.ttf']);
    await _font('MaterialIcons', [
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Directory(_out!).createSync(recursive: true);

    // 1) İlk açılış, sürüklerken, çözülünce, bölüm sonu (gece sahnesi)
    await _open(tester, 'tr', {});
    final levels = await tester.runAsync(() => WordGameService.loadLevels('tr'));
    await _shot(tester, '1-ilk');
    final path = _path(tester, levels![0][0].letters);
    final gesture = await tester.startGesture(path[0]);
    await gesture.moveTo(path[1]);
    await gesture.moveTo(path[1] + (path[2] - path[1]) * 0.55);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await _shot(tester, '2-surukleme');
    await gesture.moveTo(path[2]);
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, '3-cozuldu');
    await tester.pump(const Duration(milliseconds: 1500));
    for (final word in levels[0].skip(1)) {
      final p = _path(tester, word.letters);
      final g = await tester.startGesture(p.first);
      for (final o in p.skip(1)) {
        await g.moveTo(o);
      }
      await g.up();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 400));
    }
    await _shot(tester, '4-bolum-sonu');
    await tester.pump(const Duration(seconds: 3));

    // 2) Diğer sahneler: her 10 bölümde bir değişir
    var n = 5;
    for (final level in [12, 24, 33, 47, 58, 66, 79]) {
      await _open(tester, 'tr', {
        'word_game_level': level,
        'word_game_question': 2,
        'word_game_revealed': 1,
        'word_game_streak': 4,
        'word_game_points': 235,
        'word_game_last_day': '2026-11-13',
      });
      await _shot(tester, '${n++}-bolum-${level + 1}');
    }

    // 3) Arapça arayüz ve İngilizce ipucu; Urduca ipucu
    await LanguageService().changeLanguage('ar');
    await _open(tester, 'en', {'word_game_level': 140, 'word_game_question': 1, 'word_game_streak': 2},
        rtl: true, dark: true);
    await _shot(tester, '${n++}-arapca');
    await LanguageService().changeLanguage('en');
    await _open(tester, 'ur', {'word_game_level': 205, 'word_game_question': 3});
    await _shot(tester, '${n++}-urduca');
    await LanguageService().changeLanguage('tr');
  });
}
