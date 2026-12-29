import 'dart:convert';

import 'package:archive/archive.dart' show XZDecoder;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/embedded_words_meta.dart';

/// Sözlük kayıtlarının uygulamanın örnek cümlelerinde ne sıklıkta geçtiği (tool/i18n/build_en_index.py
/// üretir). Aynı kelimenin birkaç kaydı varken aramada yaygın yazılan gösterilsin diyedir:
/// havaalanı → مَطَارٌ, hatalı kopyası مَتَارٌ değil.
abstract final class WordUsage {
  static const asset = 'assets/data/kullanim.txt.xz';
  static const _format = 'kavaid-kullanim-1';

  static Future<List<int>>? _loading;

  /// Sözlük sırasıyla her kaydın değeri, 2·log₂(1 + geçtiği cümle); veri bu sözlük sürümünün değilse boş.
  static Future<List<int>> load() => _loading ??= _load();

  static Future<List<int>> _load() async {
    try {
      final data = await rootBundle.load(asset);
      return decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (e) {
      debugPrint('❌ WordUsage: $e');
      return const [];
    }
  }

  @visibleForTesting
  static List<int> decode(Uint8List xz) {
    final [head, values, ...] = const LineSplitter().convert(ascii.decode(XZDecoder().decodeBytes(xz)));
    if (head != '$_format\t$embeddedWordsVersion') return const [];
    return [for (final c in values.codeUnits) c - 0x61];
  }
}
