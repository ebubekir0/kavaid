import 'package:kavaid/utils/app_theme.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/embedded_words.dart';
import '../features/intro/share_intro.dart';
import '../models/word_model.dart';
import '../widgets/word_share_card.dart';
import 'arabic_definitions.dart';
import 'turkce_analytics_service.dart';

/// Kelime kartını paylaşır: önce önizleme (zemin rengi ve açık/koyu kart seçimi), sonra kartın
/// açık hâlinin görseli (WordShareCard) ve yanında yalnız https://kavaid.app.
///
/// Görsel üretilemezse (eski cihaz, bellek) yalnız metin paylaşılır; paylaşım hiçbir
/// durumda görsel yüzünden başarısız olmaz.
class WordShareService {
  WordShareService._();

  static const String siteOrigin = 'https://kavaid.app';
  static const String _backgroundPref = 'share_card_background';

  // Sitedeki slugOf ile aynı kurallar (site/src/lib/arabic.js): harekeler ve uzatma
  // çizgisi silinir, Farsça ک/ی Arapçaya çevrilir, harf olmayanlar boşluk sayılır.
  static final RegExp _marks = RegExp(r'[ً-ٰٟـ]');
  static final RegExp _notArabicLetter =
      RegExp(r'[^ء-يٮ-ۓ\s]');
  static final RegExp _arabic = RegExp(r'[؀-ۿ]');
  static final RegExp _spaces = RegExp(r'\s+');

  /// Kartın başlığı: varsa harekeli yazılış.
  static String headwordOf(WordModel word) =>
      word.harekeliKelime?.trim().isNotEmpty == true
          ? word.harekeliKelime!.trim()
          : word.kelime.trim();

  /// Sitedeki kelime sayfasının adres parçası: harekesiz yazılış, boşluklar tire.
  static String slugOf(String word) => word
      .replaceAll(_marks, '')
      .replaceAll('ٱ', 'ا')
      .replaceAll('ک', 'ك')
      .replaceAll('ی', 'ي')
      .replaceAll(_notArabicLetter, ' ')
      .trim()
      .replaceAll(_spaces, '-');

  /// Kelimenin sitedeki sayfası. Sözlük dili sitenin dil yoluyla aynıdır
  /// (tr, en, ar, id, ms, ur). `ref=app` sitede iki işe yarar: uygulamadan gelen
  /// ziyaret ayırt edilir ve sayfası olmayan kelimede arama sonucuna yönlendirilir.
  static String urlOf(WordModel word) {
    final lang = EmbeddedWords.currentLang;
    final headword = headwordOf(word);
    final slug = slugOf(_arabic.hasMatch(headword) ? headword : word.kelime);
    if (slug.isEmpty) return '$siteOrigin/$lang';
    return '$siteOrigin/$lang/word/${Uri.encodeComponent(slug)}?ref=app';
  }

  /// Paylaşılacak anlam: Arapça sözlükte ilk tanım, diğer dillerde sade anlam.
  static String meaningOf(WordModel word) {
    final entry = ArabicDefinitions.instance.of(word);
    final senses = entry?['senses'];
    if (senses is List && senses.isNotEmpty) {
      final first = senses.first;
      if (first is Map) {
        final definition = first['d']?.toString().trim() ?? '';
        if (definition.isNotEmpty) return definition;
      }
    }
    return word.sadeAnlam?.trim() ?? '';
  }

  /// Görselin yanında giden yazı: yalnız sitenin kısa adresi. Kelime ve anlam zaten görselde;
  /// kelime sayfasının adresi Arapça harfler yüzünden "%D9%83…" diye uzun ve okunmaz
  /// görünüyordu (kullanıcı geri bildirimi, 25 Kas 2026).
  static const String shareText = siteOrigin;

  /// Önizleme sayfasını açar; kullanıcı zemini (beyaz / mavi) seçip "Paylaş"a basınca paylaşır.
  /// Son seçilen zemin hatırlanır.
  static Future<void> share(BuildContext context, WordModel word) async {
    unawaited(ShareIntro.finish());
    final prefs = await SharedPreferences.getInstance();
    final savedBackground = prefs.getString(_backgroundPref);
    final background = ShareBackground.values.firstWhere(
      (b) => b.name == savedBackground,
      orElse: () => ShareBackground.white,
    );
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SharePreviewSheet(word: word, initialBackground: background),
    );
  }

  /// [png] görselini geçici dosyaya yazıp sistem paylaşım penceresini açar; görsel yoksa yalnız
  /// yazı paylaşılır. [buttonContext] paylaşım düğmesinin bağlamı olmalı: iPad'de pencere o
  /// düğmeye bağlanır.
  static Future<void> shareImage(BuildContext buttonContext, WordModel word, List<int>? png) async {
    const text = shareText;
    final renderObject = buttonContext.findRenderObject();
    final Rect? origin = renderObject is RenderBox && renderObject.hasSize
        ? renderObject.localToGlobal(Offset.zero) & renderObject.size
        : null;

    TurkceAnalyticsService.kelimePaylasildi(word.kelime);

    XFile? image;
    if (png != null) {
      try {
        // Ad her seferinde değişir: bazı uygulamalar aynı adlı dosyanın eski önizlemesini gösterir.
        final directory = await getTemporaryDirectory();
        final stamp = DateTime.now().millisecondsSinceEpoch;
        final file = File('${directory.path}/kavaid_$stamp.png');
        await file.writeAsBytes(png, flush: true);
        image = XFile(file.path, mimeType: 'image/png');
      } catch (e) {
        debugPrint('⚠️ [WordShare] Görsel kaydedilemedi, yalnız metin paylaşılıyor: $e');
      }
    }

    if (image != null) {
      await Share.shareXFiles([image], text: text, sharePositionOrigin: origin);
    } else {
      await Share.share(text, sharePositionOrigin: origin);
    }
  }

  static Future<void> _remember(ShareBackground background) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_backgroundPref, background.name);
  }
}

