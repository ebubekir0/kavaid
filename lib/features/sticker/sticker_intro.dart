import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/l10n.dart';
import '../../models/word_model.dart';
import '../../services/turkce_analytics_service.dart';
import '../../utils/app_theme.dart';
import 'sticker_art.dart';
import 'sticker_label.dart';
import 'sticker_pack.dart';

/// Çıkartma özelliğinin tanıtımı ne zaman görünür? Değeri, tanıtımda çıkartması gösterilen kelimedir;
/// null ise tanıtım yoktur. Görünüşü: [StickerIntroBar].
///
/// Bir kelimenin detayı açılıp açık kalınca belirir, dokunulmazsa kendiliğinden gider. Uygulama her
/// açıldığında en çok bir, toplamda [maxTimes] kez çıkar; kullanıcı kapatınca ya da çıkartma
/// penceresini bir kez açınca ([finish]) artık çıkmaz.
class StickerIntro extends ValueNotifier<WordModel?> {
  StickerIntro({
    this.wait = const Duration(milliseconds: 900),
    this.stay = const Duration(seconds: 10),
  }) : super(null);

  static const String timesKey = 'cikartma_tanitim_sayisi';
  static const int maxTimes = 3;

  /// Detay açıldıktan sonra beklenen süre: önce kart yerine otursun, kelime okunsun.
  final Duration wait;

  /// Dokunulmazsa ekranda kaldığı süre.
  final Duration stay;

  static StickerIntro? _onScreen;

  Timer? _timer;
  int _turn = 0;

  /// Bu açılışta gösterildi ya da hiç gösterilmeyecek.
  bool _over = false;

  void cardOpened(WordModel word) {
    if (_over) return;
    final turn = ++_turn;
    _timer?.cancel();
    _timer = Timer(wait, () => unawaited(_offer(word, turn)));
  }

  Future<void> _offer(WordModel word, int turn) async {
    try {
      final times = (await SharedPreferences.getInstance()).getInt(timesKey) ?? 0;
      _over = times >= maxTimes || !(await WhatsAppStickers.state()).installed;
    } catch (e) {
      debugPrint('⚠️ [Sticker] Tanıtım gösterilemedi: $e');
      _over = true;
    }
    if (!_over && turn == _turn) value = word;
  }

  /// Detay kapandı, arama ya da sekme değişti.
  void hide() {
    _turn++;
    _timer?.cancel();
    value = null;
  }

  /// Tanıtım ekrana çıktı. [untilTouched]: ekran okuyucu kullananda süreyle gitmez.
  void shown({bool untilTouched = false}) {
    _onScreen = this;
    if (!_over) {
      _over = true;
      unawaited(_count());
      unawaited(TurkceAnalyticsService.cikartmaTanitimi('goruldu'));
    }
    _timer?.cancel();
    if (!untilTouched) _timer = Timer(stay, hide);
  }

  void close() {
    unawaited(finish());
    unawaited(TurkceAnalyticsService.cikartmaTanitimi('kapatildi'));
  }

  static Future<void> _count() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(timesKey, (prefs.getInt(timesKey) ?? 0) + 1);
  }

  /// Kullanıcı özelliği artık biliyor: tanıtım ekrandaysa gider, bir daha çıkmaz.
  static Future<void> finish() async {
    _onScreen?.hide();
    await (await SharedPreferences.getInstance()).setInt(timesKey, maxTimes);
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_onScreen == this) _onScreen = null;
    super.dispose();
  }
}

/// Tanıtım kartı: detayı açılan kelimenin gerçek çıkartması, ne işe yaradığı ve "Çıkartma yap"
/// düğmesi. Alttan yumuşakça belirir, okumayı kesmez; aşağı kaydırılarak da kapanır.
class StickerIntroBar extends StatefulWidget {
  const StickerIntroBar({super.key, required this.intro, required this.onTry});

  final StickerIntro intro;
  final void Function(WordModel word) onTry;

  @override
  State<StickerIntroBar> createState() => _StickerIntroBarState();
}

