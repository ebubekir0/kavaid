import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/l10n.dart';
import '../../models/word_model.dart';
import '../../services/database_service.dart';
import '../../services/turkce_analytics_service.dart';
import '../../utils/app_theme.dart';
import '../../widgets/word_share_card.dart' show WordShareCard;
import 'sticker_art.dart';
import 'sticker_intro.dart';
import 'sticker_label.dart';
import 'sticker_pack.dart';

/// Kelimeden WhatsApp çıkartması yapma penceresi: harekeli kelime ve altında kullanıcının
/// dilinde anlamı. Kullanıcı yazıyı (ya da yazısızı), yazı tipini ve rengi seçer.
class StickerSheet extends StatefulWidget {
  const StickerSheet({super.key, required this.word, this.onDrawn});

  final WordModel word;

  /// İlk çıkartma çizildi (ya da çizilemedi).
  final VoidCallback? onDrawn;

  /// iPhone'da WhatsApp'a paket ekleme henüz yazılmadı.
  static bool get isSupported => Platform.isAndroid;

  static Future<void> show(BuildContext context, WordModel word) {
    unawaited(StickerIntro.finish());
    final navigator = Navigator.of(context);
    final labels = MaterialLocalizations.of(context);
    final opening = _Opening(vsync: navigator);
    final route = ModalBottomSheetRoute<void>(
      builder: (_) => StickerSheet(word: word, onDrawn: opening.contentReady),
      capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierLabel: labels.scrimLabel,
      barrierOnTapHint: labels.scrimOnTapHint(labels.bottomSheetLabel),
      transitionAnimationController: opening,
    );
    final closed = navigator.push(route);
    route.willDisposeAnimationController = true;
    return closed;
  }

  @override
  State<StickerSheet> createState() => _StickerSheetState();
}

/// Pencerenin kayması, içindekiler kurulup çıkartma çizildikten sonra başlar (telefonda 0,1 sn'den
/// kısa): bu işler kayma sırasında yapılınca kaymanın başı görünmüyor, pencere takılıp sıçrıyordu.
class _Opening extends AnimationController {
  _Opening({required super.vsync})
      : super(duration: const Duration(milliseconds: 280), reverseDuration: const Duration(milliseconds: 200));

  /// Çizim uzarsa pencere bu kadar bekler, sonra çıkartmasız kayar.
  static const _longest = Duration(milliseconds: 150);

  final _content = Completer<void>();
  Timer? _limit;
  bool _started = false;
  bool _closed = false;

  void contentReady() {
    _limit?.cancel();
    if (!_content.isCompleted) _content.complete();
  }

  @override
  TickerFuture forward({double? from}) {
    if (_started) return super.forward(from: from);
    _started = true;
    unawaited(_start());
    return TickerFuture.complete();
  }

  Future<void> _start() async {
    await SchedulerBinding.instance.endOfFrame;
    if (!_content.isCompleted && !_closed) _limit = Timer(_longest, contentReady);
    await _content.future;
    await SchedulerBinding.instance.endOfFrame;
    if (!_closed) unawaited(super.forward().orCancel.catchError((Object _) {}));
  }

  /// Pencere daha kaymadan kapatıldı.
  @override
  TickerFuture reverse({double? from}) {
    _closed = true;
    contentReady();
    return super.reverse(from: from);
  }

  @override
  void dispose() {
    _closed = true;
    contentReady();
    super.dispose();
  }
}

enum _Stage { ready, working, done }

class _StickerSheetState extends State<StickerSheet> {
  /// WhatsApp en az üç çıkartma istiyor: ilk paketi bunlar doldurur (sözlükteki harekeli yazılışlar).
  static const _starters = ['شُكْرًا', 'صَبَاحُ الْخَيْرِ', 'مُمْتَازٌ', 'لَيْلَةٌ سَعِيدَةٌ'];

  late final StickerLabels _labels = StickerLabels.of(widget.word);
  late final String _arabic = StickerLabels.arabicOf(widget.word);
  StickerFont _font = StickerFont.values.first;

  /// Alttaki yazıyı kullanıcı seçene kadar yazı tipi belirler.
  String? _chosenLabel;
  String get _label => _chosenLabel ?? (_font.withLabel ? _labels.initial : '');
  Color _color = StickerArt.colors.first;

  /// Yazı tiplerinin kutularındaki örnekler.
  final _samples = <StickerFont, ui.Image>{};
  StickerArt? _art;
  int _drawing = 0;