/// Paylaşmadan önce kartın önizlemesi: zemin (beyaz / mavi) seçilir. Önizleme paylaşılacak
/// görselin kendisidir: "Paylaş"a basınca aynı çizim görüntüye çevrilir.
class _SharePreviewSheet extends StatefulWidget {
  const _SharePreviewSheet({required this.word, required this.initialBackground});

  final WordModel word;
  final ShareBackground initialBackground;

  @override
  State<_SharePreviewSheet> createState() => _SharePreviewSheetState();
}

class _SharePreviewSheetState extends State<_SharePreviewSheet> {
  final _cardKey = GlobalKey();
  late ShareBackground _background = widget.initialBackground;
  bool _busy = false;

  /// Önizlemedeki kartı PNG'ye çevirir (1080 piksel genişlik). Önizleme küçültülmüş olsa da
  /// RepaintBoundary kendi boyutunda çizilir; görüntü tam çözünürlükte çıkar.
  Future<List<int>?> _capture() async {
    try {
      // Simge çözülmüş olmalı; yoksa görselde boş çıkar.
      await precacheImage(const AssetImage(WordShareCard.appIconAsset), context);
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _cardKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return null;
      final image = await boundary.toImage(pixelRatio: WordShareCard.pixelRatio);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } catch (e) {
      debugPrint('⚠️ [WordShare] Görsel üretilemedi, yalnız metin paylaşılıyor: $e');
      return null;
    }
  }

  Future<void> _share(BuildContext buttonContext) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      WordShareService._remember(_background);
      final png = await _capture();
      if (!buttonContext.mounted) return;
      await WordShareService.shareImage(buttonContext, widget.word, png);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('❌ [WordShare] Paylaşım hatası: $e');
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.paylasimSirasindaBirHataOlustu)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final media = MediaQuery.of(context);
    final maxPreviewHeight = media.size.height * 0.62;
    final previewWidth = (media.size.width - 48).clamp(200.0, 320.0);

    return Container(
      decoration: BoxDecoration(
        color: sheetColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(0, 10, 0, 16 + media.viewPadding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black12,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.kelimeyiPaylas,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF1C1C1E),
            ),
          ),
          const SizedBox(height: 12),
          // Önizleme: paylaşılacak görselin tamamı (altındaki imza da görünür), sığacak kadar küçültülmüş.
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: previewWidth, maxHeight: maxPreviewHeight),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(color: Color(0x26000000), blurRadius: 16, offset: Offset(0, 4)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: FittedBox(
                    child: RepaintBoundary(
                      key: _cardKey,
                      child: WordShareCard(word: widget.word, background: _background),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Zemin seçimi (beyaz / mavi) ve Paylaş düğmesi tek satırda
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                for (final background in ShareBackground.values) ...[
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: _BackgroundThumb(
                      background: background,
                      selected: background == _background,
                      onTap: () => setState(() => _background = background),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                const SizedBox(width: 6),
                Expanded(
                  child: Builder(
                    builder: (buttonContext) => SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        key: const ValueKey('share-confirm'),
                        onPressed: _busy ? null : () => _share(buttonContext),
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.share_rounded, size: 20),
                        label: Text(l10n.paylas),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accent,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppTheme.accent.withValues(alpha: 0.6),
                          disabledForegroundColor: Colors.white,
                          // styleFrom'daki textStyle temanın fontunu devralmaz; temadan alınır. Yedek
                          // font verilmez: Latin harfler Arapça fontun tırnaklı harfleriyle çiziliyordu.
                          textStyle: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Zemin seçimindeki yuvarlak renk örneği.
class _BackgroundThumb extends StatelessWidget {
  const _BackgroundThumb({required this.background, required this.selected, required this.onTap});

  final ShareBackground background;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('bg-${background.name}'),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AppTheme.accent : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: background.color,
            // İnce gri kenar: açık renkler beyaz panelde, siyah koyu panelde de seçilsin.
            border: Border.all(color: const Color(0x4D8E8E93)),
          ),
        ),
      ),
    );
  }
}
