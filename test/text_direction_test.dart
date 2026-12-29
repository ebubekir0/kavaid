import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/utils/text_direction.dart';

void main() {
  test('metnin yönü kendi harflerinden gelir', () {
    expect(textDirectionOf('What is your name?'), TextDirection.ltr);
    expect(textDirectionOf('Öğrenci dersi yazdı.'), TextDirection.ltr);
    expect(textDirectionOf('لکھنا، درج کرنا'), TextDirection.rtl);
    expect(textDirectionOf('كِتَابٌ'), TextDirection.rtl);
    // İçinde Latin harf geçen anlam (harf-i cerli) soldan sağa okunur
    expect(textDirectionOf('to believe in (بـ)'), TextDirection.ltr);
    expect(textDirectionOf(''), TextDirection.ltr);
  });

  test('iki dilli satır arayüzün yönünü alır, Arapçasız satır soldan sağa', () {
    expect(lineDirectionOf('كِتَابٌ — book'), isNull);
    expect(lineDirectionOf('Only English.'), TextDirection.ltr);
  });

  test('arama kutusu: yazılana göre; boşken arayüzün yönü', () {
    for (final rtlUi in [true, false]) {
      expect(inputDirectionOf('كتاب', rtlUi: rtlUi), TextDirection.rtl);
      expect(inputDirectionOf('book', rtlUi: rtlUi), TextDirection.ltr);
      expect(inputDirectionOf('পানি', rtlUi: rtlUi), TextDirection.ltr);
      expect(inputDirectionOf('à', rtlUi: rtlUi), TextDirection.ltr);
    }
    expect(inputDirectionOf('', rtlUi: true), TextDirection.rtl);
    expect(inputDirectionOf('', rtlUi: false), TextDirection.ltr);
  });

  testWidgets('arayüzün başladığı kenar', (tester) async {
    for (final (direction, align) in [
      (TextDirection.rtl, TextAlign.right),
      (TextDirection.ltr, TextAlign.left),
    ]) {
      late TextAlign seen;
      await tester.pumpWidget(
        Directionality(
          textDirection: direction,
          child: Builder(
            builder: (context) {
              seen = uiStartAlign(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(seen, align);
    }
  });
}
