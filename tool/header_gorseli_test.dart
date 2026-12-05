// App Store ürün sayfası "Header" görselini (3840 x 1646, 21:9) çizer. Olağan test
// turunda çalışmaz; elle (PowerShell):
//
//   $env:FLUTTER_ROOT = '<flutter klasörü>'; $env:HEADER_RENDER_DIR = '<çıktı klasörü>'
//   flutter test tool/header_gorseli_test.dart
//
// Apple kuralı: önemli içerik ortadaki 1646 x 661 güvenli alanda kalmalı; logo,
// başka mağaza adı ve adres olmamalı. Latin yazı yok, böylece her dilde aynı görsel kullanılır.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _out = Platform.environment['HEADER_RENDER_DIR'];
final _boundary = GlobalKey();

const _blue = Color(0xFF007AFF);
const _ink = Color(0xFF1C1C1E);
const _muted = Color(0xFF8E8E93);
const _soft = Color(0xFFF2F4F7);

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
  }
  await loader.load();
}

TextStyle _ar(double size, {Color color = _ink, FontWeight w = FontWeight.w500}) =>
    TextStyle(fontFamily: 'ScheherazadeNew', fontSize: size, color: color, fontWeight: w, height: 1.25);

Widget _header() {
  return Directionality(
    textDirection: TextDirection.rtl,
    child: ColoredBox(
      color: _blue,
      child: Center(
        // Güvenli alan 1646 x 661; kart 1560 x 600 ile içinde kalır.
        child: Container(
          width: 1560,
          height: 600,
          padding: const EdgeInsets.fromLTRB(72, 48, 72, 48),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(56),
            boxShadow: const [BoxShadow(color: Color(0x33001A40), blurRadius: 60, offset: Offset(0, 24))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text('كِتَابٌ', style: _ar(190, w: FontWeight.w700)),
                  const SizedBox(width: 48),
                  Text('ك ت ب', style: _ar(96, color: _muted)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 6),
                    decoration: BoxDecoration(
                      color: _blue.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Text('ج: كُتُبٌ', style: _ar(76, color: _blue, w: FontWeight.w600)),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 20),
                decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(36)),
                child: Text('قَرَأْتُ كِتَابًا مُفِيدًا فِي الْمَكْتَبَةِ', style: _ar(92)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('App Store header', skip: _out == null, (tester) async {
    await _font('ScheherazadeNew', [
      'assets/fonts/ScheherazadeNew-Regular.ttf',
      'assets/fonts/ScheherazadeNew-Medium.ttf',
      'assets/fonts/ScheherazadeNew-SemiBold.ttf',
      'assets/fonts/ScheherazadeNew-Bold.ttf',
    ]);
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(3840, 1646);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(key: _boundary, child: _header()));
    final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    Directory(_out!).createSync(recursive: true);
    File('$_out/header_rgba.png').writeAsBytesSync(bytes!);
    debugDisableShadows = true;
  });
}
