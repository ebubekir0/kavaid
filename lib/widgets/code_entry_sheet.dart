import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kavaid/l10n/l10n.dart';

import '../services/auth_service.dart';
import '../services/creator_code_service.dart';
import '../services/promo_code_service.dart';

/// Kod penceresinin sonucu.
enum CodeEntryOutcome {
  /// Üretici kodu uygulandı, kullanıcı "ücretsiz başla"ya dokundu.
  creatorSubscribe,

  /// Üretici kodu uygulandı, kullanıcı "Şimdi değil" dedi.
  creatorLater,

  /// Eski promosyon / sınıf kodu kullanıldı (Premium hesaba tanımlandı).
  promoRedeemed,
}

/// Ortak kod alanı (profil ve Premium ekranı). Önce üretici kodu mu diye
/// kavaid.app'e sorulur; değilse eski promosyon kodu olarak denenir, böylece
/// daha önce dağıtılan promosyon kodları da aynı alandan çalışır.
/// Üretici kodu uygulanınca pencere "1 ay ücretsiz başla" düğmesini gösterir.
Future<CodeEntryOutcome?> showCodeEntrySheet(BuildContext context) async {
  if (!AuthService().isSignedIn) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.lutfenOnceGirisYapin)));
    return null;
  }
  final outcome = await showModalBottomSheet<CodeEntryOutcome>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF1C1C1E)
        : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _CodeEntrySheet(),
  );
  if (outcome == CodeEntryOutcome.promoRedeemed && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l10n.tebrikler1AyPremiumHesabiniza),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 4),
      ));
  }
  return outcome;
}

class _CodeEntrySheet extends StatefulWidget {
  const _CodeEntrySheet();

  @override
  State<_CodeEntrySheet> createState() => _CodeEntrySheetState();
}

class _CodeEntrySheetState extends State<_CodeEntrySheet> {
  static const _blue = Color(0xFF0D47A1);
  final _controller = TextEditingController();
  String? _message;
  bool _busy = false;

  /// Uygulanan üretici kodu: doluysa pencere başarı görünümüne geçer.
  String? _appliedCode;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() => _message = l10n.kodGecersiz);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });

    final creator = CreatorCodeService();
    final isCreator = await creator.isCreatorCode(raw);
    if (!mounted) return;
    if (isCreator == null) {
      setState(() {
        _busy = false;
        _message = l10n.kodAgHatasi;
      });
      return;
    }

    if (isCreator) {
      final result = await creator.apply(raw, validated: true);
      if (!mounted) return;
      String? message;
      switch (result.status) {
        case CreatorCodeStatus.success:
          setState(() {
            _busy = false;
            _appliedCode = result.code;
          });
          return;
        case CreatorCodeStatus.alreadyHasCode:
          message = l10n.kodZatenVarP1(result.code ?? '');
        case CreatorCodeStatus.invalid:
          message = l10n.kodGecersiz;
        case CreatorCodeStatus.notEligible:
          message = l10n.kodYeniAbonelere;
        case CreatorCodeStatus.networkError:
          message = l10n.kodAgHatasi;
        case CreatorCodeStatus.loginRequired:
          message = l10n.lutfenOnceGirisYapin;
      }
      setState(() {
        _busy = false;
        _message = message;
      });
      return;
    }

    // Üretici kodu değil: eski promosyon / sınıf kodu.
    final promo = await PromoCodeService().redeemPromoCode(raw);
    if (!mounted) return;
    if (promo == 'success') {
      Navigator.of(context).pop(CodeEntryOutcome.promoRedeemed);
      return;
    }
    setState(() {
      _busy = false;
      _message = switch (promo) {
        'already_used' => l10n.buKoduDahaOnceKullandiniz,
        'expired' => l10n.buKodunSuresiDolmus,
        'used' => l10n.buKodunKullanimLimitiDolmus,
        'login_required' => l10n.lutfenOnceGirisYapin,
        _ => l10n.kodGecersiz,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? const Color(0xFF64B5F6) : _blue;
    final muted = dark ? Colors.white70 : Colors.black54;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottom),
      child: _appliedCode == null
          ? _buildEntry(accent, muted)
          : _buildApplied(_appliedCode!, accent, muted),
    );
  }

  Widget _buildEntry(Color accent, Color muted) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.kodGirBaslik,
          style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: accent),
        ),
        const SizedBox(height: 6),
        Text(l10n.kodGirAciklama, style: GoogleFonts.outfit(fontSize: 13.5, color: muted)),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLength: 20,
          onChanged: (_) {
            if (_message != null) setState(() => _message = null);
          },
          onSubmitted: (_) => _submit(),
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: 3, color: accent),
          decoration: InputDecoration(
            counterText: '',
            hintText: 'KOD',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (_message != null) ...[
          const SizedBox(height: 10),
          Text(
            _message!,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(fontSize: 13.5, color: Colors.red.shade400),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: _busy ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: _blue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : Text(l10n.kodUygula, style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildApplied(String code, Color accent, Color muted) {
    final days = CreatorCodeService().trialDays;
    final shortTrial = CreatorCodeService.isShortTrial(days);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.check_circle_rounded, color: Color(0xFF2E7D32), size: 52),
        const SizedBox(height: 10),
        Text(
          l10n.kodUygulandiBaslik,
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(fontSize: 21, fontWeight: FontWeight.bold, color: accent),
        ),
        const SizedBox(height: 6),
        Text(
          shortTrial ? l10n.kodUygulandiGunP1(code, days) : l10n.kodUygulandiP1(code),
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(fontSize: 14, color: muted),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).pop(CodeEntryOutcome.creatorSubscribe),
            style: ElevatedButton.styleFrom(
              backgroundColor: _blue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(
              shortTrial ? l10n.gunUcretsizBaslaP1(days) : l10n.birAyUcretsizBasla,
              style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.of(context).pop(CodeEntryOutcome.creatorLater),
          child: Text(l10n.simdiDegil, style: GoogleFonts.outfit(fontSize: 14, color: muted)),
        ),
      ],
    );
  }
}
