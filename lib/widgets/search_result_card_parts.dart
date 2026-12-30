// Sözlük kartının (SearchResultCard) görsel parçaları. Servis bağımlılığı
// yoktur; yalnızca kelime verisinden çizim yapar, bu yüzden testte tek
// başına çizilebilir.

import 'package:kavaid/utils/app_fonts.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/word_model.dart';
import '../services/arabic_definitions.dart';
import '../services/language_service.dart';
import '../services/search_ranking.dart' show foldTurkishChar;
import 'package:kavaid/l10n/l10n.dart';
import '../utils/text_direction.dart';
import '../utils/word_type_label.dart';
import 'word_card_colors.dart';

export 'word_card_colors.dart';

const _arabicFeatures = [
  ui.FontFeature.enable('liga'),
  ui.FontFeature.enable('calt'),
];

/// Kartta kullanılan Arapça yazı stilleri (yerel ScheherazadeNew fontu).
class ArabicTextStyles {
  ArabicTextStyles._();

  /// Kartın başlığındaki harekeli kelime.
  static const word = TextStyle(
    fontFamily: 'ScheherazadeNew',
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.4,
    fontFeatures: _arabicFeatures,
  );

  /// Kelimenin yanındaki kök: kelimeden biraz küçük, soluk renkte.
  static const root = TextStyle(
    fontFamily: 'ScheherazadeNew',
    fontSize: 19,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  /// Örnek cümle.
  static const example = TextStyle(
    fontFamily: 'ScheherazadeNew',
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.6,
    fontFeatures: _arabicFeatures,
  );

  /// Çoğul ve fiil çekimi kutularındaki kelime.
  static const form = TextStyle(
    fontFamily: 'ScheherazadeNew',
    fontSize: 17,
    fontWeight: FontWeight.w700,
    height: 1.3,
    fontFeatures: _arabicFeatures,
  );
}

/// Genişleyen alandaki bölümlerin ortak zemini.
BoxDecoration _sectionDecoration(WordCardColors c) => BoxDecoration(
  color: c.section,
  borderRadius: BorderRadius.circular(8),
  border: Border.all(color: c.sectionBorder, width: 0.8),
);

/// Bölüm başlığı etiketi ("Çoğul", "Mazi", "Örnek Cümleler"...).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    // Açık ve koyu temada aynı mavi; yalnız paylaşım görselinde seçilen renk.
    final color = WordCardColorScope.maybeOf(context)?.accent ?? WordCardColors.light.accent;
    // Bazı dillerde etiket uzun olabilir: "…" ile kesilmek yerine sığacak kadar küçülür.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Kökü ekranda temiz göstermek için: harekeleri/uzatma çizgisini siler ve
/// Farsça klavyeden gelen ی ve ک harflerini Arapça karşılıklarına çevirir
/// (ی son harfte noktasız çizildiği için kökte yanlış "nokta" farkı oluşuyordu).
String cleanRoot(String? root) {
  if (root == null) return '';
  return root
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640\u0653-\u0655.,;:·•]'), '')
      .replaceAll('\u06CC', '\u064A')
      .replaceAll('\u06A9', '\u0643')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Kartın başlık satırı: harekeli kelime, hemen yanında kelimeden biraz
/// küçük ve soluk renkte kökü (etiket/kutu olmadan), ardından kelime türü.
class WordHeadline extends StatelessWidget {
  const WordHeadline({
    super.key,
    required this.word,
    required this.isDarkMode,
  });

  final WordModel word;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    final c = WordCardColors.of(context, isDarkMode);
    final wordColor = c.primary;
    final title = word.harekeliKelime?.isNotEmpty == true
        ? word.harekeliKelime!
        : word.kelime;
    final root = cleanRoot(word.koku);
    final typeChip = _buildTypeChip();

    final titleWidget = Flexible(
      flex: 3,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerEnd,
        child: Text(
          title,
          style: ArabicTextStyles.word.copyWith(color: wordColor),
          textDirection: TextDirection.rtl,
          softWrap: false,
        ),
      ),
    );

