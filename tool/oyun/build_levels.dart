// Kelime oyununun bölümlerini sözlükten üretir.
//
//   dart run tool/oyun/build_levels.dart          -> assets/data/oyun/<dil>.json yazar
//   dart run tool/oyun/build_levels.dart --dry    -> yalnız özet ve örnek basar
//   dart run tool/oyun/build_levels.dart --add fr bn -> bölümlere dokunmadan yeni dilin ipuçlarını yazar
//
// Her bölüm 5 kelimedir; bir kelime = [harekeli yazılış, ipucu (o dildeki kısa anlam)].
// Bütün dillerde aynı bölümde aynı kelimeler vardır.
//
// Sözlükte kelime sıklığı yok. Yaygınlık şuradan ölçülür: kelimenin (harekeli haliyle) sözlükteki
// 112 bin örnek cümlede, uygulamadaki okuma kitaplarında ve Kuran metninde kaç kez geçtiği.
// Okuma kitapları öğrenci seviyesinde olduğu için üç kat sayılır. Sayım harekeli yapılır ki
// eş yazılı kelimeler karışmasın (كَيْفَ "nasıl" ile كَيَّفَ "uyarladı" gibi).
// Yalnız sözlük biçimindeki kelimeler alınır: yalın tekil isim/sıfat ve mazi fiil.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';

const langs = ['tr', 'en', 'ar', 'id', 'ms', 'ur'];
const wordsPerLevel = 5;
const levelCount = 300;

final _marks = RegExp(r'[ً-ٰٟـۖ-ۭ]');
final _noise = RegExp(r'[ـٰٓ-ٟۖ-ۭ]');
final _markRun = RegExp(r'[ً-ْ]+');
final _arabicWord = RegExp(r'^[ء-ي]+$');
final _vocalRun = RegExp(r'[ء-ْ]+');
final _plainRun = RegExp(r'[ء-ي]+');

/// Harekesiz yazılış: oyunda çarka dizilen harfler.
String bare(String s) => s.replaceAll(_marks, '');

/// Hemze ve elif-i maksure farkları da silinir (eş yazılıları ayıklamak için).
String norm(String s) =>
    bare(s).replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ى', 'ي');

/// Harekeli metni karşılaştırılabilir yapar: süs işaretleri atılır, şedde harekeden önce gelir.
String canon(String s) => s
    .replaceAll(_noise, '')
    .replaceAll('ٱ', 'ا')
    .replaceAllMapped(_markRun, (m) {
      final marks = m.group(0)!.split('')..sort((a, b) => (a == 'ّ' ? 0 : 1) - (b == 'ّ' ? 0 : 1));
      return marks.join();
    });

/// Sondaki irab (hareke, tenvin, tenvin elifi) atılmış gövde: كِتَابٌ / كِتَابًا / الْكِتَابِ -> كِتَاب
String stem(String canonical) => canonical
    .replaceAll(RegExp('(ًا|اً)\$'), '')
    .replaceAll(RegExp('[ً-ِْ]+\$'), '');

/// Harf-i tarifi atar; şemsî harfteki şeddeyi de kaldırır (الشَّمْس -> شَمْس).
String? withoutArticle(String t) {
  String rest;
  if (t.startsWith('الْ')) {
    rest = t.substring(3);
  } else if (t.startsWith('ال')) {
    rest = t.substring(2);
  } else if (t.startsWith('لِلْ')) {
    rest = t.substring(4);
  } else if (t.startsWith('لِل')) {
    rest = t.substring(3);
  } else {
    return null;
  }
  if (rest.length > 1 && rest[1] == 'ّ') rest = rest[0] + rest.substring(2);
  return rest;
}

dynamic readXz(String path) =>
    jsonDecode(utf8.decode(XZDecoder().decodeBytes(File(path).readAsBytesSync())));

/// Dindar öğrenci kitlesi için uygun olmayan anlamlar oyuna alınmaz.
final _blocked = RegExp(
  r'cinsel|seks|fahişe|zina|orospu|tecavüz|şehvet|eşcinsel|livata|penis|vajina|meme|kadın organ|erkek organ|'
  r'\bsex|sexual|prostitut|whore|\brape|genital|erotic|\blust|adulter|fornicat|homosex|breast',
  caseSensitive: false,
);

