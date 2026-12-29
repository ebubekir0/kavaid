import 'dart:convert';
import 'dart:isolate';

import 'package:archive/archive.dart' show XZDecoder;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/embedded_words_meta.dart';
import '../data/lang_packs_meta.dart';
import 'english_forms.dart';

/// Maddedeki bir Arapça karşılık. [record]: sözlük verisindeki kaydı; kendi kaydı yoksa null.
typedef ArabicEquivalent = ({String text, int? record});

/// Bir türdeki (isim, fiil…) karşılıklar, kullanım sıklığına göre.
@immutable
class EnglishGroup {
  const EnglishGroup(this.type, this.ipa, this.items);

  /// n v a r pron prep part int dem rel num expr
  final String type;

  /// Bu türde okunuş farklıysa (record: isim /ˈrekərd/, fiil /rəˈkɔːrd/); aynıysa boş.
  final String ipa;
  final List<ArabicEquivalent> items;
}

/// Dizindeki bir İngilizce madde.
@immutable
class EnglishEntry {
  const EnglishEntry(this.word, this.ipa, this.groups, this.examples);

  final String word;

  /// Amerikan okunuşu; bilinmiyorsa boş.
  final String ipa;
  final List<EnglishGroup> groups;

  /// Örnek cümlelerin yeri: hangi kaydın kaçıncı örneği.
  final List<({int record, int index})> examples;

  /// "to book" yazana önce fiil, "a book" yazana önce isim.
  EnglishEntry startingWith(String type) => EnglishEntry(word, ipa, [
        ...groups.where((g) => g.type == type),
        ...groups.where((g) => g.type != type),
      ], examples);
}

/// Aranan yazının açtığı madde. [formOf]: yazılan biçim maddenin çekimiyse o biçim (went → go).
typedef EnglishMatch = ({EnglishEntry entry, String? formOf});

/// İngilizce–Arapça yönün dizini (`tool/i18n/build_en_index.py` üretir, biçimi orada yazılı).
/// Karşılıklar sözlüğün kendi kayıtlarıdır; dizin yalnız kurulduğu sözlük sürümüyle kullanılır.
class EnglishIndex {
  EnglishIndex._(this._keys, this._lines);

  static const asset = 'assets/data/lang/en_ar.txt.xz';
  static const _format = 'kavaid-en-ar-1';

  final List<String> _keys; // küçük harfli maddeler, sıralı
  final List<String> _lines;

  /// Dizinin kurulu olması gereken sözlük sürümü ([EmbeddedWords.currentVersion], İngilizce için).
  static String get dictionaryVersion => '${embeddedWordsVersion}_en_${langPacks['en']!.version}';

  static Future<EnglishIndex?>? _loading;

  /// Dizini ilk istendiğinde arka planda çözer; veri bu sözlük sürümünün değilse null.
  static Future<EnglishIndex?> load() => _loading ??= _load();

  static Future<EnglishIndex?> _load() async {
    try {
      final data = await rootBundle.load(asset);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final version = dictionaryVersion;
      return await Isolate.run(() => decode(bytes, version));
    } catch (e) {
      debugPrint('❌ EnglishIndex: $e');
      return null;
    }
  }

  @visibleForTesting
  static EnglishIndex? decode(Uint8List xz, String version) {
    final lines = const LineSplitter().convert(utf8.decode(XZDecoder().decodeBytes(xz)));
    if (lines.first != '$_format\t$version') return null;
    lines.removeAt(0);
    return EnglishIndex._(
      [for (final line in lines) line.substring(0, line.indexOf('\t')).toLowerCase()],
      lines,
    );
  }

  /// Dizindeki bütün maddeler (denetim için).
  @visibleForTesting
  Iterable<EnglishEntry> get entries => _keys.map(_entry).nonNulls;

  /// [query] için gösterilecek maddeler, önemli olan önce. Çekimli biçimde yalın hâl de gelir:
  /// went → go; building → building, build.
  List<EnglishMatch> find(String query) {
    final q = normalize(query);
    final direct = _find(q);
    if (direct.isNotEmpty) return direct;
    final space = q.indexOf(' ');
    final type = space < 0 ? null : _leadingWords[q.substring(0, space)];
    if (type == null) return const [];
    return [
      for (final m in _find(q.substring(space + 1))) (entry: m.entry.startingWith(type), formOf: m.formOf),
    ];
  }

  static const _leadingWords = {'to': 'v', 'a': 'n', 'an': 'n', 'the': 'n'};