  /// WhatsApp yoksa çıkartma resim olarak paylaşılır.
  bool _hasWhatsApp = true;
  _Stage _stage = _Stage.ready;
  String? _message;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final drawn = _draw().whenComplete(() => widget.onDrawn?.call());
    final whatsApp = await WhatsAppStickers.state();
    if (!mounted) return;
    if (whatsApp.installed != _hasWhatsApp) setState(() => _hasWhatsApp = whatsApp.installed);
    await drawn;
    // Örnekler pencere yerine oturunca, hepsi birden gelir: kayma sırasında iş yapılmaz.
    await _settled();
    final samples = <StickerFont, ui.Image>{};
    for (final font in StickerFont.values) {
      samples[font] = await StickerArt.sample(_arabic.split(' ').first, font);
    }
    if (mounted) return setState(() => _samples.addAll(samples));
    for (final sample in samples.values) {
      sample.dispose();
    }
  }

  /// Pencerenin açılma hareketi bitince tamamlanır.
  Future<void> _settled() async {
    if (!mounted) return;
    final opening = ModalRoute.of(context)?.animation;
    if (opening == null || opening.isCompleted) return;
    final settled = Completer<void>();
    void listen(AnimationStatus status) {
      if (status.isAnimating) return;
      opening.removeStatusListener(listen);
      settled.complete();
    }

    opening.addStatusListener(listen);
    return settled.future;
  }

  @override
  void dispose() {
    _art?.dispose();
    for (final sample in _samples.values) {
      sample.dispose();
    }
    super.dispose();
  }

  Future<void> _draw() async {
    final number = ++_drawing;
    try {
      final art = await StickerArt.build(arabic: _arabic, label: _label, font: _font, color: _color);
      if (!mounted || number != _drawing) {
        art.dispose();
        return;
      }
      final old = _art;
      setState(() {
        _art = art;
        _stage = _Stage.ready;
        _message = null;
      });
      old?.dispose();
    } catch (e) {
      debugPrint('⚠️ [Sticker] Çizilemedi: $e');
      if (mounted) setState(() => _message = l10n.cikartmaOlmadi);
    }
  }

  void _choose({String? label, StickerFont? font, Color? color}) {
    if (_stage == _Stage.working) return;
    setState(() {
      _chosenLabel = label ?? _chosenLabel;
      _font = font ?? _font;
      _color = color ?? _color;
    });
    unawaited(_draw());
  }

  Future<void> _add(BuildContext buttonContext) async {
    final art = _art;
    if (art == null || _stage == _Stage.working) return;
    setState(() {
      _stage = _Stage.working;
      _message = null;
    });
    var added = false;
    String? message;
    try {
      if (_hasWhatsApp) {
        added = await _addToWhatsApp(art);
        if (added) message = l10n.cikartmaEklendi;
      } else {
        await _shareImage(buttonContext, art);
      }
    } catch (e) {
      debugPrint('❌ [Sticker] Eklenemedi: $e');
      message = l10n.cikartmaOlmadi;
    }
    if (added) unawaited(TurkceAnalyticsService.cikartmaEklendi(widget.word.kelime, _font.name));
    if (!mounted) return;
    setState(() {
      _stage = added ? _Stage.done : _Stage.ready;
      _message = message;
    });
  }

  /// Çıkartmayı pakete koyar ve WhatsApp'ın ekleme penceresini açar. Paket önceden eklenmiş olsa da
  /// açılır: WhatsApp değişen paketi ancak o pencerede yeniden okuyor.
  Future<bool> _addToWhatsApp(StickerArt art) async {
    final pack = await StickerPack.open();
    if (pack.length < StickerPack.minStickers) await _addStarters(pack);
    await _save(pack, art, arabic: _arabic, label: _label, look: '${_font.name}|${_color.toARGB32()}');
    return await WhatsAppStickers.addPack(l10n.kavaidArapcaSozluk) || (await WhatsAppStickers.state()).added;
  }

  /// Yeni pakete, bu kelimeyle birlikte üç edecek kadar hazır çıkartma koyar.
  Future<void> _addStarters(StickerPack pack) async {
    for (final starter in _starters) {
      if (pack.length >= StickerPack.minStickers - 1) return;
      final word = await DatabaseService.instance.getWordByExactMatch(starter);
      if (word == null) continue;
      final arabic = StickerLabels.arabicOf(word);
      if (arabic == _arabic) continue;
      final label = StickerLabels.of(word).initial;
      final art = await StickerArt.build(arabic: arabic, label: label);
      try {
        await _save(pack, art, arabic: arabic, label: label, look: 'hazir');
      } finally {
        art.dispose();
      }
    }
  }

  /// [look]: aynı kelimenin başka renk ve yazı tipindeki hâli ayrı çıkartmadır.
  static Future<void> _save(
    StickerPack pack,
    StickerArt art, {
    required String arabic,
    required String label,
    required String look,
  }) async {
    // WhatsApp'ın ekran okuyucu yazısı İngilizce ve en çok 125 harf olmalı.
    final text = 'Arabic word "$arabic"${label.isEmpty ? '' : ', "$label"'}';
    await pack.add(
      name: l10n.kavaidArapcaSozluk,
      key: '$arabic|$label|$look',
      webp: await WhatsAppStickers.webp(art),
      altText: text.length <= 125 ? text : text.substring(0, 125),
      trayIcon: _trayIcon,
    );
  }

  /// Paketin WhatsApp'taki simgesi (96 x 96).
  static Future<Uint8List> _trayIcon() async {
    final data = await rootBundle.load(WordShareCard.appIconAsset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 96, targetHeight: 96);
    final image = (await codec.getNextFrame()).image;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    codec.dispose();
    return png!.buffer.asUint8List();
  }

  /// WhatsApp yoksa: beyaz zeminli resim olarak.
  static Future<void> _shareImage(BuildContext buttonContext, StickerArt art) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final image = await art.image(background: Colors.white);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('${(await getTemporaryDirectory()).path}/kavaid_${DateTime.now().millisecondsSinceEpoch}.png');
    await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
    await Share.shareXFiles([XFile(file.path, mimeType: 'image/png')], sharePositionOrigin: origin);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final ink = isDark ? Colors.white : const Color(0xFF1C1C1E);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(top: 10, bottom: 16 + media.viewPadding.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _preview(isDark, (media.size.height * 0.24).clamp(150.0, 210.0)),
            ),
            if (_labels.choices.isNotEmpty) ...[const SizedBox(height: 12), _labelRow(isDark)],
            const SizedBox(height: 12),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: _fontRow(isDark)),
            const SizedBox(height: 12),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _colorRow(isDark)),
            const SizedBox(height: 14),
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.35, color: ink),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Builder(builder: _mainButton),
            ),
          ],
        ),
      ),
    );
  }

  /// Önizleme WhatsApp'ın sohbet zemini renginde.
  Widget _preview(bool isDark, double size) {
    final art = _art;
    return Container(
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B141A) : const Color(0xFFECE5DB),
        borderRadius: BorderRadius.circular(16),
      ),
      child: art == null
          ? null
          // Çıkartma, zemine yapıştırılır gibi yumuşakça gelir.
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              builder: (_, t, sticker) => Opacity(
                opacity: t,
                child: Transform.scale(scale: 0.9 + 0.1 * t, child: sticker),
              ),
              child: RepaintBoundary(child: CustomPaint(size: Size.square(size), painter: StickerPainter(art))),
            ),
    );
  }

  Widget _labelRow(bool isDark) {
    // Önce varsayılan anlam, hemen yanında yazısız; Arapça sözlükte varsayılan zaten yazısızdır.
    final options = {_labels.initial, '', ..._labels.choices}.toList();
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final option = options[i];
          final selected = option == _label;
          return Material(
            color: selected ? AppTheme.accent : (isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF1F2F5)),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              onTap: selected ? null : () => _choose(label: option),
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  child: Text(
                    option.isEmpty ? l10n.cikartmaYazisiz : option,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : (isDark ? Colors.white : const Color(0xFF1C1C1E)),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Yazı tipleri, kelimenin kendisiyle: beş eşit kutu.
  Widget _fontRow(bool isDark) {
    final ink = isDark ? Colors.white : const Color(0xFF1C1C1E);
    return SizedBox(
      height: 54,
      child: Row(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final font in StickerFont.values)
            Expanded(
              child: Material(
                key: ValueKey('sticker-font-${font.name}'),
                color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF1F2F5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: font == _font ? BorderSide(color: AppTheme.accent, width: 2) : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: font == _font || !_samples.containsKey(font) ? null : () => _choose(font: font),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                    child: AnimatedOpacity(
                      opacity: _samples.containsKey(font) ? 1 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: RawImage(
                        image: _samples[font],
                        color: ink,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _colorRow(bool isDark) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final (i, color) in StickerArt.colors.indexed)
            GestureDetector(
              key: ValueKey('sticker-color-$i'),
              behavior: HitTestBehavior.opaque,
              onTap: color == _color ? null : () => _choose(color: color),
              child: Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(3.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(width: 2, color: color == _color ? AppTheme.accent : Colors.transparent),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: isDark ? Border.all(color: Colors.white24) : null,
                  ),
                ),
              ),
            ),
        ],
      );

  Widget _mainButton(BuildContext buttonContext) {
    final (icon, label) = switch (_stage) {
      _Stage.done => (Icons.open_in_new_rounded, l10n.cikartmaWhatsappiAc),
      _ when _hasWhatsApp => (Icons.add_rounded, l10n.cikartmaWhatsappaEkle),
      _ => (Icons.share_rounded, l10n.paylas),
    };
    return SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        key: const ValueKey('sticker-add'),
        onPressed: switch (_stage) {
          _Stage.done => WhatsAppStickers.open,
          _Stage.ready when _art != null => () => _add(buttonContext),
          _ => null,
        },
        icon: _stage == _Stage.working
            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
            : Icon(icon, size: 20),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppTheme.accent.withValues(alpha: 0.6),
          disabledForegroundColor: Colors.white,
          textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
        ),
      ),
    );
  }
}