/// Uzun anlam listesinden kısa ipucu: ilk birkaç anlam, en çok [maxLen] karakter.
String? clueOf(String raw, {required String sep, int maxLen = 40}) {
  var s = raw.split('||').first;
  s = s.replaceAll(RegExp(r'\s*[\(\[][^\)\]]*[\)\]]'), '').trim();
  final parts = s
      .split(RegExp(r'\s*[,;،؛/]\s*'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty || parts.first.length > 48) return null;
  final out = <String>[parts.first];
  var len = parts.first.length;
  for (final p in parts.skip(1)) {
    if (out.length >= 3 || len + sep.length + p.length > maxLen) break;
    if (out.contains(p)) continue;
    out.add(p);
    len += sep.length + p.length;
  }
  return out.join(sep);
}

/// Arapça–Arapça sözlükte ipucu tanımdır; cevabı içeren tanım ipucu olamaz.
String? arabicClue(Object? item, String answer) {
  if (item is! Map) return null;
  final target = norm(answer);
  for (final sense in item['s'] as List? ?? const []) {
    if (sense is! List || sense.isEmpty) continue;
    var def = (sense.first as String).trim().replaceAll(RegExp(r'[.。]+$'), '');
    // Uzun tanımın ilk cümleciği yeter.
    if (norm(def).length > 40) def = def.split(RegExp('[،؛]')).first.trim();
    final plain = norm(def);
    if (plain.length < 8 || plain.length > 50) continue;
    if (_plainRun.allMatches(plain).any((m) {
      final t = m.group(0)!;
      return t == target || t.endsWith(target) && t.length <= target.length + 3;
    })) {
      continue;
    }
    return def;
  }
  return null;
}

/// Sözlük biçimi mi: mazi fiil ya da yalın (merfu) isim/sıfat. Değilse null, öyleyse tür.
String? citationKind(Map<String, dynamic> w, String h) {
  final tur = '${(w['dilbilgiselOzellikler'] as Map?)?['tur'] ?? ''}';
  final c = canon(h);
  if (tur.contains('Fiil')) {
    final mazi = '${(w['fiilCekimler'] as Map?)?['maziForm'] ?? ''}';
    if (mazi.isEmpty || stem(canon(mazi)) != stem(c)) return null;
    return c.endsWith('َ') || c.endsWith('ى') || c.endsWith('ا') ? 'fiil' : null;
  }
  if (!(tur.contains('İsim') || tur.contains('Sıfat') || tur.contains('Mastar'))) return null;
  if (RegExp('Çoğul|Zamir|Harf|Cer|Özel').hasMatch(tur)) return null;
  // Yalın hal: tenvinli ötre (كِتَابٌ) ya da gayri munsarif ötre (أَحْمَرُ); zamir bitişmiş olmasın.
  if (c.endsWith('ٌ')) return 'isim';
  if (c.endsWith('ُ') && !RegExp('[هكي]ُ\$').hasMatch(c)) return 'isim';
  return null;
}

/// Yayındaki bölümleri (en.json) aynen koruyup [added] dillerinin ipuçlarını yazar. Kelimenin
/// kaydı, İngilizce ipucunu veren kayıttır; bölümler yeniden kurulsaydı oynayanların kaldığı
/// yerdeki kelimeler değişirdi.
void addLanguages(List<String> added) {
  final words = (readXz('assets/data/sozluk.json.xz') as List).cast<Map<String, dynamic>>();
  final english = readXz('assets/data/lang/en.json.xz') as List;
  final levels = jsonDecode(File('assets/data/oyun/en.json').readAsStringSync()) as List;
  final records = <String, int>{};
  for (var i = 0; i < words.length; i++) {
    final item = english[i];
    if (item is! List) continue;
    final clue = clueOf(item[0] as String, sep: ', ');
    if (clue != null) records.putIfAbsent('${(words[i]['harekeliKelime'] as String? ?? '').trim()}|$clue', () => i);
  }
  for (final lang in added) {
    final pack = readXz('assets/data/lang/$lang.json.xz') as List;
    final missing = <String>[];
    final data = [
      for (final level in levels)
        [
          for (final w in level as List)
            () {
              final i = records['${w[0]}|${w[1]}'];
              final item = i == null ? null : pack[i];
              final clue = item is List ? clueOf(item[0] as String, sep: ', ') : null;
              if (clue == null) missing.add('${w[0]} (${w[1]})');
              return [w[0], clue ?? w[1]];
            }(),
        ],
    ];
    final file = File('assets/data/oyun/$lang.json')..writeAsStringSync(jsonEncode(data));
    stdout.writeln('${file.path}: ${(file.lengthSync() / 1024).toStringAsFixed(0)} KB; '
        'ipucu bulunamayan (İngilizce kaldı): ${missing.length} ${missing.take(10).join(', ')}');
  }
}

void main(List<String> args) {
  final add = args.indexOf('--add');
  if (add >= 0) return addLanguages(args.sublist(add + 1));
  final dry = args.contains('--dry');
  final words = (readXz('assets/data/sozluk.json.xz') as List).cast<Map<String, dynamic>>();
  final packs = {
    for (final lang in langs.where((l) => l != 'tr'))
      lang: readXz('assets/data/lang/$lang.json.xz') as List,
  };

  // 1) Yaygınlık sayımı (harekeli gövdeye göre).
  // Gövde isimle fiili ayırmaz (عَمَلٌ "iş" ile عَمَلَ "yaptı" aynı gövde). Bu yüzden yalın üstünle
  // biten geçişler ayrıca sayılır: fiil yalnız onlardan, isim geri kalanından puan alır.
  final score = <String, double>{};
  final fatha = <String, double>{};
  var tokens = 0;
  void count(String text, double weight) {
    for (final m in _vocalRun.allMatches(canon(text))) {
      final t = m.group(0)!;
      if (bare(t).length < 3) continue;
      tokens++;
      void add(String form, double w) {
        final s = stem(form);
        score[s] = (score[s] ?? 0) + w;
      }

      add(t, 2 * weight);
      if (t.endsWith('َ')) {
        final s = stem(t);
        fatha[s] = (fatha[s] ?? 0) + 2 * weight;
      }
      final direct = withoutArticle(t);
      if (direct != null) add(direct, 2 * weight);
      for (final p in const ['وَ', 'فَ', 'بِ', 'لِ', 'كَ']) {
        if (!t.startsWith(p)) continue;
        final rest = t.substring(p.length);
        if (bare(rest).length < 3) continue;
        add(rest, weight);
        final r = withoutArticle(rest);
        if (r != null) add(r, weight);
      }
    }
  }

  for (final w in words) {
    for (final e in w['ornekCumleler'] as List? ?? const []) {
      if (e is Map) count('${e['arapcaCümle'] ?? e['arapcaCumle'] ?? ''}', 1);
    }
  }
  final afterExamples = tokens;
  count(File('assets/data/quran_text_pages.json').readAsStringSync(), 1);
  final afterQuran = tokens;
  for (final f in Directory('assets/books').listSync(recursive: true)) {
    if (f is File && (f.path.endsWith('.txt') || f.path.endsWith('full_book.json'))) {
      count(f.readAsStringSync(), 3);
    }
  }
  stdout.writeln('sayilan kelime: ornek $afterExamples, kuran ${afterQuran - afterExamples}, '
      'kitap ${tokens - afterQuran}');
  final daily = <String>{
    for (final d in jsonDecode(File('assets/data/gunun_kelimeleri.json').readAsStringSync()) as List)
      if (d is Map) stem(canon('${d['harekeliKelime'] ?? d['kelime'] ?? ''}')),
  };

  // 2) Adaylar: sözlük biçiminde tek kelime, 3-6 harf, her dilde ipucu var.
  final best = <String, ({String word, String key, String kind, double score, Map<String, String> clues})>{};
  final turStats = <String, int>{};
  var noClue = 0, notCitation = 0;
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final h = (w['harekeliKelime'] as String? ?? '').trim();
    final b = bare(h);
    if (b.length < 3 || b.length > 6 || !_arabicWord.hasMatch(b)) continue;
    if (b.startsWith('ال') || h == b) continue;
    final tur = '${(w['dilbilgiselOzellikler'] as Map?)?['tur'] ?? ''}';
    turStats[tur] = (turStats[tur] ?? 0) + 1;
    final kind = citationKind(w, h);
    if (kind == null) {
      notCitation++;
      continue;
    }
    final tr = w['anlam'] as String? ?? '';
    final en = packs['en']![i];
    if (tr.isEmpty || en is! List) continue;
    if (_blocked.hasMatch(tr) || _blocked.hasMatch(en[0] as String)) continue;

    final st = stem(canon(h));
    final all = score[st] ?? 0, asVerb = fatha[st] ?? 0;
    final raw = kind == 'fiil' && canon(h).endsWith('َ')
        ? max(0.0, asVerb - 0.25 * (all - asVerb))
        : kind == 'isim'
            ? all - 0.7 * asVerb
            : all;
    final s = raw * (daily.contains(st) ? 1.5 : 1) + (daily.contains(st) ? 40 : 0);
    final key = norm(b);
    final old = best[key];
    if (old != null && old.score >= s) continue;

    final clues = <String, String>{};
    for (final lang in langs) {
      String? c;
      if (lang == 'tr') {
        c = clueOf(tr, sep: ', ');
      } else if (lang == 'ar') {
        c = arabicClue(packs['ar']![i], b);
      } else {
        final item = packs[lang]![i];
        if (item is List && (item[0] as String).isNotEmpty) {
          c = clueOf(item[0] as String, sep: lang == 'ur' ? '، ' : ', ');
        }
      }
      if (c == null) break;
      clues[lang] = c;
    }
    if (clues.length != langs.length) {
      noClue++;
      continue;
    }
    best[key] = (word: h, key: key, kind: kind, score: s, clues: clues);
  }
  // Sıfatın müennesi (جَدِيدَةٌ) eriliyle aynı ipucunu verir; erili varsa müennesi alınmaz.
  // Düzenli çoğullar (عَلَامَاتٌ) tekilin tekrarıdır; onlar da alınmaz.
  best.removeWhere((key, c) {
    if (key.endsWith('ات') && RegExp(r'(lar|ler)$').hasMatch(c.clues['tr']!.split(',').first)) return true;
    if (!key.endsWith('ة')) return false;
    final masculine = best[key.substring(0, key.length - 1)];
    return masculine != null && masculine.clues['tr']!.split(',').first == c.clues['tr']!.split(',').first;
  });
  final candidates = best.values.toList()..sort((a, b) => b.score.compareTo(a.score));

  // 3) En yaygınları al, kolaydan zora diz, 5'erli bölümlere ayır.
  // Zorluk: yaygınlık sırası + harf sayısı; çoğul kelimeler (kırık çoğul bilgisi ister) biraz geriye.
  final total = min(levelCount * wordsPerLevel, candidates.length);
  final picked = candidates.take(total).toList();
  double lengthScore(int n) => const {3: 0.0, 4: 0.1, 5: 0.35, 6: 0.6}[n]!;
  final plural = RegExp(r'(lar|ler)$');
  final difficulty = <String, double>{
    for (var r = 0; r < picked.length; r++)
      picked[r].key: 0.6 * r / picked.length +
          0.4 * lengthScore(bare(picked[r].word).length) +
          (plural.hasMatch(picked[r].clues['tr']!.split(',').first) ? 0.12 : 0),
  };
  picked.sort((a, b) => difficulty[a.key]!.compareTo(difficulty[b.key]!));
  final levels = <List<({String word, String key, String kind, double score, Map<String, String> clues})>>[];
  for (var i = 0; i + wordsPerLevel <= picked.length; i += wordsPerLevel) {
    final level = picked.sublist(i, i + wordsPerLevel)
      ..sort((a, b) => bare(a.word).length.compareTo(bare(b.word).length));
    levels.add(level);
  }

  final topTur = turStats.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  stdout.writeln('turler: ${topTur.take(25).map((e) => '${e.key}:${e.value}').join(' | ')}');
  stdout.writeln('sozluk: ${words.length} kayit; sozluk bicimi degil: $notCitation; '
      'ipucu eksik: $noClue; aday: ${candidates.length}');
  final byLen = <int, int>{}, byKind = <String, int>{};
  for (final c in picked) {
    byLen[bare(c.word).length] = (byLen[bare(c.word).length] ?? 0) + 1;
    byKind[c.kind] = (byKind[c.kind] ?? 0) + 1;
  }
  stdout.writeln('secilen: ${picked.length} kelime, ${levels.length} bolum; harf: $byLen; tur: $byKind');
  stdout.writeln('en dusuk puan: ${picked.isEmpty ? 0 : candidates[total - 1].score}');
  stdout.writeln('ilk 40: ${candidates.take(40).map((c) => '${c.word}(${c.score.round()})').join(' ')}');
  for (final n in [0, 1, 2, 3, 9, 29, 49, 99, 149, 199, 249, 299]) {
    if (n >= levels.length) continue;
    stdout.writeln('bolum ${n + 1}: ${levels[n].map((c) => '${c.word} = ${c.clues['tr']}').join(' | ')}');
  }
  for (final lang in ['en', 'ar', 'id', 'ur']) {
    if (levels.length < 20) break;
    stdout.writeln('$lang bolum 20: ${levels[19].map((c) => '${c.word} = ${c.clues[lang]}').join(' | ')}');
  }
  if (dry) return;

  Directory('assets/data/oyun').createSync(recursive: true);
  for (final lang in langs) {
    final data = [
      for (final level in levels) [for (final c in level) [c.word, c.clues[lang]]],
    ];
    final file = File('assets/data/oyun/$lang.json')..writeAsStringSync(jsonEncode(data));
    stdout.writeln('${file.path}: ${(file.lengthSync() / 1024).toStringAsFixed(0)} KB');
  }
}
