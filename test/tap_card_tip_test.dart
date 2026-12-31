import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/features/intro/tap_card_tip.dart';
import 'package:kavaid/features/sticker/sticker_intro.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/widgets/search_result_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kitap = WordModel(kelime: 'كتاب', harekeliKelime: 'كِتَابٌ', anlam: 'kitap');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<int?> times() async => (await SharedPreferences.getInstance()).getInt(TapCardTip.timesKey);

  /// Bir arama: sonuçlar gelir ve bir süre ekranda kalır.
  Future<void> search(WidgetTester t, TapCardTip tip, {bool canShow = true}) async {
    tip.hide();
    tip.resultsShown(() => canShow);
    await t.pump(const Duration(seconds: 1));
  }

  TapCardTip launch() {
    final tip = TapCardTip();
    addTearDown(tip.dispose);
    return tip;
  }

  testWidgets('Yazarken çıkmaz, sonuçlar durunca çıkar, yeni aramada gider', (t) async {
    final tip = launch();
    tip.resultsShown(() => true);
    await t.pump(const Duration(milliseconds: 500));
    tip.hide();
    tip.resultsShown(() => true);
    await t.pump(const Duration(milliseconds: 500));
    expect(tip.value, isFalse);
    await t.pump(const Duration(milliseconds: 500));
    expect(tip.value, isTrue);
    tip.hide();
    expect(tip.value, isFalse);
  });

  testWidgets('Toplam üç aramada çıkar', (t) async {
    final tip = launch();
    for (var i = 1; i <= TapCardTip.maxTimes; i++) {
      await search(t, tip);
      expect(tip.value, isTrue);
      expect(await times(), i);
    }
    await search(t, tip);
    expect(tip.value, isFalse);
  });

  testWidgets('Uygun an değilse çıkmaz ve hak harcamaz', (t) async {
    final tip = launch();
    await search(t, tip, canShow: false);
    expect(tip.value, isFalse);
    expect(await times(), isNull);
  });

  testWidgets('Karta dokununca ya da kapatınca bir daha çıkmaz', (t) async {
    for (final end in [(TapCardTip x) => x.cardTapped(), (TapCardTip x) => x.close()]) {
      SharedPreferences.setMockInitialValues({});
      final tip = launch();
      await search(t, tip);
      end(tip);
      await t.pump();
      expect(tip.value, isFalse);
      final next = launch();
      await search(t, next);
      expect(next.value, isFalse);
    }
  });

  testWidgets('İpucu çıkmadan karta dokunana, daha önce kart açmış olana gösterilmez', (t) async {
    final tip = launch()..cardTapped();
    await search(t, tip);
    expect(tip.value, isFalse);

    SharedPreferences.setMockInitialValues({StickerIntro.timesKey: 1});
    final other = launch();
    await search(t, other);
    expect(other.value, isFalse);
  });

  testWidgets('Balon kartın altında yer açar; karta dokununca kart açılır, balon gider', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tip = launch();
    final opened = <bool>[];
    await t.pumpWidget(MaterialApp(
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: 1.3,
        maxScaleFactor: 1.3,
        child: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              SearchResultCard(
                word: _kitap,
                onTap: () {},
                showAddButton: false,
                onExpand: tip.cardTapped,
                onOpenChanged: opened.add,
                below: TapCardTipBar(tip: tip),
              ),
              const Text('sonraki'),
            ]),
          ),
        ),
      ),
    ));
    final close = find.byKey(const ValueKey('tap-tip-close'));
    final before = t.getTopLeft(find.text('sonraki')).dy;
    expect(close, findsNothing);

    await search(t, tip);
    await t.pumpAndSettle();
    expect(close, findsOneWidget);
    expect(t.getTopLeft(find.text('sonraki')).dy, greaterThan(before + 40));
    expect(t.takeException(), isNull);

    await t.tap(find.text('كِتَابٌ').first);
    await t.pumpAndSettle();
    expect(opened, [true]);
    expect(close, findsNothing);
    expect(await times(), TapCardTip.maxTimes);
  });
}
