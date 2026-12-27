import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/rendering.dart' show CustomPainter;

/// Çıkartmadaki Arapça yazının seçilebilen yazı tipleri; ilki varsayılan. Flutter'da harekeli denenen
/// 40 yazı tipinden harekesi harfin üstünde doğru duranlar; Amiri, Changa ve Lemonada bu yüzden yok.
/// Hepsi uygulamanın içinde (pubspec.yaml).
enum StickerFont {
  nesih,
  baloo,
  lalezar,
  rakkas,
  nastaliq;

  /// Seçilince kelimenin altında anlamı da yazılır mı? İkinci yazı tipi yazısız gelir.
  bool get withLabel => this != baloo;

  TextStyle style(double fontSize, Color color) => switch (this) {
        nesih => TextStyle(fontFamily: 'ScheherazadeNew', fontSize: fontSize, fontWeight: FontWeight.w700, color: color),
        baloo => TextStyle(fontFamily: 'BalooBhaijaan2', fontSize: fontSize, fontWeight: FontWeight.w800, color: color),
        lalezar => TextStyle(fontFamily: 'Lalezar', fontSize: fontSize, color: color),
        rakkas => TextStyle(fontFamily: 'Rakkas', fontSize: fontSize, color: color),
        nastaliq => TextStyle(fontFamily: 'NotoNastaliqUrdu', fontSize: fontSize, fontWeight: FontWeight.w700, color: color),
      };
}

/// Bir çıkartmanın çizimi: harekeli Arapça kelime ve (istenirse) altında kullanıcının dilinde anlamı,
/// ikisi de beyaz kenarlı. Tuval 512 x 512 (WhatsApp ölçüsü).
class StickerArt {
  StickerArt._(this._outline, this._ink);

  static const double size = 512;
  static const Rect page = Rect.fromLTWH(0, 0, size, size);

  /// Kelimenin seçilebilen renkleri; ilki varsayılan. Hepsi beyaz kenarın içinde rahat okunur.
  static const colors = [
    Color(0xFF1F2A44), // lacivert
    Color(0xFF1469D8), // mavi
    Color(0xFF0B8A83), // turkuaz
    Color(0xFF1E8E3E), // yeşil
    Color(0xFFE07A00), // turuncu
    Color(0xFFD32F2F), // kırmızı
    Color(0xFFD63384), // pembe
    Color(0xFF6F42C1), // mor
  ];

  /// WhatsApp beyaz kenar öneriyor (en az 8 piksel); koyu zeminde yazı kaybolmasın.
  static const double _edge = 10;
  static const double _margin = 16;
  static const Color _labelColor = Color(0xFF3A3F4B);

  /// Hazır resimler (yazı ve beyaz kenarı) bu katta tutulur: önizleme keskin görünsün.
  static const double _detail = 2;

  final ui.Image _outline;
  final ui.Image _ink;

