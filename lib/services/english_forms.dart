/// Kurallı çekimlenmiş İngilizce kelimenin olası yalın biçimleri: books → book, stopped → stop.
/// Düzensizler (went, better) dizinin kendisinde yazılıdır (english_index.dart).
/// tool/i18n/en_index/english.py: regular_bases ile birebir aynı olmalı; dizin oradaki hâle göre kurulur.
library;

/// [type]: dizindeki tür harfi (n, v, a). [kind]: çekimin adı (pl, 3s, past, ing, cmp, sup).
typedef EnglishBase = ({String word, String type, String kind});

const _esEndings = ['ses', 'xes', 'zes', 'ches', 'shes', 'oes'];

/// [w] küçük harfli tek kelimedir. Öncelik sırasıyla; kelimenin gerçekten var olduğuna dizin bakar.
List<EnglishBase> regularEnglishBases(String w) {
  final out = <EnglishBase>[];
  void add(String base, String type, String kind) {
    final item = (word: base, type: type, kind: kind);
    if (base.length >= 2 && !out.contains(item)) out.add(item);
  }

  String cut(int n) => w.substring(0, w.length - n);
  String at(int fromEnd) => w[w.length - fromEnd];
  final n = w.length;

  if (w.endsWith('s') && !w.endsWith('ss') && n > 3) {
    for (final (type, kind) in const [('n', 'pl'), ('v', '3s')]) {
      if (w.endsWith('ies') && n > 4) add('${cut(3)}y', type, kind);
      if (_esEndings.any(w.endsWith)) add(cut(2), type, kind);
      add(cut(1), type, kind);
    }
  }
  if (w.endsWith('ed') && n > 3) {
    if (w.endsWith('ied') && n > 4) add('${cut(3)}y', 'v', 'past');
    add(cut(1), 'v', 'past');
    add(cut(2), 'v', 'past');
    if (n > 4 && at(3) == at(4)) add(cut(3), 'v', 'past');
    if (w.endsWith('cked')) add(cut(3), 'v', 'past');
  }
  if (w.endsWith('ing') && n > 4) {
    if (w.endsWith('ying')) add('${cut(4)}ie', 'v', 'ing');
    add('${cut(3)}e', 'v', 'ing');
    add(cut(3), 'v', 'ing');
    if (n > 5 && at(4) == at(5)) add(cut(4), 'v', 'ing');
    if (w.endsWith('cking')) add(cut(4), 'v', 'ing');
  }
  for (final (suffix, kind) in const [('er', 'cmp'), ('est', 'sup')]) {
    if (!w.endsWith(suffix) || n <= suffix.length + 2) continue;
    final s = cut(suffix.length);
    if (s.endsWith('i')) add('${s.substring(0, s.length - 1)}y', 'a', kind);
    add('${s}e', 'a', kind);
    add(s, 'a', kind);
    if (s.length > 2 && s[s.length - 1] == s[s.length - 2]) add(s.substring(0, s.length - 1), 'a', kind);
  }
  return out;
}
