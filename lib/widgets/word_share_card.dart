import 'package:kavaid/utils/app_theme.dart';
import 'package:flutter/material.dart';

import 'package:kavaid/l10n/l10n.dart';

import '../models/word_model.dart';
import '../services/arabic_definitions.dart';
import '../services/language_service.dart';
import '../services/search_ranking.dart' show containsArabic;
import 'search_result_card_parts.dart';

/// Paylaşım görselinin düz zemini: beyaz ya da uygulamanın mavisi (kullanıcı yalnız bu ikisini
/// istedi, 25 Kas 2026). [lightText]: zemin koyu, alttaki imza beyaz yazılır.
enum ShareBackground {
  white,

  /// Adı "mavi" ama uygulamanın seçilen ana rengini alır.
  blue;

  Color get color => this == blue ? AppTheme.accent : Colors.white;
  bool get lightText => this == blue;

  /// Kart her zaman sözlükteki açık kart; bölüm kutuları sadeleşir (kenarsız, çok hafif zemin).
  static WordCardColors get cardColors => WordCardColors.light.copyWith(
        section: const Color(0xFFF6F7F9),
        sectionBorder: Colors.transparent,
      );
}

/// Paylaşılan kelime görseli: sözlükteki kartın açık hâli (aynı düzen, aynı yazılar; düğmeler
/// yok), düz renkli zeminde; altta solda uygulama simgesi ve adı, sağda Google Play ve App Store
/// rozetleri.
///
/// Yazı tipi ya da yedek font VERİLMEZ: temadaki "Inter" telefonda yüklenmiyor (dosyalardan biri
/// WOFF2), yedek font verilince Latin harfler Arapça fontun tırnaklı harfleriyle çiziliyor ve
/// görsel uygulamadan farklı görünüyordu.
///
/// Genişlik sabit (360 mantıksal piksel, 3x'te 1080), boy karta göre uzar; kısa kartta kare.
/// Önizleme ekranı küçültüp gösterir ve aynı çizimi görüntüye çevirir (WordShareService).
class WordShareCard extends StatelessWidget {
  const WordShareCard({
    super.key,
    required this.word,
    this.background = ShareBackground.white,
  });

  final WordModel word;
  final ShareBackground background;

  static const double width = 360;
  static const double minHeight = 360;

  /// Görüntüye çevirirken çözünürlük: 360 x 3 = 1080 piksel genişlik.
  static const double pixelRatio = 3;

  static const String appIconAsset = 'assets/images/app_icon.png';

  @override
  Widget build(BuildContext context) {
    final colors = ShareBackground.cardColors;
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();

    Widget card = DefaultTextStyle(
      style: base.copyWith(color: colors.primary, decoration: TextDecoration.none),
      child: Container(
        width: width,
        constraints: const BoxConstraints(minHeight: minHeight),
        color: background.color,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox.shrink(),
            // Beyaz zeminde beyaz kart ince kenarla ayrılır.
            _DictionaryCard(word: word, colors: colors, outlined: !background.lightText),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _Footer(onDark: background.lightText),
            ),
          ],
        ),
      ),
    );

    // Görsel her telefonda aynı çıksın: yazı boyutu ayarı uygulanmaz.
    final media = MediaQuery.maybeOf(context);
    if (media != null) {
      card = MediaQuery(data: media.copyWith(textScaler: TextScaler.noScaling), child: card);
    }
    return card;
  }
}

/// Sözlükteki kartın açık hâli: uygulamadaki parçaların aynısı (search_result_card_parts.dart),
/// yalnız düğmeler (paylaş, AI, seslendir, kaydet, emsile) yok.
class _DictionaryCard extends StatelessWidget {
  const _DictionaryCard({required this.word, required this.colors, required this.outlined});

  final WordModel word;
  final WordCardColors colors;

  /// İnce gri kenar (beyaz zeminde).
  final bool outlined;

  bool get _hasPlural => word.dilbilgiselOzellikler?['cogulForm']?.toString().trim().isNotEmpty == true;

  bool get _hasConjugation => const ['maziForm', 'muzariForm', 'mastarForm', 'emirForm']
      .any((key) => word.fiilCekimler?[key]?.toString().trim().isNotEmpty == true);

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final dark = c.isDark;
    final arabicUi = LanguageService().isArabic;
    final entry = ArabicDefinitions.instance.of(word);
    final showExamples = !arabicUi && entry == null && word.ornekCumleler?.isNotEmpty == true;
    final hasMeaning = word.sadeAnlam?.isNotEmpty == true || word.harfiCerler.isNotEmpty;
    final hasForms = _hasPlural || _hasConjugation;

