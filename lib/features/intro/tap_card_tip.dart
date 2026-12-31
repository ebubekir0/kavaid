import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/l10n.dart';
import '../../services/turkce_analytics_service.dart';
import '../../utils/app_theme.dart';
import '../sticker/sticker_intro.dart';

/// "Karta dokun" ipucu görünsün mü? Görünüşü: [TapCardTipBar], ilk sonuç kartının altında.
///
/// Sonuçlar gelip yazma durunca belirir, yeni aramada gider. Toplam en çok [maxTimes] aramada
/// çıkar; kullanıcı bir karta dokununca ([cardTapped]) ya da çarpıya basınca bir daha çıkmaz.
class TapCardTip extends ValueNotifier<bool> {
  TapCardTip({this.wait = const Duration(milliseconds: 900)}) : super(false);

  static const String timesKey = 'karta_dokunma_ipucu_sayisi';
  static const int maxTimes = 3;

  /// Sonuçlardan sonra beklenen süre: yazarken her harfte listeyi oynatmasın.
  final Duration wait;

  Timer? _timer;
  int _turn = 0;

  /// Artık gösterilmeyecek: kullanıcı biliyor ya da hakkı doldu.
  bool _over = false;

  /// Arama sonuçları ekrana geldi. [canShow] süre dolunca sorulur.
  void resultsShown(bool Function() canShow) {
    if (_over) return;
    final turn = ++_turn;
    _timer?.cancel();
    _timer = Timer(wait, () => unawaited(_offer(turn, canShow)));
  }

  Future<void> _offer(int turn, bool Function() canShow) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final times = prefs.getInt(timesKey) ?? 0;
      // Çıkartma tanıtımını gören, kart açmış demektir.
      final hasOpenedCard = (prefs.getInt(StickerIntro.timesKey) ?? 0) > 0;
      if (times >= maxTimes || hasOpenedCard) _over = true;
      if (_over || turn != _turn || !canShow()) return;
      value = true;
      unawaited(TurkceAnalyticsService.kartaDokunmaTanitimi('goruldu'));
      await prefs.setInt(timesKey, times + 1);
    } catch (e) {
      debugPrint('⚠️ [TapCardTip] İpucu gösterilemedi: $e');
    }
  }

  /// Arama ya da sekme değişti.
  void hide() {
    _turn++;
    _timer?.cancel();
    value = false;
  }

  /// Kullanıcı bir karta dokundu.
  void cardTapped() {
    if (_over) return;
    if (value) unawaited(TurkceAnalyticsService.kartaDokunmaTanitimi('denendi'));
    _finish();
  }

  void close() {
    unawaited(TurkceAnalyticsService.kartaDokunmaTanitimi('kapatildi'));
    _finish();
  }

  void _finish() {
    _over = true;
    hide();
    unawaited(_remember());
  }

  static Future<void> _remember() async {
    try {
      await (await SharedPreferences.getInstance()).setInt(timesKey, maxTimes);
    } catch (e) {
      debugPrint('⚠️ [TapCardTip] Kaydedilemedi: $e');
    }
  }

  @override
  void dispose() {
    _turn++;
    _timer?.cancel();
    super.dispose();
  }
}

/// Kartın altındaki mavi balon; oku karta bakar. Yer açarak gelir, alttaki sonucun üstünü kapatmaz.
class TapCardTipBar extends StatelessWidget {
  const TapCardTipBar({super.key, required this.tip});

  final TapCardTip tip;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: tip,
        builder: (_, visible, balloon) => AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: visible ? balloon : const SizedBox(width: double.infinity),
        ),
        child: _balloon(),
      );

  Widget _balloon() => Semantics(
        container: true,
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(size: const Size(18, 9), painter: _ArrowPainter(AppTheme.accent)),
              Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 6),
                decoration: BoxDecoration(
                  color: AppTheme.accent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 2))],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.touch_app_rounded, size: 20, color: Colors.white),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        l10n.kartaDokunTanitim,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    InkResponse(
                      key: const ValueKey('tap-tip-close'),
                      onTap: tip.close,
                      radius: 20,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: const Color(0xCCFFFFFF),
                          semanticLabel: l10n.kapat,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
        Path()
          // Balonla arasında ince çizgi kalmasın diye yarım piksel taşar.
          ..moveTo(0, size.height + 0.5)
          ..lineTo(size.width / 2, 0)
          ..lineTo(size.width, size.height + 0.5)
          ..close(),
        Paint()..color = color,
      );

  @override
  bool shouldRepaint(_ArrowPainter old) => old.color != color;
}
