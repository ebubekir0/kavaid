import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter/services.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/embedded_words.dart';
import '../../models/word_model.dart';
import '../../services/database_service.dart';
import '../../services/language_service.dart';
import '../../utils/text_direction.dart';

/// Soru çeşitleri.
enum QuestionKind {
  meaning,
  reverse,
  plural,
  singular,
  present,
  pastOf,
  infinitive,
  verbOf,
  imperative,
  conjugation,
  preposition,
  phrase,
  sentence,
  sentenceMeaning,
  sentenceReverse,
  root,
  sameRoot,
  family,
  wordType;

  /// Ekrandaki üç sorunun geldiği üç grup: anlam, dil bilgisi, kullanım ve kök. Çeşitler yazılış
  /// sırasıyla döner; harf-i cer sorusu iki kat sık çıksın diye iki yerdedir.
  static const groups = [
    [meaning, reverse, phrase, sentenceMeaning, sentenceReverse],
    [plural, preposition, present, singular, infinitive, pastOf, preposition, imperative, wordType, verbOf, conjugation],
    [sentence, root, family, sameRoot],
  ];

  /// Soru metninde sözlükten gelen çeviri görünür; arayüz dili sözlük dilinden farklıysa sorulmaz.
  /// Arapça arayüz istisna: sözlüğü Arapça–İngilizcedir, İngilizce karşılık Arapça soruda sorulur
  /// (كيف نقول «book» بالعربية؟).
  bool get showsTranslation => this == reverse || this == sentenceReverse;

  /// Cevabı bir çeviri olanlar; anlamı da Arapça olan sözlükte sorulmaz.
  bool get needsTranslation => switch (this) {
    reverse || phrase || sentenceMeaning || sentenceReverse => true,
    _ => false,
  };
}

/// Ana ekrandaki hazır soru. Cevabı sözlük kartında yazar; yapay zekâ kullanılmaz.
class DictionaryQuestion {
  const DictionaryQuestion(this.kind, this.word, {String? shown, String? query, this.meaning = ''})
    : arabic = shown ?? word,
      query = query ?? word;

  final QuestionKind kind;

  /// Cevabın yazdığı kartın harekeli kelimesi.
  final String word;

  /// Soruda görünen Arapça: kelimenin kendisi, çoğulu, kökü ya da bir cümle.
  final String arabic;

  /// Dokununca aranacak metin: kelime ya da kök.
  final String query;

  /// Anlamdan sorulan soruda gösterilen metin.
  final String meaning;

  /// Kelimenin kartı açık gelsin; kök sorularında liste gösterilir.
  bool get opensCard => query == word;

  /// Soru metninde Arapça kısmın yeri; o kısım kendi yazı tipiyle çizilir.
  static const slot = '\uFFFC';

  String template(AppLocalizations t) => switch (kind) {
    QuestionKind.meaning || QuestionKind.phrase => t.soruAnlam(slot),
    QuestionKind.reverse || QuestionKind.sentenceReverse => t.soruTers(_shownMeaning),
    QuestionKind.plural => t.soruCogul(slot),
    QuestionKind.singular => t.soruTekil(slot),
    QuestionKind.present => t.soruMuzari(slot),
    QuestionKind.pastOf => t.soruMuzariden(slot),
    QuestionKind.infinitive => t.soruMastar(slot),
    QuestionKind.verbOf => t.soruMastardan(slot),
    QuestionKind.imperative => t.soruEmir(slot),
    QuestionKind.conjugation => t.soruCekim(slot),
    QuestionKind.preposition => t.soruHarfiCer(slot),
    QuestionKind.sentence => t.soruCumle(slot),
    QuestionKind.sentenceMeaning => t.soruCumleAnlam(slot),
    QuestionKind.root => t.soruKok(slot),
    QuestionKind.sameRoot => t.soruAyniKok(slot),
    QuestionKind.family => t.soruKokten(slot),
    QuestionKind.wordType => t.soruTur(slot),
  };

  /// Arapça soru içindeki İngilizce karşılık kendi yönünde ayrı tutulur; yoksa cümlenin sonundaki
  /// "?" ya da "!" başına geçiyor («What is your name?»).
  String get _shownMeaning => LanguageService().isRtl && !isArabicScript(meaning)
      ? '${Unicode.LRI}$meaning${Unicode.PDI}'
      : meaning;

  /// Ekranda okunan düz metin.
  String text(AppLocalizations t) => template(t).replaceFirst(slot, arabic);

  DictionaryQuestion _as(QuestionKind kind, {String? shown, String meaning = ''}) =>
      DictionaryQuestion(kind, word, shown: shown ?? arabic, query: query, meaning: meaning);

  List<String> _toJson() => [kind.name, word, arabic, query, meaning];