    final rootWidget = root.isEmpty
        ? null
        : Flexible(
            flex: 2,
            child: Semantics(
              label: l10n.kokRoot(root),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  root,
                  key: const ValueKey('word-root'),
                  style: ArabicTextStyles.root.copyWith(
                    // Opak renk: yarı saydam renkte fontun üst üste binen
                    // hatları koyu "nokta"lar gibi görünüyordu.
                    color: c.root,
                  ),
                  textDirection: TextDirection.rtl,
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ),
          );

    // Kelime, kök ve tür aynı taban çizgisine oturur (farklı punto boyutlarında
    // ortalamak kökü yukarıda gösteriyordu).
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        titleWidget,
        if (rootWidget != null) ...[const SizedBox(width: 6), rootWidget],
        if (typeChip != null) ...[const SizedBox(width: 8), typeChip],
      ],
    );
  }

  /// Kelime türü etiketi; arayüz dilinde kısa ad (lib/utils/word_type_label.dart).
  Widget? _buildTypeChip() {
    String? rawType;
    if (word.dilbilgiselOzellikler?.containsKey('tur') == true) {
      rawType = word.dilbilgiselOzellikler!['tur']?.toString();
    } else if (word.tip?.isNotEmpty == true) {
      rawType = word.tip;
    }
    final typeText = rawType == null ? null : wordTypeLabel(rawType);
    if (typeText == null) return null;

    return WordTypeChip(typeText, isDarkMode: isDarkMode);
  }
}

/// Kelime türü etiketi ("اسم", "Verb").
class WordTypeChip extends StatelessWidget {
  const WordTypeChip(this.label, {super.key, required this.isDarkMode});

  final String label;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    final c = WordCardColors.of(context, isDarkMode);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.accentSoft(),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: LanguageService().isRtl ? 12 : 10,
          fontWeight: FontWeight.w600,
          color: c.accentText,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// Türkçe anlam satırı. Arama sorgusu Türkçe karakterden bağımsız
/// vurgulanır ("guzel" araması "güzel"i vurgular); varsa harfi cerler
/// mavi olarak satır içinde devam eder.
class MeaningText extends StatelessWidget {
  const MeaningText({
    super.key,
    required this.word,
    required this.isDarkMode,
    required this.expanded,
    this.searchQuery,
  });

  final WordModel word;
  final bool isDarkMode;
  final bool expanded;
  final String? searchQuery;

  static const _fontSize = 14.5;

