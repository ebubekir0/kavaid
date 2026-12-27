import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/features/sticker/sticker_intro.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/widgets/search_result_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kahve = WordModel(kelime: 'قهوة', harekeliKelime: 'قَهْوَةٌ', anlam: 'kahve');
const _kitap = WordModel(kelime: 'كتاب', harekeliKelime: 'كِتَابٌ', anlam: 'kitap');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool whatsApp;
  setUp(() {
    whatsApp = true;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('kavaid/stickers'),
      (_) async => {'installed': whatsApp, 'added': false},
    );
  });

  Future<int?> times() async => (await SharedPreferences.getInstance()).getInt(StickerIntro.timesKey);

  group('Ne zaman çıkar', () {
    /// Uygulamanın bir açılışı: detay açılır, tanıtım çıkarsa ekrana çizilmiş sayılır.
    Future<StickerIntro> launch(WidgetTester t, {WordModel word = _kahve}) async {
      final intro = StickerIntro();
      addTearDown(intro.dispose);
      intro.cardOpened(word);
      await t.pump(const Duration(milliseconds: 800));
      expect(intro.value, isNull, reason: 'Önce kart yerine otursun');
      await t.pump(const Duration(milliseconds: 200));
      if (intro.value != null) intro.shown();
      await t.pump();
      return intro;
    }

    testWidgets('Detay açık kalınca çıkar, dokunulmazsa kendiliğinden gider', (t) async {
      final intro = await launch(t);
      expect(intro.value, same(_kahve));
      await t.pump(const Duration(seconds: 9));
      expect(intro.value, isNotNull);
      await t.pump(const Duration(seconds: 2));
      expect(intro.value, isNull);

      intro.cardOpened(_kitap);
      await t.pump(const Duration(seconds: 2));
      expect(intro.value, isNull, reason: 'Aynı açılışta ikinci kez çıkmaz');
    });

    testWidgets('Toplam üç açılışta çıkar', (t) async {
      for (var i = 1; i <= StickerIntro.maxTimes; i++) {
        final intro = await launch(t);
        expect(intro.value, isNotNull);
        expect(await times(), i);
        intro.hide();
      }
      expect((await launch(t)).value, isNull);
    });

    testWidgets('Kapatınca ya da çıkartma penceresi açılınca bir daha çıkmaz', (t) async {
      (await launch(t)).close();
      await t.pump();
      expect((await launch(t)).value, isNull);

      SharedPreferences.setMockInitialValues({});
      final intro = await launch(t);
      await StickerIntro.finish();
      expect(intro.value, isNull, reason: 'Pencere başka yerden açılınca ekrandaki tanıtım da gider');
      expect((await launch(t)).value, isNull);
    });

    testWidgets('Detay hemen kapanırsa ya da WhatsApp yoksa çıkmaz', (t) async {
      final intro = StickerIntro()..cardOpened(_kahve);
      addTearDown(intro.dispose);
      await t.pump(const Duration(milliseconds: 500));
      intro.hide();
      await t.pump(const Duration(seconds: 2));
      expect(intro.value, isNull);

      whatsApp = false;
      expect((await launch(t)).value, isNull);
      expect(await times(), isNull);
    });
  });

  testWidgets('Kart açılıp kapandığını ve açık başladığını bildirir', (t) async {
    final events = <bool>[];
    Widget card({required bool open}) => MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SearchResultCard(
                key: ValueKey(open),
                word: _kahve,
                onTap: () {},
                showAddButton: false,
                initiallyExpanded: open,
                onOpenChanged: events.add,
              ),
            ),
          ),
        );
    await t.pumpWidget(card(open: false));
    expect(events, isEmpty);
    await t.tap(find.text('قَهْوَةٌ').first);
    await t.pumpAndSettle();
    expect(events, [true]);
    await t.tap(find.text('قَهْوَةٌ').first);
    await t.pumpAndSettle();
    expect(events, [true, false]);
    await t.pumpWidget(card(open: true));
    expect(events, [true, false, true]);
  });

  group('Tanıtım kartı', () {
    late StickerIntro intro;
    WordModel? tried;
    final tryButton = find.byKey(const ValueKey('sticker-intro-try'));

    Future<void> show(WidgetTester t, {double textScale = 1, bool active = true, int settle = 700}) async {
      tried = null;
      intro = StickerIntro(wait: Duration.zero);
      addTearDown(intro.dispose);
      await t.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: TickerMode(
            enabled: active,
            child: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: StickerIntroBar(
                  intro: intro,
                  onTry: (word) {
                    tried = word;
                    StickerIntro.finish(); // çıkartma penceresi açılınca olan
                  },
                ),
              ),
            ),
          ),
        ),
      ));
      intro.cardOpened(_kahve);
      // Çıkartma gerçekten çizilir; çizim motoru sahte saatte ilerlemez.
      for (var i = 0; i < 60 && intro.value != null && tryButton.evaluate().isEmpty || i < 2; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump(const Duration(milliseconds: 10));
      }
      if (active) await t.pump(Duration(milliseconds: settle));
    }

    testWidgets('Düğme çıkartmayı o kelimeyle açar', (t) async {
      await show(t);
      expect(tryButton, findsOneWidget);
      expect(await times(), 1);
      await t.tap(tryButton);
      expect(tried, same(_kahve));
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
      expect(await times(), StickerIntro.maxTimes);
    });

    testWidgets('Belirirken gelen dokunuş ona sayılmaz, alttaki düğmeye geçer', (t) async {
      await show(t, settle: 300);
      await t.tap(tryButton, warnIfMissed: false);
      expect(tried, isNull);
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(tryButton);
      expect(tried, same(_kahve));
      await t.pumpAndSettle();
    });

    testWidgets('Çarpıyla ya da aşağı kaydırarak kapanır, bir daha çıkmaz', (t) async {
      await show(t);
      await t.tap(find.byKey(const ValueKey('sticker-intro-close')));
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
      expect(await times(), StickerIntro.maxTimes);

      SharedPreferences.setMockInitialValues({});
      await show(t);
      await t.fling(tryButton, const Offset(0, 200), 1500);
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
      expect(tried, isNull);
      expect(await times(), StickerIntro.maxTimes);
    });

    testWidgets('Başka sekmedeyken gösterilmiş sayılmaz', (t) async {
      await show(t, active: false);
      expect(tryButton, findsNothing);
      expect(intro.value, isNull);
      expect(await times(), isNull);
    });

    testWidgets('Büyük yazıda ve dar ekranda taşmaz', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await show(t, textScale: 1.2);
      expect(tryButton, findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 11));
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
    });
  });
}
