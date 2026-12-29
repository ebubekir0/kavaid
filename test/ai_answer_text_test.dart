import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/widgets/ai_answer_text.dart';

void main() {
  test('markdown temizlenir, maddeler ayrılır, fazla boş satır teke iner', () {
    final lines = parseAnswer(
      '**Kitap** demektir.\n\n\n- كِتَابٌ — kitap\n* قَلَمٌ — kalem\n## Not\n\n',
    );
    expect(lines.map((l) => l.text).toList(), [
      'Kitap demektir.',
      '',
      'كِتَابٌ — kitap',
      'قَلَمٌ — kalem',
      'Not',
    ]);
    expect(lines.map((l) => l.isBullet).toList(), [
      false,
      false,
      true,
      true,
      false,
    ]);
  });

  test('harekeli Arapça cümle tek parça olarak ayrılır', () {
    expect(arabicParts('قَرَأْتُ الْكِتَابَ — Kitabı okudum.'), [
      'قَرَأْتُ الْكِتَابَ',
    ]);
    expect(arabicParts('Sadece Türkçe.'), isEmpty);
  });

  test('Arapça kısımlar ayrı stille işaretlenir', () {
    const arabic = TextStyle(fontFamily: 'ScheherazadeNew');
    final spans = answerSpans(
      'Örnek: كِتَابٌ demek',
      arabic,
    ).cast<TextSpan>().toList();
    expect(spans.map((s) => s.text).toList(), ['Örnek: ', 'كِتَابٌ', ' demek']);
    expect(spans[1].style, arabic);
    expect(spans[0].style, isNull);
  });

  test('örnek cümlenin çevirisi ayrı tutulur, Arapça cümle değişmez', () {
    expect(
      isolateTranslation('مَا اسْمُكَ؟ — What is your name?'),
      'مَا اسْمُكَ؟ — \u2066What is your name?\u2069',
    );
    for (final line in ['كِتَابٌ — کتاب', 'جملة بلا ترجمة.', 'book — كِتَابٌ']) {
      expect(isolateTranslation(line), line);
    }
  });

  testWidgets('sağdan sola arayüzde çevirinin noktası sonda kalır', (tester) async {
    const line = 'قَرَأْتُ كِتَابًا. — I read a book.';
    for (final direction in TextDirection.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: const AiAnswerText(text: line, color: Color(0xFF000000)),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(find.byType(RichText));
      final shown = paragraph.text.toPlainText();
      double left(String part) {
        final i = shown.lastIndexOf(part);
        return paragraph.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).first.left;
      }

      expect(left('.'), greaterThan(left('I read')), reason: '$direction');
    }
  });
}