  static DictionaryQuestion _fromJson(List<Object?> json) {
    final [kind, word, shown, query, meaning] = json.cast<String>();
    return DictionaryQuestion(QuestionKind.values.byName(kind), word, shown: shown, query: query, meaning: meaning);
  }
}

/// Hazır soruları üretir. Kelimeler assets/data/sorular.json içindedir
/// (tool/soru_kelimeleri.py yazar); internet gerekmez.
///
/// Üç soru [lifetime] boyunca aynı kalır, uygulama kapansa da değişmez; [renew] hemen yenisini
/// getirir. Bir çeşitteki sorular bitmeden o çeşitte soru yinelenmez.
class DictionaryQuestions {
  DictionaryQuestions({Future<WordModel?> Function(String word)? lookUp, DateTime Function()? now})
    : _lookUp = lookUp ?? _dictionaryWord,
      _now = now ?? DateTime.now;

  static final instance = DictionaryQuestions();

  static const lifetime = Duration(hours: 4);

  static const _listKey = 'soru_hapi_liste';
  static const _positionsKey = 'soru_hapi_sira';
  static const _seedKey = 'soru_hapi_tohum';
  static const _maxMeaningLength = 24;
  static const _maxSentenceLength = 36;

  final Future<WordModel?> Function(String word) _lookUp;
  final DateTime Function() _now;

  Future<Map<QuestionKind, List<DictionaryQuestion>>>? _pools;
  Future<List<DictionaryQuestion>>? _pending;
  ({DateTime at, String lang, List<DictionaryQuestion> questions})? _list;

  /// Bellekteki geçerli liste; ekran beklemeden çizilsin diye.
  List<DictionaryQuestion> get ready => _isFresh ? _list!.questions : const [];

  /// Arayüz ve sözlük dili; biri değişince sorular yenilenir.
  static String get _lang => '${l10n.localeName}/${EmbeddedWords.currentLang}';

  bool get _isFresh {
    final list = _list;
    if (list == null || list.lang != _lang) return false;
    final age = _now().difference(list.at);
    return !age.isNegative && age < lifetime;
  }

  /// Geçerli liste; süresi dolduysa ya da sözlük dili değiştiyse yenisi.
  Future<List<DictionaryQuestion>> current() async {
    if (_isFresh) return _list!.questions;
    return _pending ??= _restoreOrCreate().whenComplete(() => _pending = null);
  }

  /// Yenile düğmesi: süresi dolmadan yeni üç soru.
  Future<List<DictionaryQuestion>> renew() =>
      _pending ??= SharedPreferences.getInstance().then(_createAndSave).whenComplete(() => _pending = null);

  Future<List<DictionaryQuestion>> _restoreOrCreate() async {
    final prefs = await SharedPreferences.getInstance();
    _list ??= _decode(prefs.getString(_listKey));
    return _isFresh ? _list!.questions : _createAndSave(prefs);
  }

  Future<List<DictionaryQuestion>> _createAndSave(SharedPreferences prefs) async {
    final at = _now(), lang = _lang;
    final questions = await _create(prefs);
    _list = (at: at, lang: lang, questions: questions);
    await prefs.setString(
      _listKey,
      jsonEncode({
        'at': at.millisecondsSinceEpoch,
        'lang': lang,
        'q': [for (final q in questions) q._toJson()],
      }),
    );
    return questions;
  }

