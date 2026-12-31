import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/l10n.dart';
import '../../models/word_model.dart';
import '../../services/turkce_analytics_service.dart';
import '../../utils/app_fonts.dart';
import '../../utils/app_theme.dart';
import '../../widgets/word_share_card.dart';
import '../sticker/sticker_intro.dart';
import '../sticker/sticker_pack.dart';
import '../sticker/sticker_sheet.dart';

/// Kelime paylaşma tanıtımı ne zaman görünür? Değeri, tanıtımda kartı gösterilen kelimedir; null
/// ise tanıtım yoktur. Görünüşü: [ShareIntroBar]; aynı anda kartın paylaş simgesi de halkalanır.
///
/// Çıkartma tanıtımı ([StickerIntro]) gibi çalışır: detay açık kalınca belirir, dokunulmazsa gider,
/// açılışta en çok bir, toplamda [maxTimes] kez çıkar. İkisi aynı açılışta çıkmaz ([isTurn]).
/// Kullanıcı kapatınca ya da paylaşma penceresini bir kez açınca ([finish]) artık çıkmaz.
class ShareIntro extends ValueNotifier<WordModel?> {
  ShareIntro({
    this.wait = const Duration(milliseconds: 900),
    this.stay = const Duration(seconds: 10),
  }) : super(null);

  static const String timesKey = 'paylasma_tanitim_sayisi';
  static const int maxTimes = 3;

  /// Detay açıldıktan sonra beklenen süre: önce kart yerine otursun, kelime okunsun.
  final Duration wait;

  /// Dokunulmazsa ekranda kaldığı süre.
  final Duration stay;

  static ShareIntro? _onScreen;

  Timer? _timer;
  int _turn = 0;

  /// Bu açılışta gösterildi ya da hiç gösterilmeyecek.
  bool _over = false;

  /// Bu açılışta sıra paylaşmada mı? Değilse çıkartma tanıtımının sırasıdır. Çıkartma önce gelir,
  /// sonra açılıştan açılışa sırayla çıkarlar; çıkartma tanıtımı bittiyse ya da bu telefonda hiç
  /// çıkmayacaksa (iPhone, WhatsApp yok) sıra paylaşmanındır.
  static Future<bool> isTurn({bool? stickersSupported}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final times = prefs.getInt(timesKey) ?? 0;
      if (times >= maxTimes) return false;
      if (!(stickersSupported ?? StickerSheet.isSupported)) return true;
      final stickerTimes = prefs.getInt(StickerIntro.timesKey) ?? 0;
      if (stickerTimes > times) return true;
      return !(await WhatsAppStickers.state()).installed;
    } catch (e) {
      debugPrint('⚠️ [ShareIntro] Sıra belirlenemedi: $e');
      return false;
    }
  }

  void cardOpened(WordModel word) {
    if (_over) return;
    final turn = ++_turn;
    _timer?.cancel();
    _timer = Timer(wait, () => unawaited(_offer(word, turn)));
  }

  Future<void> _offer(WordModel word, int turn) async {
    try {
      final times = (await SharedPreferences.getInstance()).getInt(timesKey) ?? 0;
      _over = times >= maxTimes;
    } catch (e) {
      debugPrint('⚠️ [ShareIntro] Tanıtım gösterilemedi: $e');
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
      unawaited(TurkceAnalyticsService.paylasmaTanitimi('goruldu'));
    }
    _timer?.cancel();
    if (!untilTouched) _timer = Timer(stay, hide);
  }

  void close() {
    unawaited(finish());
    unawaited(TurkceAnalyticsService.paylasmaTanitimi('kapatildi'));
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
    _turn++;
    _timer?.cancel();
    if (_onScreen == this) _onScreen = null;
    super.dispose();
  }
}

/// Tanıtım kartı: solda detayı açılan kelimenin paylaşılacak görseli, yanında ne işe yaradığı ve
/// "Kelimeyi paylaş" düğmesi. Ölçüsü ve hareketi çıkartma tanıtımıyla aynıdır.
class ShareIntroBar extends StatefulWidget {
  const ShareIntroBar({super.key, required this.intro, required this.onTry});

  final ShareIntro intro;
  final void Function(WordModel word) onTry;

  @override
  State<ShareIntroBar> createState() => _ShareIntroBarState();
}

class _ShareIntroBarState extends State<ShareIntroBar> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _fade = _motion.drive(CurveTween(curve: const Interval(0, 0.7, curve: Curves.easeOut)));
  late final Animation<Offset> _rise = _motion
      .drive(CurveTween(curve: Curves.easeOutCubic))
      .drive(Tween(begin: const Offset(0, 0.45), end: Offset.zero));

  WordModel? _word;

  @override
  void initState() {
    super.initState();
    widget.intro.addListener(_update);
    // Tanıtım, klavye açıkken (bu parça ekranda yokken) istenmiş olabilir.
    if (widget.intro.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_update());
      });
    }
  }

  @override
  void dispose() {
    widget.intro.removeListener(_update);
    _motion.dispose();
    super.dispose();
  }

  Future<void> _update() async {
    final word = widget.intro.value;
    if (word == null) {
      if (_word == null) return;
      await _motion.reverse();
      if (mounted && widget.intro.value == null) setState(() => _word = null);
      return;
    }
    // Bu arada başka sekmeye geçildi ya da pencere açıldıysa gösterilmiş sayılmaz.
    if (!TickerMode.valuesOf(context).enabled || ModalRoute.isCurrentOf(context) == false) {
      return widget.intro.hide();
    }
    setState(() => _word = word);
    unawaited(_motion.forward(from: 0));
    widget.intro.shown(untilTouched: MediaQuery.accessibleNavigationOf(context));
  }

  void _try(WordModel word) {
    unawaited(TurkceAnalyticsService.paylasmaTanitimi('denendi'));
    widget.onTry(word);
  }

  @override
  Widget build(BuildContext context) {
    final word = _word;
    if (word == null) return const SizedBox.shrink();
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
                key: ValueKey('share-intro-${word.kelime}'),
                direction: DismissDirection.down,
                onDismissed: (_) {
                  setState(() => _word = null);
                  widget.intro.close();
                },
                child: _card(context, word),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, WordModel word) {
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
                  _picture(word),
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
                                l10n.paylasmaTanitim,
                                style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: ink),
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkResponse(
                              key: const ValueKey('share-intro-close'),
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
                          key: const ValueKey('share-intro-try'),
                          onPressed: () => _try(word),
                          icon: const Icon(Icons.share_rounded, size: 16),
                          label: Text(l10n.kelimeyiPaylas),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.accent,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const StadiumBorder(),
                            textStyle: AppFonts.base.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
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

  /// Paylaşılacak görselin kendisi, küçültülmüş.
  Widget _picture(WordModel word) => ExcludeSemantics(
        child: Container(
          width: 84,
          height: 84,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(10)),
          child: FittedBox(child: WordShareCard(word: word, background: ShareBackground.blue)),
        ),
      );
}
