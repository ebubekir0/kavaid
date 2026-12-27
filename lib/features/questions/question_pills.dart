import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:kavaid/utils/app_theme.dart';

import 'dictionary_questions.dart';

/// Boş sözlük ekranındaki üç hazır soru ve altındaki Yenile düğmesi. Dokununca cevabın yazdığı
/// sözlük kartı açılır. Yeni sorular yukarıdan aşağı belirir; sekme değiştirip ya da karttan
/// dönünce aynı sorular beklemeden, yerinde durur.
class QuestionPills extends StatefulWidget {
  const QuestionPills({super.key, required this.isDarkMode, required this.onAsk, this.source});

  final bool isDarkMode;
  final void Function(DictionaryQuestion question) onAsk;
  final DictionaryQuestions? source;

  @override
  State<QuestionPills> createState() => _QuestionPillsState();
}

class _QuestionPillsState extends State<QuestionPills> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final DictionaryQuestions _source = widget.source ?? DictionaryQuestions.instance;
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late List<DictionaryQuestion> _questions = _source.ready;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_questions.isEmpty) {
      unawaited(_show(_source.current()));
    } else {
      _reveal.value = 1;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reveal.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_show(_source.current()));
  }

  Future<void> _show(Future<List<DictionaryQuestion>> next) async {
    final questions = await next;
    if (!mounted || identical(questions, _questions)) return;
    setState(() => _questions = questions);
    unawaited(_reveal.forward(from: 0));
  }

  /// Satırlar yukarıdan aşağı sırayla belirir.
  Animation<double> _revealOf(int row) =>
      _reveal.drive(CurveTween(curve: Interval(row * 0.18, row * 0.18 + 0.46, curve: Curves.easeOut)));

  @override
  Widget build(BuildContext context) {
    if (_questions.isEmpty) return const SizedBox(width: double.infinity);
    final ink = widget.isDarkMode ? Colors.white : const Color(0xFF1C1C1E);
    return Column(
      children: [
        Text(
          l10n.soruBaslik,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3, color: ink),
        ),
        const SizedBox(height: 14),
        for (final (row, question) in _questions.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FadeTransition(
              opacity: _revealOf(row),
              child: _Pill(
                question: question,
                isDarkMode: widget.isDarkMode,
                ink: ink,
                onTap: () => widget.onAsk(question),
              ),
            ),
          ),
        const SizedBox(height: 4),
        _RenewButton(isDarkMode: widget.isDarkMode, onTap: () => _show(_source.renew())),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.question, required this.isDarkMode, required this.ink, required this.onTap});

  final DictionaryQuestion question;
  final bool isDarkMode;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    final parts = question.template(l10n).split(DictionaryQuestion.slot);
    return Material(
      color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_rounded, size: 17, color: isDarkMode ? AppTheme.accentLight : AppTheme.accent),
              const SizedBox(width: 8),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: parts.first),
                      if (parts.length > 1) ...[
                        TextSpan(
                          text: question.arabic,
                          style: const TextStyle(
                            fontFamily: 'ScheherazadeNew',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                        TextSpan(text: parts.last),
                      ],
                    ],
                  ),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.25, color: ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soruların altındaki Yenile düğmesi: hafif mavi küçük hap. Dokununca oku bir tur döner.
class _RenewButton extends StatefulWidget {
  const _RenewButton({required this.isDarkMode, required this.onTap});

  final bool isDarkMode;
  final VoidCallback onTap;

  @override
  State<_RenewButton> createState() => _RenewButtonState();
}

class _RenewButtonState extends State<_RenewButton> {
  int _turns = 0;

  @override
  Widget build(BuildContext context) {
    final ink = widget.isDarkMode ? AppTheme.accentLight : AppTheme.accent;
    const shape = StadiumBorder();
    return Material(
      color: AppTheme.accent.withValues(alpha: widget.isDarkMode ? 0.24 : 0.12),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: () {
          setState(() => _turns++);
          widget.onTap();
        },
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(13, 9, 17, 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [
              AnimatedRotation(
                turns: _turns.toDouble(),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                child: Icon(Icons.refresh_rounded, size: 19, color: ink),
              ),
              Text(
                l10n.soruYenile,
                style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