  @override
  Widget build(BuildContext context) {
    final c = WordCardColors.of(context, isDarkMode);
    final textColor = c.secondary;
    final text = word.sadeAnlam ?? '';
    // Arap yazılı anlam (Urduca) Latin boyunda küçük görünüyordu: daha büyük yazılır ve
    // kapalı kartta tek satırdır (kart boyu değişmesin).
    final arabicScript = isArabicScript(text);
    final fontSize = arabicScript ? 17.0 : _fontSize;
    final lineHeight = arabicScript ? 1.5 : 1.35;
    final baseStyle = TextStyle(
      fontSize: fontSize,
      color: textColor,
      height: lineHeight,
      fontWeight: FontWeight.w400,
    );
    final highlightStyle = baseStyle.copyWith(
      color: c.primary,
      fontWeight: FontWeight.w700,
      backgroundColor: c.accentSoft(0.1, 0.25),
    );
    final harfStyle = TextStyle(
      fontSize: fontSize,
      color: c.accent,
      fontWeight: FontWeight.w700,
      fontFamily: 'ScheherazadeNew',
      height: lineHeight,
    );

    final spans = <InlineSpan>[
      for (final (segment, highlighted) in highlightSegments(text, searchQuery))
        TextSpan(text: segment, style: highlighted ? highlightStyle : baseStyle),
    ];

    // Harfi cerler aynı satırda devam eder.
    final harfiCerler = word.harfiCerler;
    if (harfiCerler.isNotEmpty) {
      if (!expanded) {
        // Kapalıyken yalnızca harfler, aralarında boşlukla
        final harfs = harfiCerler
            .map((hc) => hc['harf'])
            .where((h) => h != null && h.isNotEmpty)
            .join(' ');
        if (harfs.isNotEmpty) {
          spans.add(
            TextSpan(text: text.isEmpty ? harfs : ' $harfs', style: harfStyle),
          );
        }
      } else {
        // Açıkken harf ve anlamı virgülle ayrılarak akar
        for (var i = 0; i < harfiCerler.length; i++) {
          final harf = harfiCerler[i]['harf'] ?? '';
          final anlam = harfiCerler[i]['anlamlar'] ?? '';
          final prefix = (i == 0 && text.isEmpty) ? '' : ', ';
          if (harf.isNotEmpty) {
            spans.add(TextSpan(text: '$prefix$harf ', style: harfStyle));
          }
          if (anlam.isNotEmpty) {
            spans.add(TextSpan(text: anlam, style: baseStyle));
          }
        }
      }
    }

    // Kapalı kart en çok iki satır: uzun anlamlı dillerde (Endonezce, Urduca)
    // kartlar birbirinden çok uzun olmasın; tamamı açılınca görünür.
    // Arapça arayüzde İngilizce anlam: satırlar kelimenin altında sağa yaslı, yazı soldan sağa.
    return RichText(
      text: TextSpan(style: AppFonts.base, children: spans), // RichText temanın yazı tipini almaz
      textDirection: textDirectionOf(text),
      textAlign: arabicScript ? TextAlign.start : uiStartAlign(context),
      maxLines: expanded ? null : (arabicScript ? 1 : 2),
      overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
    );
  }
}

/// [text]'i, [query]'nin geçtiği yerler vurgulanacak şekilde parçalara
/// böler. Karşılaştırma büyük/küçük harf ve Türkçe karakterden bağımsızdır.
List<(String, bool)> highlightSegments(String text, String? query) {
  final q = query?.trim() ?? '';
  if (q.isEmpty || text.isEmpty) return [(text, false)];

  String fold(String s) => s.split('').map(foldTurkishChar).join();
  final foldedText = fold(text);
  final foldedQuery = fold(q);
  // Kısa sorguda (1-2 harf) yalnızca kelime başları vurgulanır; aksi halde
  // "k" araması kelimelerin içindeki her k'yi işaretliyordu.
  final wordStartOnly = foldedQuery.length <= 2;

  final segments = <(String, bool)>[];
  var start = 0;
  while (start < text.length) {
    var index = foldedText.indexOf(foldedQuery, start);
    while (wordStartOnly &&
        index > 0 &&
        _isWordChar(foldedText.codeUnitAt(index - 1))) {
      index = foldedText.indexOf(foldedQuery, index + 1);
    }
    if (index == -1) {
      segments.add((text.substring(start), false));
      break;
    }
    if (index > start) segments.add((text.substring(start, index), false));
    segments.add((text.substring(index, index + foldedQuery.length), true));
    start = index + foldedQuery.length;
  }
  return segments;
}

/// Harf, rakam ya da kesme işareti mi? (Kesme işareti kelimeyi bölmez:
/// "Allah'a" tek kelimedir.)
bool _isWordChar(int c) =>
    (c >= 0x61 && c <= 0x7A) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x30 && c <= 0x39) ||
    c == 0x27 ||
    c == 0x2019 ||
    c > 0x7F;

/// Çoğul formu kutusu.
class PluralBox extends StatelessWidget {
  const PluralBox({super.key, required this.word, required this.isDarkMode});

  final WordModel word;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    final plural =
        word.dilbilgiselOzellikler?['cogulForm']?.toString().trim() ?? '';
    if (plural.isEmpty) return const SizedBox.shrink();