  static TextPainter _layout(String text, TextStyle style, {double maxWidth = double.infinity, int maxLines = 1}) =>
      TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: _rtl.hasMatch(text) ? TextDirection.rtl : TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: maxLines,
        ellipsis: '…',
      )..layout(maxWidth: maxWidth);

  static final _rtl = RegExp('[\u0590-\u08FF]');

  static Future<StickerArt> build({
    required String arabic,
    String label = '',
    StickerFont font = StickerFont.nesih,
    Color? color,
  }) async {
    final labelPainter = label.trim().isEmpty ? null : _layoutLabel(label);
    const labelGap = 12.0;
    final labelHeight = labelPainter == null ? 0.0 : labelPainter.height + labelGap;
    final room = size - 2 * (_margin + _edge) - labelHeight;

    final lines = await _wordLines(arabic, font, color ?? colors.first, room);
    const lineGap = 22.0;
    final width = lines.map((l) => l.bounds.width).reduce(math.max);
    final height = lines.fold(0.0, (h, l) => h + l.bounds.height) + lineGap * (lines.length - 1);
    final k = math.min(math.min((size - 2 * (_margin + _edge)) / width, room / height), 1.2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_detail);
    var y = (size - height * k - labelHeight) / 2;
    for (final line in lines) {
      final corner = Offset(size / 2 - line.bounds.center.dx * k, y - line.bounds.top * k);
      canvas.drawImageRect(
        line.image,
        Offset.zero & Size(line.image.width.toDouble(), line.image.height.toDouble()),
        corner & Size(line.image.width * k, line.image.height * k),
        Paint()..filterQuality = FilterQuality.medium,
      );
      y += (line.bounds.height + lineGap) * k;
    }
    labelPainter?.paint(canvas, Offset((size - labelPainter.width) / 2, y - lineGap * k + labelGap));
    final ink = await _toImage(recorder, size * _detail, size * _detail);
    for (final line in lines) {
      line.image.dispose();
    }
    labelPainter?.dispose();

    return StickerArt._(await _outlineOf(ink), ink);
  }

  /// Alttaki yazı: tek satıra sığacak kadar küçülür, çok uzunsa iki satır.
  static TextPainter _layoutLabel(String label) {
    TextStyle style(double fontSize) => StickerFont.baloo.style(fontSize, _labelColor).copyWith(height: 1.15);
    for (var fontSize = 62.0; fontSize >= 42; fontSize -= 4) {
      final painter = _layout(label, style(fontSize));
      if (painter.width <= 430) return painter;
      painter.dispose();
    }
    return _layout(label, style(42), maxWidth: 440, maxLines: 2);
  }

  /// Yazının beyaz kenarı: beyaz silueti bir çember boyunca damgalanır.
  static Future<ui.Image> _outlineOf(ui.Image ink) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final white = Paint()..colorFilter = const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn);
    for (var i = 0; i < 32; i++) {
      final a = i * math.pi / 16;
      canvas.drawImage(ink, Offset(math.cos(a), math.sin(a)) * _edge * _detail, white);
    }
    return _toImage(recorder, ink.width.toDouble(), ink.height.toDouble());
  }

  static Future<ui.Image> _toImage(ui.PictureRecorder recorder, double width, double height) async {
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width.ceil(), height.ceil());
    } finally {
      picture.dispose();
    }
  }

  /// Uzun sözler (ör. "ما شاء الله") en büyük görünecekleri sayıda satıra bölünür (en çok üç).
  static Future<List<({ui.Image image, Rect bounds})>> _wordLines(String arabic, StickerFont font, Color color, double room) async {
    final style = font.style(240, color);
    final words = arabic.trim().split(RegExp(r'\s+'));
    var best = [words.join(' ')];
    var bestScale = 0.0;
    // Kelimeler arasındaki her boşluk ya satır sonu ya değil: en çok 5 kelimede 16 dizilişe bakılır.
    final gaps = math.min(words.length - 1, 4);
    for (var mask = 0; mask < 1 << gaps; mask++) {
      final lines = <String>[words.first];
      for (var i = 1; i < words.length; i++) {
        if (i <= gaps && mask & 1 << (i - 1) != 0) {
          lines.add(words[i]);
        } else {
          lines.last += ' ${words[i]}';
        }
      }
      if (lines.length > 3) continue;
      var width = 0.0;
      for (final line in lines) {
        final painter = _layout(line, style);
        width = math.max(width, painter.width);
        painter.dispose();
      }
      // Harekeli bir satır yazı boyunun 1,3 katı kadar yer tutar.
      final scale = math.min((size - 52) / width, room / (lines.length * style.fontSize! * 1.3));
      if (scale > bestScale * 1.02) {
        bestScale = scale;
        best = lines;
      }
    }
    return [for (final line in best) await _drawLine(line, style)];
  }

  /// Yazı tipi seçicisindeki örnek: kelimenin yalnız boyalı alanı (harekesi kesilmez, boşluğu yok).
  static Future<ui.Image> sample(String word, StickerFont font) async {
    final line = await _drawLine(word, font.style(120, const Color(0xFF000000)));
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImage(line.image, -line.bounds.topLeft, Paint());
    final image = await _toImage(recorder, line.bounds.width, line.bounds.height);
    line.image.dispose();
    return image;
  }

  /// Tek satır yazının resmi ve harflerle harekelerin gerçekten kapladığı alan. Yazı tipinin satır
  /// yüksekliği kullanılamaz: hareke onun dışına taşabiliyor, harekesiz yazıda da boşluk kalıyor.
  static Future<({ui.Image image, Rect bounds})> _drawLine(String text, TextStyle style) async {
    final pad = style.fontSize! * 0.7; // hareke satırın bu kadar dışına taşabilir
    final painter = _layout(text, style);
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), Offset(pad, pad));
    final image = await _toImage(recorder, painter.width + 2 * pad, painter.height + 2 * pad);
    painter.dispose();
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return (image: image, bounds: inkBounds(pixels!.buffer.asUint8List(), image.width, image.height));
  }

  /// Boyalı piksellerin çevresi; hiç boya yoksa resmin tamamı.
  static Rect inkBounds(Uint8List rgba, int width, int height) {
    var left = width, top = height, right = 0, bottom = 0;
    for (var y = 0, i = 3; y < height; y++) {
      for (var x = 0; x < width; x++, i += 4) {
        if (rgba[i] < 40) continue;
        if (x < left) left = x;
        if (x >= right) right = x + 1;
        if (y < top) top = y;
        bottom = y + 1;
      }
    }
    return right == 0
        ? Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble())
        : Rect.fromLTRB(left.toDouble(), top.toDouble(), right.toDouble(), bottom.toDouble());
  }

  void paint(Canvas canvas) {
    final sheet = Rect.fromLTWH(0, 0, _ink.width.toDouble(), _ink.height.toDouble());
    final smooth = Paint()..filterQuality = FilterQuality.medium;
    canvas.drawImageRect(_outline, sheet, page, smooth);
    canvas.drawImageRect(_ink, sheet, page, smooth);
  }

  /// 512 x 512 çıkartma; [background] verilmezse zemini saydam.
  Future<ui.Image> image({Color? background}) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (background != null) canvas.drawColor(background, BlendMode.src);
    paint(canvas);
    return _toImage(recorder, size, size);
  }

  void dispose() {
    _outline.dispose();
    _ink.dispose();
  }
}

/// Çıkartmayı bulunduğu karenin boyunda çizer.
class StickerPainter extends CustomPainter {
  const StickerPainter(this.art);

  final StickerArt art;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / StickerArt.size);
    art.paint(canvas);
  }

  @override
  bool shouldRepaint(StickerPainter old) => old.art != art;
}
