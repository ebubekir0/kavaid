// Yazılar her telefonda aynı görünsün: uygulama telefonun kendi yazı tipine bel bağlamaz.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/models/word_model.dart';
import 'package:kavaid/utils/app_fonts.dart';
import 'package:kavaid/widgets/search_result_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_plugins.dart';

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final families = {
    for (final m in RegExp(r'^\s*- family: (\S+)', multiLine: true).allMatches(pubspec)) m[1]!,
  };

  test('yazı tipi dosyaları telefonun açabildiği türdendir (WOFF değil)', () {
    final files = [
      for (final m in RegExp(r'- asset: (assets/fonts/\S+)').allMatches(pubspec)) File(m[1]!),
    ];
    expect(files, isNotEmpty);
    for (final file in files) {
      final head = file.readAsBytesSync().sublist(0, 4);
      expect(
        [0x00010000, 0x4F54544F], // TrueType, OpenType
        contains(head.fold<int>(0, (n, b) => n << 8 | b)),
        reason: '${file.path} yüklenmez, yazılar telefonun kendi yazı tipine düşer',
      );
    }
  });

  test('kodda adı geçen her yazı tipi uygulamanın içindedir', () {
    const systemAllowed = {'monospace'}; // yalnız geliştirici ekranları
    final missing = <String>[
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final m in RegExp("fontFamily: '([^']+)'").allMatches(file.readAsStringSync()))
            if (!families.contains(m[1]) && !systemAllowed.contains(m[1])) '${file.path}: ${m[1]}',
    ];
    expect(missing, isEmpty);
  });

  test('Roboto\'da olmayan harflerin yazı tipleri de uygulamanın içindedir', () {
    expect(families, containsAll([AppFonts.family, ...AppFonts.fallback]));
  });

  testWidgets('kelime kartındaki her yazının yazı tipi bellidir', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await setUpFakePlugins();
    const word = WordModel(
      kelime: 'كتب',
      harekeliKelime: 'كَتَبَ',
      anlam: 'yazdı, kaydetti||HARFI_CER:إلى=...e yazmak',
      koku: 'كتب',
      dilbilgiselOzellikler: {'tur': 'Mazî Fiil'},
      ornekCumleler: [
        {'arapcaCumle': 'كَتَبَ الطَّالِبُ الدَّرْسَ.', 'turkceCeviri': 'Öğrenci dersi yazdı.'},
      ],
    );
    for (final open in [false, true]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          home: Scaffold(
            body: SingleChildScrollView(child: SearchResultCard(word: word, onTap: () {}, initiallyExpanded: open)),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final seen = <String>[];
      void check(InlineSpan span, String? inherited) {
        if (span is! TextSpan) return;
        final family = span.style?.fontFamily ?? inherited;
        final text = span.text ?? '';
        if (text.trim().isNotEmpty) {
          seen.add(text);
          if (family != 'MaterialIcons') expect(families, contains(family), reason: '"$text"');
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          check(child, family);
        }
      }

      for (final paragraph in tester.allRenderObjects.whereType<RenderParagraph>()) {
        check(paragraph.text, null);
      }
      expect(seen.join(' '), contains('yazdı'));
    }
  });
}