    final label = l10n.cogul;
    final c = WordCardColors.of(context, isDarkMode);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 10, 8),
        decoration: _sectionDecoration(c),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel(label),
            const SizedBox(height: 2),
            Center(
              child: Text(
                plural,
                style: ArabicTextStyles.form.copyWith(
                  fontSize: 18,
                  color: c.primary,
                ),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mazi, müzari, mastar ve emir formları yan yana.
class ConjugationRow extends StatelessWidget {
  const ConjugationRow({super.key, required this.word, required this.isDarkMode});

  final WordModel word;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    final cekimler = word.fiilCekimler;
    if (cekimler == null || cekimler.isEmpty) return const SizedBox.shrink();

    final lang = LanguageService();
    final forms = <(String, String)>[
      for (final (key, label) in [
        ('maziForm', l10n.verbFormPast),
        ('muzariForm', l10n.verbFormPresent),
        ('mastarForm', l10n.verbFormInfinitive),
        ('emirForm', l10n.verbFormImperative),
      ])
        if (cekimler[key]?.toString().trim().isNotEmpty == true)
          (label, cekimler[key].toString()),
    ];
    if (forms.isEmpty) return const SizedBox.shrink();
    final c = WordCardColors.of(context, isDarkMode);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Directionality(
        textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: Row(
          children: [
            for (var i = 0; i < forms.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: _buildForm(c, forms[i].$1, forms[i].$2)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildForm(WordCardColors c, String title, String form) {
    return Container(
      height: 58,
      padding: const EdgeInsetsDirectional.fromSTEB(6, 5, 6, 4),
      decoration: _sectionDecoration(c),
      child: Column(
        children: [
          SectionLabel(title),
          Expanded(
            child: Center(
              // Uzun formlar "…" ile kesilmek yerine sığacak kadar küçülür.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  form,
                  style: ArabicTextStyles.form.copyWith(color: c.primary),
                  textDirection: TextDirection.rtl,
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Örnek cümleler (en fazla iki). Arapça cümle sağa yaslı ve tamamı
/// görünür; altında Türkçe çevirisi.
class ExampleSentences extends StatelessWidget {
  const ExampleSentences({
    super.key,
    required this.word,
    required this.isDarkMode,
    this.onSpeak,
    this.onMore,
  });

  final WordModel word;
  final bool isDarkMode;

  /// Verilirse her örneğin solunda seslendirme simgesi çıkar; dokununca
  /// Arapça cümle okunur.
  final void Function(String arabic)? onSpeak;

  /// Verilirse kutunun son satırı "daha fazla örnek" olur.
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final examples = word.ornekCumleler?.take(2).toList() ?? const [];
    if (examples.isEmpty) return const SizedBox.shrink();
    final c = WordCardColors.of(context, isDarkMode);

    final divider = Container(
      height: 1,
      margin: const EdgeInsets.symmetric(vertical: 10),
      color: c.hairline,
    );

    final list = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(12, 8, 12, onMore == null ? 12 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(
            l10n.ornekCumleler,
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < examples.length; i++) ...[
            if (i > 0) divider,
            ..._buildExample(c, examples[i]),
          ],
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: _sectionDecoration(c),
      clipBehavior: Clip.antiAlias,
      child: onMore == null
          ? list
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                list,
                Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 12), color: c.hairline),
                _moreRow(c, onMore!),
              ],
            ),
    );
  }

  /// Örneklerin devamı gibi duran son satır.
  Widget _moreRow(WordCardColors c, VoidCallback onTap) => Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('more-examples'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.auto_awesome_rounded, size: 14, color: c.accent),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    l10n.dahaFazlaOrnek,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.accentText),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  List<Widget> _buildExample(WordCardColors c, Map<String, dynamic> example) {
    final arabic =
        (example['arapcaCumle'] ?? example['arapcaCümle'] ?? example['arapca'])
            ?.toString();
    final turkish =
        example['turkceAnlam']?.toString() ??
        example['turkceCeviri']?.toString() ??
        example['turkce']?.toString() ??
        example.toString();

    final hasArabic = arabic != null && arabic.isNotEmpty;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasArabic) ...[
          Text(
            arabic,
            style: ArabicTextStyles.example.copyWith(color: c.exampleText),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
          ),
          const SizedBox(height: 2),
        ],
        Text(
          turkish,
          textAlign: TextAlign.right,
          textDirection: textDirectionOf(turkish),
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: c.secondary,
            height: 1.4,
            letterSpacing: 0.1,
          ),
        ),
      ],
    );

    final speak = onSpeak;
    if (speak == null || !hasArabic) return [text];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExampleSpeakButton(
            key: const ValueKey('example-speak'),
            isDarkMode: isDarkMode,
            onTap: () => speak(arabic),
          ),
          Expanded(child: text),
        ],
      ),
    ];
  }
}

/// Örnek cümlenin yanındaki yuvarlak seslendirme simgesi.
class ExampleSpeakButton extends StatelessWidget {
  const ExampleSpeakButton({super.key, required this.isDarkMode, required this.onTap});