    return WordCardColorScope(
      colors: c,
      child: Container(
        // Çoğul/çekim kutularının kendi alt boşluğu var: kart onlarla bitiyorsa alt dolgu az.
        padding: EdgeInsets.fromLTRB(14, 12, 14, hasForms && !showExamples ? 4 : 14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(10),
          border: outlined ? Border.all(color: const Color(0xFFE3E3E8), width: 0.8) : null,
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            WordHeadline(word: word, isDarkMode: dark, rightToLeft: arabicUi),
            if (entry != null) ...[
              const SizedBox(height: 6),
              ArabicQuickLine(word: word, entry: entry, isDarkMode: dark, expanded: true),
              ArabicDefinitionView(word: word, entry: entry, isDarkMode: dark),
              if (hasForms) const SizedBox(height: 12),
            ] else ...[
              if (hasMeaning) ...[
                const SizedBox(height: 6),
                MeaningText(word: word, isDarkMode: dark, expanded: true),
              ],
              if (hasForms || showExamples) ...[
                const SizedBox(height: 12),
                Container(height: 0.8, color: c.hairline),
                const SizedBox(height: 10),
              ],
            ],
            PluralBox(word: word, isDarkMode: dark),
            ConjugationRow(word: word, isDarkMode: dark),
            if (showExamples) ExampleSentences(word: word, isDarkMode: dark),
          ],
        ),
      ),
    );
  }
}

/// Alt satır: solda uygulama simgesi, adı ve sitesi; sağda mağaza rozetleri.
class _Footer extends StatelessWidget {
  const _Footer({required this.onDark});

  /// Zemin koyu: yazılar beyaz.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final ink = onDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = onDark ? const Color(0xCCFFFFFF) : const Color(0xFF6D6D70);
    // Arapça/Urduca arayüzde ad "قواعد" ve satır sağdan sola (simge sağda, rozetler solda).
    final name = l10n.markaAdi;
    final arabicName = containsArabic(name);
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: onDark ? Border.all(color: const Color(0x99FFFFFF), width: 1) : null,
            image: const DecorationImage(
              image: AssetImage(WordShareCard.appIconAsset),
              fit: BoxFit.cover,
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              key: const ValueKey('share-brand'),
              style: arabicName
                  ? ArabicTextStyles.word.copyWith(fontSize: 17, height: 1.25, color: ink)
                  : TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.15, color: ink),
            ),
            Text(
              'kavaid.app',
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 10.5, height: 1.3, color: muted),
            ),
          ],
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                textDirection: TextDirection.ltr,
                mainAxisSize: MainAxisSize.min,
                children: [
                  StoreBadge.googlePlay(),
                  SizedBox(width: 6),
                  StoreBadge.appStore(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Mağaza rozeti: siyah zemin, ince gri kenar, logo ve iki satır yazı (mağazaların kendi
/// rozetlerinin düzeni). Logolar çizilir: Google Play üçgeni [_PlayLogoPainter], Apple simgesi
/// Material Icons'tan.
class StoreBadge extends StatelessWidget {
  const StoreBadge.googlePlay({super.key}) : _apple = false;
  const StoreBadge.appStore({super.key}) : _apple = true;

  final bool _apple;

  @override
  Widget build(BuildContext context) {
    final logo = _apple
        ? const Icon(Icons.apple, size: 18, color: Colors.white)
        : const CustomPaint(size: Size(13, 14.5), painter: _PlayLogoPainter());
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        height: 28,
        padding: EdgeInsets.fromLTRB(_apple ? 6 : 8, 0, 8, 0),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFA6A6A6), width: 0.6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            logo,
            SizedBox(width: _apple ? 4 : 6),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _apple ? 'Download on the' : 'GET IT ON',
                  style: TextStyle(
                    fontSize: 6,
                    fontWeight: FontWeight.w500,
                    height: 1.1,
                    letterSpacing: _apple ? 0.1 : 0.6,
                    color: Colors.white,
                  ),
                ),
                Text(
                  _apple ? 'App Store' : 'Google Play',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                    letterSpacing: -0.1,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Google Play üçgeni: sol köşelerden geçen iki çizgiyle dört parça (mavi, yeşil, kırmızı, sarı).
class _PlayLogoPainter extends CustomPainter {
  const _PlayLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final a = Offset.zero; // sol üst
    final b = Offset(0, h); // sol alt
    final tip = Offset(w, h / 2);
    final o = Offset(w * 0.467, h / 2); // çizgilerin kesiştiği nokta
    final p = Offset(w * 0.637, h * 0.318); // üst kenarda
    final q = Offset(w * 0.637, h * 0.682); // alt kenarda

    void fill(List<Offset> points, Color color) {
      final path = Path()..addPolygon(points, true);
      canvas.drawPath(path, Paint()..color = color..isAntiAlias = true);
    }

    fill([a, b, o], const Color(0xFF4285F4));
    fill([a, o, p], const Color(0xFF34A853));
    fill([b, q, o], const Color(0xFFEA4335));
    fill([p, tip, q, o], const Color(0xFFFBBC04));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
