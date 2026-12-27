import 'package:flutter/widgets.dart';

/// Aşağı kaydırınca gizlenen, yukarı kaydırınca geri gelen çubuk: gizliyken değeri true.
///
/// Liste başındayken ve kaydırılacak yer kalmayınca (kart kapandı, sonuç azaldı) hep görünür;
/// yoksa kullanıcı onu geri getiremez.
class HideOnScroll extends ValueNotifier<bool> {
  HideOnScroll() : super(false);

  /// Sözlükte kaydırırken gizlenen alt gezinme çubuğu.
  static final navBar = HideOnScroll();

  /// Parmağın küçük titremeleri çubuğu oynatmasın.
  static const double _hideAfter = 24;
  static const double _showAfter = 40;

  /// Son yön değişiminden beri kaydırılan yol; aşağı doğru artı.
  double _travel = 0;

  void show() {
    _travel = 0;
    value = false;
  }

  void onScroll(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification || !_isMainList(notification.depth, notification.metrics)) return;
    final delta = notification.scrollDelta ?? 0;
    if (notification.metrics.extentBefore <= 0) return show();
    if (delta.sign != _travel.sign) _travel = 0;
    _travel += delta;
    if (_travel > _hideAfter) value = true;
    if (_travel < -_showAfter) value = false;
  }

  void onMetricsChanged(ScrollMetricsNotification notification) {
    final metrics = notification.metrics;
    if (_isMainList(notification.depth, metrics) && metrics.maxScrollExtent <= metrics.minScrollExtent) show();
  }

  static bool _isMainList(int depth, ScrollMetrics metrics) => depth == 0 && metrics.axis == Axis.vertical;
}