  final bool isDarkMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = WordCardColors.of(context, isDarkMode);
    return Tooltip(
      message: l10n.cumleyiDinle,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 32,
          height: 32,
          margin: const EdgeInsetsDirectional.only(end: 8, top: 4),
          decoration: BoxDecoration(color: c.accentSoft(), shape: BoxShape.circle),
          child: Icon(Icons.volume_up_rounded, size: 18, color: c.accent),
        ),
      ),
    );
  }
}

/// Açık kartın düğmeleri (tüm fiil çekimleri, çıkartma, AI asistanı): kartın kutularıyla aynı zemin,
/// ortada vurgu renginde yazı.
class CardActionButton extends StatelessWidget {
  const CardActionButton({
    super.key,
    required this.label,
    required this.isDarkMode,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool isDarkMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = WordCardColors.of(context, isDarkMode);
    return Material(
      color: c.section,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: c.sectionBorder, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          // Uzun çeviriler yarım genişlikte kesilmek yerine sığacak kadar küçülür.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                if (icon case final icon?) ...[
                  Icon(icon, size: 17, color: c.accent),
                  const SizedBox(width: 7),
                ],
                Text(
                  label,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.accentText),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Arapça anlam dilinde kartın üst satırı: ilk (en yaygın) anlamın şerhi. Kart
/// açılınca yerinde kalır, altına bu anlamın örneği gelir; diğer anlamlar
/// ArabicDefinitionView'da ٢'den başlar.
class ArabicQuickLine extends StatelessWidget {
  const ArabicQuickLine({
    super.key,
    required this.word,
    required this.entry,
    required this.isDarkMode,
    required this.expanded,
  });

  final WordModel word;
  final Map<String, dynamic> entry;
  final bool isDarkMode;
  final bool expanded;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: ArabicDefinitions.instance.showTashkeel,
        builder: (context, _, _) => _build(WordCardColors.of(context, isDarkMode)),
      );

  Widget _build(WordCardColors c) {
    final senses = entry['senses'] as List? ?? const [];
    if (senses.isEmpty) return const SizedBox.shrink();
    final first = Map<String, dynamic>.from(senses.first as Map);
    final example = expanded ? arabicExampleOf(word, first) : null;
    return Directionality(
      textDirection: TextDirection.rtl,
      // Numara yok: kart açılınca ilk satır yerinden kaymaz
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            // Kapalıyken tek satır: Arapça tanım satırı Latin anlamdan uzun
            // boylu; iki satırda kartlar diğer dillerden belirgin büyüyordu.
            child: Text(
              arabicDisplay(first['d'].toString()),
              maxLines: expanded ? null : 1,
              overflow: expanded ? null : TextOverflow.ellipsis,
              // Açılınca renk değişmesin; satır yerinde ve aynı kalır
              style: arabicDefinitionStyle(c),
            ),
          ),
          if (example != null) arabicExampleQuote(example, c),
        ],
      ),
    );
  }
}

final _tashkeel = RegExp('[ً-ْٰ]');

/// Tanım, örnek ve harf-i cerli anlam metni: hareke kapalıysa harekeleri atılır (veride tam harekeli durur).
String arabicDisplay(String text) =>
    ArabicDefinitions.instance.showTashkeel.value ? text : text.replaceAll(_tashkeel, '');

/// Tanım yazısı: yazı tipi verilmez, Arap harfleri telefonun Arapça fontuyla çizilir.
TextStyle arabicDefinitionStyle(WordCardColors c) =>
    TextStyle(fontSize: 18, height: 1.5, color: c.primary);

/// Anlamın örnek cümlesi: kelimenin kendi örneklerinden biri (model sırasını seçer);
/// hiçbiri uymuyorsa modelin yazdığı kısa örnek (`ext`).
String? arabicExampleOf(WordModel word, Map<String, dynamic> sense) {
  final examples = word.ornekCumleler ?? const <Map<String, dynamic>>[];
  final i = sense['ex'];
  if (i is! int || i < 0 || i >= examples.length) {
    final written = sense['ext']?.toString().trim() ?? '';
    return written.isEmpty ? null : written;
  }
  final e = examples[i];
  final text = (e['arapcaCumle'] ?? e['arapcaCümle'] ?? e['arapca'] ?? '').toString();
  return text.isEmpty ? null : text;
}

