import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/features/sticker/sticker_art.dart';
import 'package:kavaid/features/sticker/sticker_label.dart';
import 'package:kavaid/features/sticker/sticker_pack.dart';
import 'package:kavaid/models/word_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  WordModel word(String meaning) => WordModel(kelime: 'قهوة', anlam: meaning, bulunduMu: true);

  test('Kelimenin altına sözlük dilindeki ilk karşılık yazılır', () {
    expect(StickerLabels.of(word('kahve, kahve çekirdeği, kafe'), lang: 'tr').initial, 'Kahve');
    expect(StickerLabels.of(word('iyi, güzel'), lang: 'tr').initial, 'İyi');
    expect(StickerLabels.of(word('ılık'), lang: 'tr').initial, 'Ilık');
    expect(StickerLabels.of(word('ice cream'), lang: 'en').initial, 'Ice cream');
    expect(StickerLabels.of(word('شکریہ، آپ کا شکریہ'), lang: 'ur').choices, ['شکریہ', 'آپ کا شکریہ']);
  });

  test('Arapça–Arapça sözlükte yazı kapalı başlar, İngilizce karşılık seçilebilir', () {
    final labels = StickerLabels.of(word('coffee, cafe'), lang: 'ar');
    expect(labels.initial, isEmpty);
    expect(labels.choices, ['Coffee', 'Cafe']);
  });

  test('İlk yazı tipi nesih ve yazılıdır, ikincisi yazısız gelir', () {
    expect(StickerFont.values.take(2), [StickerFont.nesih, StickerFont.baloo]);
    expect(StickerFont.values.where((f) => !f.withLabel), [StickerFont.baloo]);
  });

  test('Çok uzun karşılık atlanır, tekrar edilmez; boş anlam hata vermez', () {
    final labels = StickerLabels.of(word('bir şeyi uzun uzun anlatan çok ama çok uzun açıklama, kısa, Kısa...'), lang: 'tr');
    expect(labels.choices, ['Kısa']);
    expect(StickerLabels.of(word(''), lang: 'tr').initial, isEmpty);
  });

  test('Çıkartmada kelime karttaki gibi harekeli, noktalama işaretsiz yazılır', () {
    String arabic(String kelime, String voweled) =>
        StickerLabels.arabicOf(WordModel(kelime: kelime, harekeliKelime: voweled, anlam: '', bulunduMu: true));
    expect(arabic('ما رايك', 'مَا رَأْيُكَ ؟'), 'مَا رَأْيُكَ');
    expect(arabic('الحمد لله', 'ٱلْحَمْدُ لِلّٰهِ'), 'الْحَمْدُ لِلّٰهِ');
    expect(arabic('قهوة', ''), 'قهوة');
  });

  group('Çıkartma paketi', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('cikartma'));
    tearDown(() => folder.deleteSync(recursive: true));

    Future<void> add(StickerPack pack, String key) => pack.add(
          name: 'Kavaid',
          key: key,
          webp: Uint8List.fromList(key.codeUnits),
          altText: key,
          trayIcon: () async => Uint8List(1),
        );
    List<String> onDisk() => [
          for (final f in folder.listSync())
            if (f.path.endsWith('.webp')) f.uri.pathSegments.last,
        ];

    test('En yeni çıkartma başa gelir, her değişiklikte sürüm artar, paket saklanır', () async {
      final pack = await StickerPack.openIn(folder);
      await add(pack, 'a');
      await add(pack, 'b');
      final reopened = await StickerPack.openIn(folder);
      expect(reopened.version, 2);
      expect(reopened.files, pack.files);
      expect(File('${folder.path}/${reopened.files.first}').readAsStringSync(), 'b');
    });

    test('Aynı çıkartma iki kez girmez, eskisinin dosyası silinir', () async {
      final pack = await StickerPack.openIn(folder);
      await add(pack, 'a');
      await add(pack, 'b');
      await add(pack, 'a');
      expect(pack.length, 2);
      expect(File('${folder.path}/${pack.files.first}').readAsStringSync(), 'a');
      expect(onDisk(), unorderedEquals(pack.files));
    });

    test("WhatsApp sınırı 30: dolunca en eski düşer", () async {
      final pack = await StickerPack.openIn(folder);
      for (var i = 0; i < 32; i++) {
        await add(pack, '$i');
      }
      expect(pack.length, StickerPack.maxStickers);
      expect(File('${folder.path}/${pack.files.last}').readAsStringSync(), '2');
      expect(onDisk().length, StickerPack.maxStickers);
    });
  });

  test('Yazının kapladığı alan yazı tipinin satırından değil boyadan ölçülür', () {
    const width = 40, height = 30;
    final pixels = Uint8List(width * height * 4);
    void dot(int x, int y) => pixels[(y * width + x) * 4 + 3] = 255;
    dot(5, 3); // harfin çok üstünde bir hareke
    dot(31, 22);
    expect(StickerArt.inkBounds(pixels, width, height), const ui.Rect.fromLTRB(5, 3, 32, 23));
    expect(StickerArt.inkBounds(Uint8List(16), 2, 2), const ui.Rect.fromLTWH(0, 0, 2, 2));
  });
}
