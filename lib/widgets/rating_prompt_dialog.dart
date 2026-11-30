import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kavaid/l10n/l10n.dart';

import '../utils/app_theme.dart';

/// "Bizi değerlendirin" penceresi: kullanıcı yıldızı seçer, Gönder'e basınca
/// seçilen yıldız sayısı döner (vazgeçerse null). Ardından mağazanın kendi
/// değerlendirme penceresi açılır.
class RatingPromptDialog extends StatefulWidget {
  const RatingPromptDialog({super.key, required this.isDarkMode});

  final bool isDarkMode;

  static Future<int?> show(BuildContext context, {required bool isDarkMode}) {
    return showDialog<int>(
      context: context,
      barrierDismissible: true,
      builder: (_) => RatingPromptDialog(isDarkMode: isDarkMode),
    );
  }

  @override
  State<RatingPromptDialog> createState() => _RatingPromptDialogState();
}

class _RatingPromptDialogState extends State<RatingPromptDialog> {
  int _stars = 0;

  @override
  Widget build(BuildContext context) {
    final dark = widget.isDarkMode;
    final accent = AppTheme.accent;
    final bg = dark ? const Color(0xFF2C2C2E) : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = dark ? Colors.white60 : const Color(0xFF6B6B70);
    const gold = Color(0xFFFFB300);

    return Dialog(
      backgroundColor: bg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.favorite_rounded, color: accent, size: 28),
            ),
            const SizedBox(height: 14),
            Text(
              l10n.kavaidIDegerlendir,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.gorusunBizimIcinCokDegerli,
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 14, height: 1.35),
            ),
            const SizedBox(height: 18),
            Text(
              l10n.kacYildizVerirsin,
              style: TextStyle(
                color: fg,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    Semantics(
                      button: true,
                      selected: i <= _stars,
                      label: '$i',
                      child: InkResponse(
                        key: ValueKey('rating_star_$i'),
                        radius: 26,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _stars = i);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: AnimatedScale(
                            scale: i <= _stars ? 1.12 : 1,
                            duration: const Duration(milliseconds: 140),
                            child: Icon(
                              i <= _stars
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 42,
                              color: i <= _stars
                                  ? gold
                                  : (dark ? Colors.white38 : Colors.black26),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    key: const ValueKey('rating_not_now'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: muted,
                      minimumSize: const Size.fromHeight(46),
                    ),
                    child: Text(l10n.simdiDegil),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('rating_submit'),
                    onPressed: _stars == 0
                        ? null
                        : () => Navigator.of(context).pop(_stars),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      l10n.puanGonder,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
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
