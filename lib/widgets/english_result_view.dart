import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/word_model.dart';
import '../services/dialect_tts_service.dart';
import '../services/english_dictionary.dart';
import '../services/english_index.dart';
import '../utils/performance_utils.dart';
import '../utils/word_type_label.dart';
import 'search_result_card_parts.dart';

/// Kelimenin sözlük kartını kurar; [open]: açık başlasın.
typedef WordCardBuilder = Widget Function(WordModel word, {required Key key, required bool open});

/// İngilizce aramanın sonucu: madde kartları, karşılıkların sözlük kartları ve aynı harflerle
/// başlayan başka İngilizce kelimeler.
class EnglishResultView extends StatefulWidget {
  const EnglishResultView({
    super.key,
    required this.result,
    required this.isDarkMode,
    required this.cardBuilder,
    required this.onWord,
  });

  final EnglishResult result;
  final bool isDarkMode;
  final WordCardBuilder cardBuilder;

  /// Başka bir İngilizce kelimeye dokunuldu.
  final ValueChanged<String> onWord;

  @override
  State<EnglishResultView> createState() => _EnglishResultViewState();
}

class _EnglishResultViewState extends State<EnglishResultView> {
  static final _tts = DialectTTSService();

  // Karşılığa her dokunuşta sayısı artar: kart yeniden, açık olarak kurulur.
  final Map<int, int> _opened = {};
  final Map<int, GlobalKey> _places = {};

  void _speak(String english) => _tts.speak(english, languageCode: 'en-US');

  /// Karşılığa dokunuldu: aşağıdaki kartı açılır ve görünür yere kaydırılır.
  void _open(int record) {
    setState(() => _opened[record] = (_opened[record] ?? 0) + 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _places[record]?.currentContext;
      if (card != null && card.mounted) {
        Scrollable.ensureVisible(card, alignment: 0.1, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final card in result.cards)
          EnglishEntryCard(
            card: card,
            isDarkMode: widget.isDarkMode,
            onSpeak: _speak,
            onEquivalent: (record) => result.words.containsKey(record) ? _open(record) : null,
          ),
        for (final MapEntry(key: record, value: word) in result.words.entries)
          KeyedSubtree(
            key: _places.putIfAbsent(record, GlobalKey.new),
            child: widget.cardBuilder(
              word,
              key: ValueKey((record, _opened[record])),
              open: _opened.containsKey(record),
            ),
          ),
        if (result.others.isNotEmpty)
          EnglishWordList(words: result.others, isDarkMode: widget.isDarkMode, onWord: widget.onWord),
      ],
    );
  }
}

/// İngilizce madde: kelime, okunuşu, türüne göre Arapça karşılıkları ve örnekleri.
class EnglishEntryCard extends StatelessWidget {
  const EnglishEntryCard({
    super.key,
    required this.card,
    required this.isDarkMode,
    required this.onSpeak,
    required this.onEquivalent,
  });

  final EnglishCard card;
  final bool isDarkMode;
  final ValueChanged<String> onSpeak;

  /// Kaydı olan bir Arapça karşılığa dokunuldu.
  final ValueChanged<int> onEquivalent;

  @override
  Widget build(BuildContext context) {
    final c = WordCardColors.of(context, isDarkMode);
    final entry = card.entry;
    return _Surface(
      colors: c,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _headword(c, entry)),
              IconButton(
                key: const ValueKey('english-speak'),
                tooltip: l10n.dinle,
                onPressed: () => onSpeak(entry.word),
                icon: Icon(Icons.volume_up, size: 22, color: c.accent),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          if (card.formOf case final form?)
            Text(
              l10n.englishFormOf(form, entry.word),
              style: TextStyle(fontSize: 13, height: 1.4, color: c.secondary),
            ),
          for (final group in entry.groups) _group(c, group),
          for (final (i, example) in card.examples.indexed) ...[
            Container(
              height: 1,
              margin: EdgeInsets.only(top: i == 0 ? 10 : 8, bottom: 8),
              color: c.hairline,
            ),
            _example(c, example),
          ],
        ],
      ),
    );
  }

  /// "book /bʊk/": soldan sağa yazılır, kartın başladığı kenara yaslanır.
  Widget _headword(WordCardColors c, EnglishEntry entry) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text.rich(
          TextSpan(
            text: entry.word,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: c.primary),
            children: [
              if (entry.ipa.isNotEmpty)
                TextSpan(
                  text: '  /${entry.ipa}/',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w400, color: c.secondary),
                ),
            ],
          ),
          key: const ValueKey('english-headword'),
          textDirection: TextDirection.ltr,
        ),
      );

  Widget _group(WordCardColors c, EnglishGroup group) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 6, end: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 34),
                child: WordTypeChip(englishTypeLabel(group.type), isDarkMode: isDarkMode),
              ),
            ),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (group.ipa.isNotEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Text(
                        '/${group.ipa}/',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 13.5, color: c.secondary),
                      ),
                    ),
                  for (final (i, item) in group.items.indexed)
                    InkWell(
                      onTap: item.record == null ? null : () => onEquivalent(item.record!),
                      borderRadius: BorderRadius.circular(6),
                      child: Text(
                        i == group.items.length - 1 ? item.text : '${item.text}، ',
                        textDirection: TextDirection.rtl,
                        style: ArabicTextStyles.word.copyWith(color: c.primary),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _example(WordCardColors c, EnglishExample example) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExampleSpeakButton(isDarkMode: isDarkMode, onTap: () => onSpeak(example.english)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  example.english,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, height: 1.4, color: c.exampleText),
                ),
                Text(
                  example.arabic,
                  textDirection: TextDirection.rtl,
                  style: ArabicTextStyles.example.copyWith(fontSize: 17, color: c.secondary),
                ),
              ],
            ),
          ),
        ],
      );
}

/// Aynı harflerle başlayan başka İngilizce kelimeler, yanlarında ilk karşılıkları.
class EnglishWordList extends StatelessWidget {
  const EnglishWordList({super.key, required this.words, required this.isDarkMode, required this.onWord});

  final List<EnglishEntry> words;
  final bool isDarkMode;
  final ValueChanged<String> onWord;

  @override
  Widget build(BuildContext context) {
    final c = WordCardColors.of(context, isDarkMode);
    return _Surface(
      colors: c,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: SectionLabel(l10n.otherEnglishWords),
          ),
          for (final entry in words)
            InkWell(
              onTap: () => onWord(entry.word),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                // İngilizce bir kenarda, Arapça öbür kenarda alt alta
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        entry.word,
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: c.primary),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        [for (final g in entry.groups) for (final item in g.items.take(2)) item.text].take(3).join('، '),
                        textDirection: TextDirection.rtl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ArabicTextStyles.form.copyWith(fontWeight: FontWeight.w600, color: c.secondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Sözlük kartlarıyla aynı zemin ve kenar.
class _Surface extends StatelessWidget {
  const _Surface({required this.colors, required this.padding, required this.child});

  final WordCardColors colors;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: colors.isDark || !PerformanceUtils.enableShadows
                ? null
                : const [BoxShadow(color: Color(0x0D000000), blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: Material(
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: colors.border, width: 0.8),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}
