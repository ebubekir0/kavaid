import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Sözlüğün üst alanı: arama satırı hep yerinde durur; altındaki sekme satırı (Emsile / Sözlük /
/// Kuran) aşağı kaydırdıkça onun altına girer, listenin başına dönülürken parmakla birlikte açılır.
/// Listenin ortasında kendiliğinden inmez.
class CollapsingHeader extends StatelessWidget {
  const CollapsingHeader({super.key, required this.color, required this.search, this.tabs});

  static const double searchHeight = 58;
  static const double tabsHeight = 50;

  final Color color;
  final Widget search;

  /// null ise (İngilizce ve Arapça sözlük) yalnız arama satırı.
  final Widget? tabs;

  @override
  Widget build(BuildContext context) => SliverPersistentHeader(
        pinned: true,
        delegate: _HeaderDelegate(
          color: color,
          search: search,
          tabs: tabs,
          topPadding: MediaQuery.paddingOf(context).top,
        ),
      );
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  _HeaderDelegate({
    required this.color,
    required this.search,
    required this.tabs,
    required this.topPadding,
  });

  final Color color;
  final Widget search;
  final Widget? tabs;
  final double topPadding;

  @override
  double get minExtent => topPadding + CollapsingHeader.searchHeight;

  @override
  double get maxExtent => minExtent + (tabs == null ? 0 : CollapsingHeader.tabsHeight);

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final hidden = math.min(shrinkOffset, maxExtent - minExtent);
    return _SnapOnScrollEnd(
      enabled: tabs != null,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Durum çubuğunun zemini bu alanın kendi rengi, simgeleri beyaz.
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        child: Material(
          color: color,
          child: Stack(
            children: [
              if (tabs case final tabs?)
                Positioned(
                  top: minExtent - hidden,
                  left: 0,
                  right: 0,
                  height: CollapsingHeader.tabsHeight,
                  child: Opacity(
                    opacity: (1 - 1.4 * hidden / CollapsingHeader.tabsHeight).clamp(0, 1),
                    child: tabs,
                  ),
                ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: minExtent,
                child: Material(
                  color: color,
                  child: Padding(padding: EdgeInsets.only(top: topPadding), child: search),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_HeaderDelegate old) =>
      old.color != color ||
      old.search != search ||
      old.tabs != tabs ||
      old.topPadding != topPadding;
}

/// Kaydırma sekme satırı yarı açıkken durursa liste yavaşça en yakın uca kayar: ya tam açık ya kapalı.
class _SnapOnScrollEnd extends StatefulWidget {
  const _SnapOnScrollEnd({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<_SnapOnScrollEnd> createState() => _SnapOnScrollEndState();
}

class _SnapOnScrollEndState extends State<_SnapOnScrollEnd> {
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.isScrollingNotifier.removeListener(_onScrollingChanged);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.isScrollingNotifier.addListener(_onScrollingChanged);
  }

  @override
  void dispose() {
    _position?.isScrollingNotifier.removeListener(_onScrollingChanged);
    super.dispose();
  }

  void _onScrollingChanged() {
    final position = _position!;
    if (!widget.enabled || position.isScrollingNotifier.value) return;
    // Kaydırma tam bitmeden yenisi başlatılamaz.
    scheduleMicrotask(() {
      if (!mounted || position != _position || position.isScrollingNotifier.value) return;
      const full = CollapsingHeader.tabsHeight;
      if (position.pixels <= 0 || position.pixels >= full) return;
      final close = position.pixels > full / 2 && position.maxScrollExtent >= full;
      position.animateTo(close ? full : 0, duration: const Duration(milliseconds: 220), curve: Curves.easeInOut);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
