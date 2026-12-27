import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/utils/hide_on_scroll.dart';
import 'package:kavaid/widgets/collapsing_header.dart';

void main() {
  late HideOnScroll bar;
  setUp(() => bar = HideOnScroll());
  const closed = CollapsingHeader.searchHeight - CollapsingHeader.tabsHeight;

  Widget page({int rows = 40, bool tabs = true, Widget search = const Text('arama')}) => MaterialApp(
        home: Scaffold(
          body: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              bar.onScroll(n);
              return false;
            },
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (n) {
                bar.onMetricsChanged(n);
                return false;
              },
              child: CustomScrollView(
                physics: const ClampingScrollPhysics(),
                slivers: [
                  CollapsingHeader(
                    color: Colors.blue,
                    search: search,
                    tabs: tabs ? const Text('sekmeler') : null,
                  ),
                  SliverList.builder(itemCount: rows, itemBuilder: (_, i) => SizedBox(height: 80, child: Text('$i'))),
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> scroll(WidgetTester tester, double dy) async {
    await tester.timedDrag(find.byType(CustomScrollView), Offset(0, dy), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  testWidgets('Aşağı kaydırınca çubuk gizlenir ve sekmeler arama satırının altına girer', (tester) async {
    await tester.pumpWidget(page());
    expect(tester.getTopLeft(find.text('sekmeler')).dy, CollapsingHeader.searchHeight);

    await scroll(tester, -400);
    expect(bar.value, isTrue);
    expect(tester.getTopLeft(find.text('sekmeler')).dy, closed);
    expect(tester.getTopLeft(find.text('arama')).dy, 0);

    // Listenin ortasında küçük bir yukarı kaydırma hiçbirini geri getirmez.
    await scroll(tester, 35);
    expect(bar.value, isTrue);
    expect(tester.getTopLeft(find.text('sekmeler')).dy, closed);

    // Belirgin bir yukarı kaydırma alt çubuğu getirir; sekmeler listenin başını bekler.
    await scroll(tester, 90);
    expect(bar.value, isFalse);
    expect(tester.getTopLeft(find.text('sekmeler')).dy, closed);
    await scroll(tester, 1000);
    expect(tester.getTopLeft(find.text('sekmeler')).dy, CollapsingHeader.searchHeight);
  });

  testWidgets('Sekmeler parmakla birlikte kayar, yarıda bırakılınca en yakın uca gider', (tester) async {
    await tester.pumpWidget(page());
    double tabs() => tester.getTopLeft(find.text('sekmeler')).dy;
    double list() => tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    // Parmak basılıyken satır listenin kaydığı kadar kayar.
    final finger = await tester.startGesture(const Offset(200, 400));
    await finger.moveBy(const Offset(0, -20));
    await finger.moveBy(const Offset(0, -12));
    await tester.pump();
    expect(list(), inExclusiveRange(0, CollapsingHeader.tabsHeight));
    expect(tabs(), CollapsingHeader.searchHeight - list());
    await finger.moveBy(const Offset(0, 8));
    await tester.pump(const Duration(seconds: 1));
    await finger.up();
    await tester.pumpAndSettle();
    expect(list(), 0);
    expect(tabs(), CollapsingHeader.searchHeight);

    final second = await tester.startGesture(const Offset(200, 400));
    await second.moveBy(const Offset(0, -20));
    await second.moveBy(const Offset(0, -20));
    await tester.pump(const Duration(seconds: 1));
    expect(list(), lessThan(CollapsingHeader.tabsHeight));
    await second.up();
    await tester.pumpAndSettle();
    expect(list(), CollapsingHeader.tabsHeight);
    expect(tabs(), closed);
  });

  testWidgets('Kaydırılmış listede arama kutusuna dokununca liste yerinde kalır', (tester) async {
    await tester.pumpWidget(page(search: const TextField()));
    await scroll(tester, -400);
    final before = tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, before);
  });

  testWidgets('Liste kısalıp kaydırılamaz olunca çubuk geri gelir', (tester) async {
    await tester.pumpWidget(page());
    await scroll(tester, -400);
    expect(bar.value, isTrue);
    await tester.pumpWidget(page(rows: 2));
    await tester.pumpAndSettle();
    expect(bar.value, isFalse);
  });

  testWidgets('Sekmesiz sözlükte yalnız arama satırı kalır', (tester) async {
    await tester.pumpWidget(page(tabs: false));
    expect(tester.getTopLeft(find.text('0')).dy, CollapsingHeader.searchHeight);
    await scroll(tester, -200);
    expect(tester.getTopLeft(find.text('arama')).dy, 0);
  });
}
