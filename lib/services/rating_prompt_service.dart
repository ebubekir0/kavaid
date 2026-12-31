import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Bizi değerlendirin" penceresinin ne zaman açılacağına karar verir.
///
/// Uygulama ön plandayken geçen süreyi toplar (arka planda saymaz). Toplam
/// kullanım [threshold] süresine ulaşınca [onDue] çağrılır. Anahtarlar yeni
/// (v3) olduğu için bu güncellemeden sonra eski değerlendirme durumundan
/// bağımsız olarak tüm kullanıcılara bir kez sorulur.
class RatingPromptService {
  RatingPromptService({SharedPreferences? prefs, Duration? threshold})
      : _prefs = prefs,
        threshold = threshold ?? const Duration(seconds: _thresholdSeconds);

  /// Test sürümünde beklemeyi kısaltmak için
  /// `--dart-define=RATING_PROMPT_SECONDS=30` verilebilir.
  static const int _thresholdSeconds =
      int.fromEnvironment('RATING_PROMPT_SECONDS', defaultValue: 600);

  static const usageKey = 'rating_v3_usage_seconds';
  static const doneKey = 'rating_v3_done';
  static const showsKey = 'rating_v3_shows';
  static const nextAtKey = 'rating_v3_next_at_seconds';

  /// "Şimdi değil" denince yeniden sormadan önce beklenen ek kullanım.
  static const snoozeSeconds = 20 * 60;

  /// En fazla kaç kez gösterilir.
  static const maxShows = 2;

  /// iOS'ta kendi yıldız penceremiz açılmaz, yalnız App Store'unki istenir.
  static bool get usesStorePromptOnly =>
      defaultTargetPlatform == TargetPlatform.iOS;

  static const _tick = Duration(seconds: 10);

  final Duration threshold;
  SharedPreferences? _prefs;
  Timer? _timer;
  bool _counting = false;

  Future<SharedPreferences> get _p async =>
      _prefs ??= await SharedPreferences.getInstance();

  /// Sayacı başlatır. Süre dolduğunda [onDue] çağrılır; o an pencere
  /// açılamıyorsa [onDue] false döner ve bir sonraki adımda yeniden denenir.
  Future<void> start(Future<bool> Function() onDue) async {
    final prefs = await _p;
    if (prefs.getBool(doneKey) ?? false) return;
    _timer?.cancel();
    _timer = Timer.periodic(_tick, (_) => _onTick(onDue));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _onTick(Future<bool> Function() onDue) async {
    if (_counting) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    _counting = true;
    try {
      final due = await addUsage(_tick.inSeconds);
      if (due && await onDue()) await markShown();
    } finally {
      _counting = false;
    }
  }

  /// Kullanım süresine [seconds] ekler; pencerenin açılma zamanı geldiyse
  /// true döner.
  Future<bool> addUsage(int seconds) async {
    final prefs = await _p;
    if (prefs.getBool(doneKey) ?? false) {
      stop();
      return false;
    }
    final total = (prefs.getInt(usageKey) ?? 0) + seconds;
    await prefs.setInt(usageKey, total);
    final nextAt = prefs.getInt(nextAtKey) ?? threshold.inSeconds;
    return total >= nextAt;
  }

  /// Pencere gösterildi: sayacı ileri at, sınır dolduysa bir daha sorma.
  Future<void> markShown() async {
    final prefs = await _p;
    final shows = (prefs.getInt(showsKey) ?? 0) + 1;
    await prefs.setInt(showsKey, shows);
    if (shows >= maxShows) {
      await markDone();
      return;
    }
    final total = prefs.getInt(usageKey) ?? 0;
    await prefs.setInt(nextAtKey, total + snoozeSeconds);
  }

  /// Kullanıcı puan verdi (ya da bir daha sorulmamalı).
  Future<void> markDone() async {
    final prefs = await _p;
    await prefs.setBool(doneKey, true);
    stop();
  }

  /// Hata ayıklama: değerlendirme durumunu sıfırla.
  Future<void> reset() async {
    final prefs = await _p;
    for (final k in [usageKey, doneKey, showsKey, nextAtKey]) {
      await prefs.remove(k);
    }
  }
}