class _StickerIntroBarState extends State<StickerIntroBar> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _fade = _motion.drive(CurveTween(curve: const Interval(0, 0.45, curve: Curves.easeOut)));
  late final Animation<Offset> _rise = _motion
      .drive(CurveTween(curve: const Interval(0, 0.65, curve: Curves.easeOutCubic)))
      .drive(Tween(begin: const Offset(0, 0.45), end: Offset.zero));

  /// Çıkartma, kart yerine otururken yapıştırılır gibi gelir.
  late final Animation<double> _stick = _motion
      .drive(CurveTween(curve: const Interval(0.3, 1, curve: Curves.easeOutBack)))
      .drive(Tween(begin: 0.7, end: 1.0));

  WordModel? _word;
  StickerArt? _art;

  @override
  void initState() {
    super.initState();
    widget.intro.addListener(_update);
    unawaited(_update());
  }

  @override
  void dispose() {
    widget.intro.removeListener(_update);
    _motion.dispose();
    _art?.dispose();
    super.dispose();
  }

  Future<void> _update() async {
    final word = widget.intro.value;
    if (word == null) {
      if (_art == null) return;
      await _motion.reverse();
      if (mounted && widget.intro.value == null) _set(null, null);
      return;
    }
    final StickerArt art;
    try {
      art = await StickerArt.build(arabic: StickerLabels.arabicOf(word));
    } catch (e) {
      debugPrint('⚠️ [Sticker] Tanıtım çizilemedi: $e');
      return widget.intro.hide();
    }
    if (!mounted || !identical(widget.intro.value, word)) return art.dispose();
    // Bu arada başka sekmeye geçildi ya da pencere açıldıysa gösterilmiş sayılmaz.
    if (!TickerMode.valuesOf(context).enabled || ModalRoute.isCurrentOf(context) == false) {
      art.dispose();
      return widget.intro.hide();
    }
    _set(word, art);
    unawaited(_motion.forward(from: 0));
    widget.intro.shown(untilTouched: MediaQuery.accessibleNavigationOf(context));
  }

  void _set(WordModel? word, StickerArt? art) {
    final old = _art;
    setState(() {
      _word = word;
      _art = art;
    });
    old?.dispose();
  }

  void _try(WordModel word) {
    unawaited(TurkceAnalyticsService.cikartmaTanitimi('denendi'));
    widget.onTry(word);
  }

  @override
  Widget build(BuildContext context) {
    final word = _word, art = _art;
    if (word == null || art == null) return const SizedBox.shrink();
    // Kart belirirken altındaki düğmeye basan parmak ona basmış olmasın.
    return AnimatedBuilder(
      animation: _motion,
      builder: (_, card) => IgnorePointer(ignoring: !_motion.isCompleted, child: card),
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _rise,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Dismissible(
                key: ValueKey('sticker-intro-${word.kelime}'),
                direction: DismissDirection.down,
                onDismissed: (_) {
                  _set(null, null);
                  widget.intro.close();
                },
                child: _card(context, word, art),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, WordModel word, StickerArt art) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? Colors.white : const Color(0xFF1C1C1E);
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 6))],
        ),
        child: Material(
          color: isDark ? const Color(0xFF2C2C2E) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: isDark ? const Color(0xFF48484A) : const Color(0xFFD0D0D0), width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _try(word),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  _sticker(isDark, art),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                l10n.cikartmaTanitim,
                                style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: ink),
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkResponse(
                              key: const ValueKey('sticker-intro-close'),
                              onTap: widget.intro.close,
                              radius: 20,
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: const Color(0xFF8E8E93),
                                  semanticLabel: l10n.kapat,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          key: const ValueKey('sticker-intro-try'),
                          onPressed: () => _try(word),
                          icon: const Icon(Icons.emoji_emotions_outlined, size: 17),
                          label: Text(l10n.cikartmaYap),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.accent,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const StadiumBorder(),
                            textStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// WhatsApp'ın sohbet zemini üstünde çıkartma. "Yeni" etiketi harflerin üstüne gelmesin diye
  /// köşeden biraz taşar.
  Widget _sticker(bool isDark, StickerArt art) => Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 84,
            height: 84,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0B141A) : const Color(0xFFECE5DB),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ScaleTransition(
              scale: _stick,
              child: CustomPaint(painter: StickerPainter(art)),
            ),
          ),
          PositionedDirectional(
            top: -5,
            start: -5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(5)),
              child: Text(
                l10n.yeni,
                style: const TextStyle(fontSize: 9, height: 1.25, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ),
          ),
        ],
      );
}
