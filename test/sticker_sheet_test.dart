import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/features/sticker/sticker_sheet.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kahve = WordModel(kelime: 'قهوة', harekeliKelime: 'قَهْوَةٌ', anlam: 'kahve, kafe');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('kavaid/stickers'),
      (_) async => {'installed': true, 'added': false},
    );
  });

  final sheet = find.byType(StickerSheet);

  Future<BuildContext> page(WidgetTester t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox.expand())));
    return t.element(find.byType(SizedBox).first);
  }

  /// Çıkartma gerçekten çizilir; çizim motoru sahte saatte ilerlemez.
  Future<void> draw(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('İlk kare ne kadar uzun sürerse sürsün pencere sıçramadan, baştan kayar', (t) async {
    StickerSheet.show(await page(t), _kahve);
    await t.pump();
    final bottom = t.view.physicalSize.height / t.view.devicePixelRatio;
    expect(t.getTopLeft(sheet).dy, bottom, reason: 'Kurulurken ekranın altında bekler');

    // Ağır ilk kareler: kayma daha başlamadı.
    await t.pump(const Duration(milliseconds: 200));
    expect(t.getTopLeft(sheet).dy, bottom);

    await t.pump(const Duration(milliseconds: 16));
    await t.pump(const Duration(milliseconds: 16));
    final height = t.getSize(sheet).height;
    final risen = bottom - t.getTopLeft(sheet).dy;
    expect(risen, lessThan(height * 0.5), reason: 'Yolun yarısından başlamasın');
    await t.pump(const Duration(milliseconds: 300));
    expect(t.getBottomLeft(sheet).dy, bottom);
    await draw(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('Çıkartma ve yazı tipi örnekleri gelir, yazı tipi seçilebilir', (t) async {
    StickerSheet.show(await page(t), _kahve);
    await t.pump();
    await draw(t);
    expect(t.widgetList<RawImage>(find.byType(RawImage)).where((i) => i.image != null), hasLength(5));
    final add = t.widget<ElevatedButton>(find.byKey(const ValueKey('sticker-add')));
    expect(add.onPressed, isNotNull);

    await t.tap(find.byKey(const ValueKey('sticker-font-rakkas')));
    await draw(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('Daha kaymadan geri basılırsa sorunsuz kapanır, yeniden açılır', (t) async {
    final context = await page(t);
    StickerSheet.show(context, _kahve);
    await t.pump();
    Navigator.of(context).pop();
    await t.pump(const Duration(milliseconds: 16));
    await draw(t);
    expect(sheet, findsNothing);

    StickerSheet.show(context, _kahve);
    await t.pump();
    await draw(t);
    expect(sheet, findsOneWidget);
    Navigator.of(context).pop();
    await t.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(t.takeException(), isNull);
  });
}
