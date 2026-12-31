import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/features/intro/share_intro.dart';
import 'package:kavaid/features/sticker/sticker_intro.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/services/word_share_service.dart';
import 'package:kavaid/widgets/search_result_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kitap = WordModel(kelime: 'كتاب', harekeliKelime: 'كِتَابٌ', anlam: 'kitap');
const _kahve = WordModel(kelime: 'قهوة', harekeliKelime: 'قَهْوَةٌ', anlam: 'kahve');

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

  Future<int?> times() async => (await SharedPreferences.getInstance()).getInt(ShareIntro.timesKey);

  group('Sıra', () {
    Future<bool> turn(int stickers, int shares, {bool supported = true}) {
      SharedPreferences.setMockInitialValues({StickerIntro.timesKey: stickers, ShareIntro.timesKey: shares});
      return ShareIntro.isTurn(stickersSupported: supported);
    }

    test('Önce çıkartma, sonra açılıştan açılışa sırayla', () async {
      expect(await turn(0, 0), isFalse);
      expect(await turn(1, 0), isTrue);
      expect(await turn(1, 1), isFalse);
      expect(await turn(2, 1), isTrue);
    });

    test('Çıkartma tanıtımı bittiyse paylaşmanın, paylaşma bittiyse çıkartmanın', () async {
      expect(await turn(StickerIntro.maxTimes, 0), isTrue);
      expect(await turn(StickerIntro.maxTimes, 2), isTrue);
      expect(await turn(0, ShareIntro.maxTimes), isFalse);
      expect(await turn(StickerIntro.maxTimes, ShareIntro.maxTimes), isFalse);
    });

    test('iPhone ya da WhatsApp yoksa hemen paylaşmanın', () async {
      expect(await turn(0, 0, supported: false), isTrue);
      whatsApp = false;
      expect(await turn(0, 0), isTrue);
      expect(await turn(0, 2), isTrue);
    });
  });

  group('Tanıtım kartı', () {
    late ShareIntro intro;
    WordModel? tried;
    final tryButton = find.byKey(const ValueKey('share-intro-try'));

    double ring(WidgetTester t, WordModel word) => t
        .widget<AnimatedOpacity>(find.descendant(
          of: find.byKey(ValueKey(word.kelime)),
          matching: find.ancestor(
            of: find.byKey(const ValueKey('share-highlight')),
            matching: find.byType(AnimatedOpacity),
          ),
        ))
        .opacity;

    Future<void> show(WidgetTester t, {double textScale = 1, bool active = true}) async {
      tried = null;
      intro = ShareIntro();
      addTearDown(intro.dispose);
      await t.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: TickerMode(
            enabled: active,
            child: Scaffold(
              body: Stack(children: [
                SingleChildScrollView(
                  child: Column(children: [
                    for (final word in [_kitap, _kahve])
                      SearchResultCard(
                        key: ValueKey(word.kelime),
                        word: word,
                        onTap: () {},
                        showAddButton: false,
                        initiallyExpanded: true,
                        shareHighlight: intro,
                      ),
                  ]),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: ShareIntroBar(intro: intro, onTry: (word) => tried = word),
                ),
              ]),
            ),
          ),
        ),
      ));
      intro.cardOpened(_kitap);
      await t.pump(const Duration(milliseconds: 800));
      expect(tryButton, findsNothing, reason: 'Önce kart yerine otursun');
      await t.pump(const Duration(milliseconds: 200));
      if (active) await t.pump(const Duration(milliseconds: 500));
    }

    testWidgets('O kelimeyle açılır, yalnız onun paylaş simgesi halkalanır, süresi dolunca gider', (t) async {
      await show(t);
      expect(await times(), 1);
      expect(ring(t, _kitap), 1);
      expect(ring(t, _kahve), 0);
      await t.tap(tryButton);
      expect(tried, same(_kitap));

      await t.pump(const Duration(seconds: 10));
      await t.pump(const Duration(seconds: 1));
      expect(tryButton, findsNothing);
      expect(ring(t, _kitap), 0);

      intro.cardOpened(_kahve);
      await t.pump(const Duration(seconds: 2));
      expect(intro.value, isNull, reason: 'Aynı açılışta ikinci kez çıkmaz');
    });

    testWidgets('Çarpıyla ya da aşağı kaydırarak kapanır, bir daha çıkmaz', (t) async {
      await show(t);
      await t.tap(find.byKey(const ValueKey('share-intro-close')));
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
      expect(await times(), ShareIntro.maxTimes);

      SharedPreferences.setMockInitialValues({});
      await show(t);
      await t.fling(tryButton, const Offset(0, 200), 1500);
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
      expect(await times(), ShareIntro.maxTimes);

      final next = ShareIntro()..cardOpened(_kitap);
      addTearDown(next.dispose);
      await t.pump(const Duration(seconds: 2));
      expect(next.value, isNull);
    });

    testWidgets('Paylaşma penceresi başka yerden açılınca da gider, bir daha çıkmaz', (t) async {
      await show(t);
      final context = t.element(find.byType(Scaffold));
      WordShareService.share(context, _kitap);
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
      expect(find.byKey(const ValueKey('share-confirm')), findsOneWidget);
      expect(await times(), ShareIntro.maxTimes);
    });

    testWidgets('Klavye yüzünden ekranda yokken istenirse gelince gösterilir', (t) async {
      final late = ShareIntro()..cardOpened(_kitap);
      addTearDown(late.dispose);
      await t.pump(const Duration(seconds: 1));
      expect(late.value, same(_kitap));
      await t.pumpWidget(MaterialApp(home: Scaffold(body: ShareIntroBar(intro: late, onTry: (_) {}))));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(tryButton, findsOneWidget);
      expect(await times(), 1);
      late.hide();
      await t.pumpAndSettle();
      expect(tryButton, findsNothing);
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
      await show(t, textScale: 1.3);
      expect(tryButton, findsOneWidget);
      expect(t.takeException(), isNull);
      intro.hide();
      await t.pumpAndSettle();
    });
  });
}