  /// [prefix] ile başlayan başka maddeler, yaygın olan önce.
  List<EnglishEntry> startingWith(String prefix, {required int limit, Iterable<String> except = const []}) {
    final p = normalize(prefix);
    if (p.isEmpty) return const [];
    final skip = {for (final w in except) w.toLowerCase()};
    final found = <(int, int)>[]; // (ağırlık, yer)
    for (var i = _firstAtOrAfter(p); i < _keys.length && _keys[i].startsWith(p); i++) {
      if (_isEntry(_lines[i]) && !skip.contains(_keys[i]) && !_isPlural(i)) found.add((_weight(_lines[i]), i));
    }
    found.sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : a.$2.compareTo(b.$2));
    return [for (final (_, i) in found.take(limit)) _parse(_lines[i])];
  }

  /// Tekilinin maddesi de olan çoğul (books) öneri listesinde yer tutmaz; aranınca açılır.
  bool _isPlural(int i) {
    final links = _lines[i].split('\t')[5];
    return links.isNotEmpty &&
        regularEnglishBases(_keys[i]).any((b) => b.kind == 'pl' && links.split(',').contains('>${b.word}'));
  }

  static String normalize(String query) => query
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+$', unicode: true), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  List<EnglishMatch> _find(String word) {
    final line = _line(word);
    List<EnglishMatch> bases(Iterable<String> words) =>
        [for (final w in words) if (_entry(w) case final entry?) (entry: entry, formOf: word)];

    if (line == null) return word.contains(' ') ? _findPhrase(word) : bases(_regularBases(word));
    if (!_isEntry(line)) {
      // '=color' aynı kelimenin başka yazımı, '>go' yalın biçimi
      final target = line.substring(word.length + 2);
      return line[word.length + 1] == '=' ? _find(target) : bases(target.split(','));
    }
    final links = line.split('\t')[5].split(',');
    Iterable<String> marked(String mark) => links.where((l) => l.startsWith(mark)).map((l) => l.substring(1));
    return [...bases(marked('<')), (entry: _parse(line), formOf: null), ...bases(marked('>'))];
  }

  /// Maddesi olmayan öbek: çekimliyse yalını (looked at → look at), edatlıysa edatsızı (impose on → impose).
  List<EnglishMatch> _findPhrase(String phrase) {
    final space = phrase.indexOf(' ');
    final rest = phrase.substring(space + 1);
    final first = [
      for (final m in _find(phrase.substring(0, space)))
        if (m.entry.groups.any((g) => g.type == 'v' || g.type == 'a'))
          (entry: m.entry.startingWith('v'), formOf: m.formOf),
    ];
    for (final m in first) {
      if (_entry('${m.entry.word} $rest') case final entry?) return [(entry: entry, formOf: phrase)];
    }
    return _prepositions.contains(rest) ? first : const [];
  }

  // 'of' yok: kind of, set of, state of başka anlamdadır
  static const _prepositions = {
    'for', 'to', 'with', 'from', 'at', 'about', 'on', 'upon', 'in', 'into', 'against', 'over', 'by', //
  };

  /// Dizinde yazılı olmayan kurallı biçimin yalınları: o türde maddesi olanların en yaygını.
  /// Üretici aynı kuralla denetler (build_en_index.py: runtime_bases).
  List<String> _regularBases(String form) {
    final best = <(String, String), (String, int)>{};
    for (final base in regularEnglishBases(form)) {
      var word = base.word;
      var line = _line(word);
      if (line != null && line.startsWith('=', word.length + 1)) {
        word = line.substring(word.length + 2); // colours → colour → color
        line = _line(word);
      }
      if (line == null || !_isEntry(line)) continue;
      if (!_parse(line).groups.any((g) => g.type == base.type)) continue;
      final weight = _weight(line);
      final key = (base.type, base.kind);
      if (weight > (best[key]?.$2 ?? -1)) best[key] = (word, weight);
    }
    final found = best.values.indexed.toList()
      ..sort((a, b) => a.$2.$2 != b.$2.$2 ? b.$2.$2.compareTo(a.$2.$2) : a.$1.compareTo(b.$1));
    return {for (final (_, (word, _)) in found) word}.toList();
  }

  EnglishEntry? _entry(String word) {
    final line = _line(word);
    return line == null || !_isEntry(line) ? null : _parse(line);
  }

  String? _line(String word) {
    final i = _firstAtOrAfter(word);
    return i < _keys.length && _keys[i] == word ? _lines[i] : null;
  }

  int _firstAtOrAfter(String word) {
    var low = 0, high = _keys.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_keys[mid].compareTo(word) < 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  /// Yalnız başka maddeye gönderen satırlarda ağırlık yoktur.
  static bool _isEntry(String line) {
    final c = line.codeUnitAt(line.indexOf('\t') + 1);
    return c >= 0x30 && c <= 0x39;
  }

  static int _weight(String line) {
    final start = line.indexOf('\t') + 1;
    return int.parse(line.substring(start, line.indexOf('\t', start)));
  }

  static EnglishEntry _parse(String line) {
    final f = line.split('\t');
    return EnglishEntry(f[0], f[2], [
      for (final group in f[3].split('|')) _parseGroup(group),
    ], [
      for (final ref in f[4].split(','))
        if (ref.isNotEmpty)
          (record: int.parse(ref.split('.').first), index: int.parse(ref.split('.').last)),
    ]);
  }

  static EnglishGroup _parseGroup(String group) {
    final colon = group.indexOf(':');
    final head = group.substring(0, colon).split('/');
    return EnglishGroup(head.first, head.length > 1 ? head[1] : '', [
      for (final item in group.substring(colon + 1).split(';'))
        if (item.split('#') case [final text, ...final record])
          (text: text, record: record.isEmpty ? null : int.parse(record.first)),
    ]);
  }
}