/// Örnek cümle: tanımdan ayrılsın diye açık zeminli, yuvarlak köşeli bir balonda,
/// ScheherazadeNew ile (tanımlar telefonun düz Arapça fontuyla).
Widget arabicExampleQuote(String text, WordCardColors c) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 3),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      decoration: BoxDecoration(
        color: c.quote,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        arabicDisplay(text),
        style: ArabicTextStyles.example.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w500,
          color: c.quoteText,
        ),
      ),
    );

/// Arapça–Arapça madde, kart açılınca: diğer anlamlar (numarasız, her birinin altında
/// kendi örneği), anlama bağlanmamış örnekler ve kelimeyle birlikte harf-i cerli
/// anlamlar. İlk anlam ve örneği üst satırda (ArabicQuickLine).
class ArabicDefinitionView extends StatelessWidget {
  const ArabicDefinitionView({
    super.key,
    required this.word,
    required this.entry,
    required this.isDarkMode,
  });

  final WordModel word;
  final Map<String, dynamic> entry;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: ArabicDefinitions.instance.showTashkeel,
        builder: (context, _, _) => _build(WordCardColors.of(context, isDarkMode)),
      );

  Widget _build(WordCardColors c) {
    final senses = [
      for (final m in entry['senses'] as List? ?? const []) Map<String, dynamic>.from(m as Map),
    ];
    final preps = [
      for (final m in entry['preps'] as List? ?? const []) Map<String, dynamic>.from(m as Map),
    ];
    final examples = word.ornekCumleler ?? const <Map<String, dynamic>>[];
    // Anlamların altında gösterilen örnekler metinle eşlenir: tam sözlükte örnek numara (ex) yerine metin (ext) gelir
    final shown = {for (final s in senses) arabicExampleOf(word, s)?.trim()};
    final definition = arabicDefinitionStyle(c);

    final children = <Widget>[
      for (var i = 1; i < senses.length; i++)
        Padding(
          // Numara yok; anlamlar, her birinin altındaki örnek balonuyla ayrılır
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Text(arabicDisplay(senses[i]['d'].toString()), style: definition),
              ),
              if (arabicExampleOf(word, senses[i]) case final ex?) arabicExampleQuote(ex, c),
            ],
          ),
        ),
      // Hiçbir anlama bağlanmamış örnekler
      for (var i = 0; i < examples.length; i++)
        if (arabicExampleOf(word, {'ex': i, 'ext': ''}) case final ex? when !shown.contains(ex.trim()))
          Padding(padding: const EdgeInsets.only(top: 4), child: arabicExampleQuote(ex, c)),
      if (preps.isNotEmpty) ...[
        // Bölüm başlığı ve ince çizgi: «مع حروف الجر ────»
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 2),
          child: Row(
            children: [
              Text(
                l10n.prepositionsLabel,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.secondary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(height: 0.8, color: c.hairline),
              ),
            ],
          ),
        ),
        for (final p in preps) _prepRow(c, p, definition),
      ],
    ];
    if (children.isEmpty) return const SizedBox.shrink();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  /// Harf-i cerli anlam (anlamlardan bir boy küçük), kelimeyle birlikte: «قَامَ بِـ  تَوَلَّاهُ وَأَنْجَزَهُ».
  Widget _prepRow(WordCardColors c, Map<String, dynamic> p, TextStyle definition) {
    var head = p['h'].toString().trim();
    var meaning = p['m'].toString().trim();
    // Model bazen anlamı «رَجَعَ إِلَيْهِ: …» diye başlığıyla yazıyor
    final colon = meaning.indexOf(':');
    if (colon > 0 && colon < 30) {
      head = meaning.substring(0, colon).trim();
      meaning = meaning.substring(colon + 1).trim();
    } else {
      final bare = head.replaceAll(RegExp(r'[ً-ْـ+]'), '');
      if (bare.length == 1) head = '${head.replaceAll(RegExp(r'[ـ+]'), '')}ـ';
      head = '${word.harekeliKelime ?? word.kelime} $head';
    }
    // Solda mavi zeminli kalıp («لَاحَ لَهُ»), yanında anlamı; uzun anlam kalıbın yanında alt satıra geçer
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(
                color: c.accentSoft(0.09, 0.22),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(head, style: ArabicTextStyles.form.copyWith(fontSize: 19, color: c.accent)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(arabicDisplay(meaning), style: definition),
            ),
          ),
        ],
      ),
    );
  }
}