  static ({DateTime at, String lang, List<DictionaryQuestion> questions})? _decode(String? saved) {
    if (saved == null) return null;
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      return (
        at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
        lang: json['lang'] as String,
        questions: [for (final q in json['q'] as List) DictionaryQuestion._fromJson(q as List)],
      );
    } catch (_) {
      return null; // Eski sürümün kaydı; yeni liste kurulur
    }
  }

  Future<List<DictionaryQuestion>> _create(SharedPreferences prefs) async {
    final seed = prefs.getInt(_seedKey) ?? Random().nextInt(1 << 30);
    final positions = {
      for (final entry in prefs.getStringList(_positionsKey) ?? const <String>[])
        if (entry.split(':') case [final kind, final at]) kind: int.tryParse(at) ?? 0,
    };

    int step(String key) => positions.update(key, (at) => at + 1, ifAbsent: () => 1) - 1;

    final ui = l10n.localeName, dictionary = EmbeddedWords.currentLang;
    final translates = dictionary == ui || (ui == 'ar' && dictionary == 'en');
    bool canAsk(QuestionKind kind) =>
        dictionary == 'ar' ? !kind.needsTranslation : translates || !kind.showsTranslation;

    final picked = <DictionaryQuestion>[];
    final all = await pools();
    final round = step('tur');
    for (final group in QuestionKind.groups) {
      final kinds = group.where(canAsk).toList();
      final kind = kinds[round % kinds.length];
      final pool = all[kind]!;
      DictionaryQuestion question;
      do {
        final at = step(kind.name);
        question = ([...pool]..shuffle(Random(seed + kind.index + 97 * (at ~/ pool.length))))[at % pool.length];
        // Üç soruda aynı kelime iki kez geçmez.
      } while (picked.any((q) => q.word == question.word));
      picked.add(question);
    }
    await prefs.setInt(_seedKey, seed);
    await prefs.setStringList(_positionsKey, [for (final e in positions.entries) '${e.key}:${e.value}']);
    return Future.wait(picked.map(_withMeaning));
  }

  Future<Map<QuestionKind, List<DictionaryQuestion>>> pools() => _pools ??= _load();

  static Future<Map<QuestionKind, List<DictionaryQuestion>>> _load() async {
    final entries = jsonDecode(await rootBundle.loadString('assets/data/sorular.json')) as List;
    final pools = {for (final kind in QuestionKind.values) kind: <DictionaryQuestion>[]};
    final families = <String>{};
    for (final entry in entries.cast<Map<String, dynamic>>()) {
      final word = entry['w'] as String;
      void add(QuestionKind kind, {Object? shown, String? query}) =>
          pools[kind]!.add(DictionaryQuestion(kind, word, shown: shown as String?, query: query));

      add(QuestionKind.meaning);
      add(QuestionKind.sentence);
      add(QuestionKind.wordType);
      if (entry.containsKey('t')) add(QuestionKind.reverse);
      // Çoğul ya da mastar başka bir kelimeyle ortaksa yerinde 1 yazar; tersinden sorulmaz.
      if (entry['c'] case final plural?) {
        add(QuestionKind.plural);
        if (plural is String) add(QuestionKind.singular, shown: plural);
      }
      if (entry['m'] case final present?) {
        add(QuestionKind.present);
        add(QuestionKind.pastOf, shown: present);
      }
      if (entry['s'] case final infinitive?) {
        add(QuestionKind.infinitive);
        if (infinitive is String) add(QuestionKind.verbOf, shown: infinitive);
      }
      if (entry.containsKey('e')) {
        add(QuestionKind.imperative);
        if (entry.containsKey('s')) add(QuestionKind.conjugation);
      }
      if (entry['p'] case final List prepositions) {
        add(QuestionKind.preposition);
        for (final preposition in prepositions) {
          add(QuestionKind.phrase, shown: '$word\u00A0$preposition');
        }
      }
      if (entry['x'] case final sentence?) {
        add(QuestionKind.sentenceMeaning, shown: sentence);
        add(QuestionKind.sentenceReverse, shown: sentence);
      }
      if (entry['k'] case final String root) {
        add(QuestionKind.root);
        add(QuestionKind.sameRoot, query: root);
        // Kök harfleri satır sonunda ayrılmasın diye bölünmez boşlukla.
        if (families.add(root)) add(QuestionKind.family, shown: root.split('').join('\u00A0'), query: root);
      }
    }
    return pools;
  }

  /// Anlamdan sorulan soruya sözlükteki çeviriyi koyar; çeviri yoksa ya da uzunsa aynı kelimeye
  /// Arapçadan soru sorar.
  Future<DictionaryQuestion> _withMeaning(DictionaryQuestion question) async {
    switch (question.kind) {
      case QuestionKind.reverse:
        final meaning = ((await _lookUp(question.word))?.anlam ?? '').split('||').first.split(RegExp('[,،;؛]')).first.trim();
        if (meaning.isEmpty || meaning.length > _maxMeaningLength) return question._as(QuestionKind.meaning);
        return question._as(QuestionKind.reverse, meaning: meaning);
      case QuestionKind.sentenceReverse:
        final example = (await _lookUp(question.word))?.ornekCumleler?.where(
          (o) => _withoutStop(o['arapcaCumle'] ?? o['arapcaCümle']) == question.arabic,
        );
        final meaning = _withoutStop(example?.firstOrNull?['turkceCeviri'] ?? example?.firstOrNull?['turkceAnlam']);
        if (meaning.isEmpty || meaning.length > _maxSentenceLength) return question._as(QuestionKind.sentenceMeaning);
        return question._as(QuestionKind.sentenceReverse, meaning: meaning);
      default:
        return question;
    }
  }

  static String _withoutStop(Object? sentence) => '${sentence ?? ''}'.trim().replaceFirst(RegExp(r'[.।۔]+$'), '');

  static Future<WordModel?> _dictionaryWord(String word) async {
    try {
      return await DatabaseService.instance.getWordByHarekeliKelime(word).timeout(const Duration(seconds: 1));
    } catch (_) {
      return null; // İlk açılışta sözlük daha kuruluyor; sorular onu beklemesin
    }
  }
}
