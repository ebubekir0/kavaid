import 'dart:developer';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Açılış ve arama süreleri için ölçüm kayıtları. Debug derlemede ya da
/// `--dart-define=PERF_LOG=true` verilen ölçüm derlemesinde yazılır; mağaza sürümünde susar.
/// `adb logcat | grep PERF` ile okunur.
class PerfLog {
  PerfLog._();

  static const _enabled = bool.fromEnvironment('PERF_LOG') || !kReleaseMode;
  static final Stopwatch _sinceStart = Stopwatch()..start();

  /// main() başında çağrılır; süreler buradan itibaren sayılır.
  static void start() {
    _clock = Timeline.now;
    _sinceStart
      ..reset()
      ..start();
  }

  static int _clock = 0;

  /// Geciken kareler: ekran nerede takılıyor? Yalnız ölçüm derlemesinde.
  static void watchFrames() {
    if (!const bool.fromEnvironment('PERF_LOG')) return;
    SchedulerBinding.instance.addTimingsCallback((timings) {
      for (final t in timings) {
        if (t.totalSpan.inMilliseconds < 20) continue;
        final at = (t.timestampInMicroseconds(FramePhase.vsyncStart) - _clock) ~/ 1000;
        _write('kare ${t.totalSpan.inMilliseconds}ms (kurma ${t.buildDuration.inMilliseconds}, çizim ${t.rasterDuration.inMilliseconds}) +${at}ms');
      }
    });
  }

  static void mark(String name) => _write('$name +${_sinceStart.elapsedMilliseconds}ms');

  static void took(String name, Stopwatch sw) => _write('$name ${sw.elapsedMilliseconds}ms');

  static void note(String line) => _write(line);

  /// Ölçüm derlemesinde (`--dart-define=PERF_BENCH=true`) açılış bitince o sözlük
  /// dilinde bu aramalar yapılır ve süreleri yazılır: telefonda klavyeye dokunmadan ölçüm.
  static const bench = bool.fromEnvironment('PERF_BENCH');
  static const benchQueries = <String, List<String>>{
    'tr': ['kitap', 'su', 'yazmak', 'güzel', 'كتاب'],
    'en': ['book', 'water', 'write', 'beautiful', 'كتاب', 'ماء', 'كتب', 'جميل'],
    'id': ['buku', 'air', 'menulis', 'indah', 'كتاب'],
    'ms': ['buku', 'air', 'menulis', 'cantik', 'كتاب'],
    'ur': ['کتاب', 'پانی', 'لکھنا', 'خوبصورت', 'كتب'],
    'fr': ['livre', 'eau', 'écrire', 'beau', 'كتاب'],
    'bn': ['বই', 'পানি', 'লেখা', 'সুন্দর', 'كتاب'],
  };

  // Release'de debugPrint susturulduğu için doğrudan print
  // ignore: avoid_print
  static void _write(String line) => _enabled ? print('PERF $line') : null;
}
