import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/subscription_screen.dart';
import '../services/auth_service.dart';
import '../services/purchase_manager.dart';
import '../services/dictionary_language.dart';
import '../services/language_service.dart';
import '../services/learn_language.dart';
import 'dictionary_language_tile.dart';
import 'email_auth_sheet.dart';
import 'language_tile.dart';
import 'package:kavaid/l10n/l10n.dart';

/// İlk açılışta uygulamanın tüm özelliklerini, uygulamadan alınmış gerçek
/// ekran görüntüleri üzerinde numaralı işaretlerle anlatan, yana kaydırmalı
/// tanıtım. Yalnızca yeni kurulumda bir kez gösterilir. İlk sayfada uygulama dili ve
/// sözlük dili seçilir (cihaz diline göre hazır seçili gelir); son sayfada isteğe bağlı
/// kayıt / giriş vardır.
class AppIntroScreen extends StatefulWidget {
  final bool isDarkMode;

  /// Verilirse tanıtım açılış ekranının içinde gösterilir ve bitince bu çağrılır;
  /// verilmezse kendi sayfası olarak açılmıştır ve kapanınca geri gider.
  final VoidCallback? onDone;

  const AppIntroScreen({super.key, required this.isDarkMode, this.onDone});

  /// Açılış ekranının içindeki tanıtım için sabit anahtar: dil değişince açılış ekranı
  /// yeniden kurulsa da tanıtım kaldığı sayfada kalır.
  static final GlobalKey inlineKey = GlobalKey();

  static const _aiIntroSeenKey = 'ai_intro_seen_v1';
  static const _trialOfferShownKey = 'onboarding_trial_offer_shown_v1';

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(LanguageService.appIntroPendingKey) == true;
  }

  /// Tanıtım açık mı. Dil değişince arkadaki ana ekran yeniden kurulur; tanıtım ikinci
  /// kez açılmasın.
  static bool _isOpen = false;

  static Future<void> show(BuildContext context, {required bool isDarkMode}) async {
    if (_isOpen) return;
    _isOpen = true;
    // Açık bir klavye tanıtımın üstünde kalmasın
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 280),
          pageBuilder: (_, _, _) => AppIntroScreen(isDarkMode: isDarkMode),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } finally {
      _isOpen = false;
    }
  }

  @override
  State<AppIntroScreen> createState() => _AppIntroScreenState();
}

/// Ekran görüntüsünde vurgulanan alan. Koordinatlar telefonun orijinal
/// ekran görüntüsündeki pikseller (1080 genişlik); görsel y=105'ten
/// (durum çubuğunun altından) başlar.
class _Callout {
  final String label;
  final double left;
  final double top;
  final double right;
  final double bottom;

  const _Callout(this.label, this.left, this.top, this.right, this.bottom);
}

class _IntroPage {
  final String title;
  final String text;
  final String image;
  final Color color;
  final List<_Callout> callouts;
  final bool isNew;

  const _IntroPage({
    required this.title,
    required this.text,
    required this.image,
    required this.color,
    required this.callouts,
    this.isNew = false,
  });
}

/// Görseller `assets/intro/` altında, uygulamanın gerçek ekran görüntüleri.
/// Her sayfada en fazla iki işaret: sade ve tek bakışta anlaşılır.
List<_IntroPage> get _introPages => [
  _IntroPage(
    title: DictionaryLanguage.current.value == 'ar' ? l10n.arabicArabicDictionary : l10n.arapcaTurkceSozluk,
    text: l10n.arapcaYaDaTurkceYaz,
    image: 'assets/intro/dictionary.webp',
    color: Color(0xFF007AFF),
    callouts: [
      _Callout(l10n.sesleYaDaArapcaKlavyeyle, 744, 142, 928, 238),
      _Callout(l10n.kokCogulVeOrnekCumleler, 24, 448, 1056, 1576),
    ],
  ),
  _IntroPage(
    title: l10n.fiilKarti,
    text: l10n.fiillerinCekimleriKartinIcinde,
    image: 'assets/intro/verb.webp',
    color: Color(0xFF007AFF),
    callouts: [
      _Callout(l10n.maziMuzariMastarVeEmir, 58, 834, 1022, 1014),
      _Callout(l10n.tumCekimlerIcinEmsileyeGec, 58, 1038, 1022, 1164),
    ],
  ),
  _IntroPage(
    title: l10n.aiAsistan,
    text: l10n.kelimeKartininEnSolundakiSimgeye,
    image: 'assets/intro/ai.webp',
    color: Color(0xFF007AFF),
    isNew: true,
    callouts: [
      _Callout(l10n.sorunuYazYaDaHazir, 584, 662, 1042, 782),
      _Callout(l10n.kisaVeNetCevap, 138, 810, 982, 1396),
    ],
  ),
  _IntroPage(
    title: l10n.emsile,
    text: l10n.m5500DenFazlaFiilin,
    image: 'assets/intro/emsile.webp',
    color: Color(0xFF384D75),
    callouts: [
      _Callout(l10n.fiileDokunKartiAcilsin, 4, 992, 1076, 1206),
      _Callout(l10n.anlamlariVe24SigaCekimi, 12, 1236, 1068, 2120),
    ],
  ),
  // Kuran sözlüğü yalnız Türkçe arayüzde
  if (LanguageService().isTurkishUi)
  _IntroPage(
    title: l10n.kurAnSozlugu,
    text: l10n.kurAnKelimeleriniAyetleriyleOgren,
    image: 'assets/intro/quran.webp',
    color: Color(0xFF4A5729),
    callouts: [
      _Callout(l10n.kelimeVeKurAniAnlamlari, 24, 746, 1056, 1014),
      _Callout(l10n.gectigiAyetVeMeali, 62, 1130, 1018, 1654),
    ],
  ),
  _IntroPage(
    title: l10n.lehceCeviri,
    text: l10n.turkceYazYaDaKonus,
    image: 'assets/intro/translate.webp',
    color: Color(0xFF1A73E8),
    callouts: [
      _Callout(l10n.karsiligiVeOkunusu, 44, 530, 1032, 758),
      _Callout(l10n.lehceyiSecYaDaSesle, 44, 1566, 1034, 2030),
    ],
  ),
  _IntroPage(
    title: l10n.listelerVeKartlar,
    text: l10n.kaydettiginHerSeyTekYerde,
    image: 'assets/intro/lists.webp',
    color: Color(0xFFFF9500),
    callouts: [
      _Callout(l10n.listeYaDaKartlarlaTekrar, 46, 290, 1034, 432),
      _Callout(l10n.sozlukKurAnVeEmsile, 24, 466, 1056, 968),
    ],
  ),
  // Öğren: anlam dili tr/en/id/ms/ur ise
  if (LearnLanguage.isEnabled)
  _IntroPage(
    title: l10n.ogren,
    text: l10n.a1DenC1EResimli,
    image: 'assets/intro/learn.webp',
    color: Color(0xFF34C759),
    callouts: [
      _Callout(l10n.kelimeyeDokunAnlamiCiksin, 900, 722, 1078, 976),
      _Callout(l10n.metniSesliDinle, 300, 1944, 780, 2122),
    ],
  ),
];

TextStyle _inter({
  required double size,
  required FontWeight weight,
  required Color color,
  double? height,
  double? letterSpacing,
}) => TextStyle(
  fontFamily: 'Roboto',
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// İlk sayfanın (dil seçimi) rengi.
const _languagePageColor = Color(0xFF007AFF);

/// Son sayfanın (kayıt / giriş) rengi.
const _accountPageColor = Color(0xFF007AFF);

/// Firebase hazır değilse (testler) giriş yapılmamış sayılır.
bool _isSignedIn() {
  try {
    return AuthService().isSignedIn;
  } catch (_) {
    return false;
  }
}

class _AppIntroScreenState extends State<AppIntroScreen> {
  final PageController _controller = PageController();
  int _index = 0;
  bool _sawAiPage = false;
  bool _finished = false;

  /// Giriş yapılmamışsa sonda kayıt / giriş sayfası (zorunlu değil).
  late final bool _showAccount = !_isSignedIn();

  /// İlk sayfa dil seçimi; özellik sayfaları ondan sonra, en sonda hesap sayfası.
  int get _pageCount => _introPages.length + 1 + (_showAccount ? 1 : 0);

  bool _isAccountPage(int i) => _showAccount && i == _pageCount - 1;

  Color _colorAt(int i) {
    if (i == 0) return _languagePageColor;
    if (_isAccountPage(i)) return _accountPageColor;
    return _introPages[i - 1].color;
  }

  @override
  void initState() {
    super.initState();
    // Seçilen dille metinler ve sayfalar (Kur'an, Öğren) hemen güncellensin
    LanguageService().addListener(_onLanguageChanged);
    DictionaryLanguage.current.addListener(_onLanguageChanged);
  }

  void _onLanguageChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Kaydırırken görsel gecikmesin diye hepsini önceden çöz.
    for (final page in _introPages) {
      precacheImage(AssetImage(page.image), context, onError: (_, _) {});
    }
  }

  @override
  void dispose() {
    LanguageService().removeListener(_onLanguageChanged);
    DictionaryLanguage.current.removeListener(_onLanguageChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finished) return;
    _finished = true;
    LanguageService().markIntroDone();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(LanguageService.appIntroPendingKey, false);
      // AI sayfasını gördüyse ana ekrandaki AI tanıtım kartı tekrar çıkmasın.
      if (_sawAiPage) {
        await prefs.setBool(AppIntroScreen._aiIntroSeenKey, true);
      }
    } catch (_) {}
    if (!mounted) return;
    await _maybeShowTrialOffer();
    if (!mounted) return;
    if (widget.onDone != null) {
      widget.onDone!();
    } else {
      Navigator.of(context).pop();
    }
  }

  /// Tanıtımın sonunda, yalnız bir kez: yıllık planda ücretsiz deneme varsa abonelik
  /// ekranı (yıllık önceden seçili, "X gün ücretsiz başla"). Kapatılabilir.
  /// Premium kullanıcıya, denemeye uygun olmayana ve mobil dışında gösterilmez.
  Future<void> _maybeShowTrialOffer() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    final navigator = Navigator.of(context);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(AppIntroScreen._trialOfferShownKey) == true) return;
      final pm = PurchaseManager();
      if (pm.isPremium) return;
      await pm.fetchProducts().timeout(const Duration(seconds: 4));
      if (pm.isPremium) return;
      final days = pm.yearlyTrialDays();
      if (days == null || !mounted) return;
      await prefs.setBool(AppIntroScreen._trialOfferShownKey, true);
      unawaited(FirebaseAnalytics.instance.logEvent(
        name: 'onboarding_paywall_view',
        parameters: {'trial_days': days},
      ));
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => const SubscriptionScreen()),
      );
      unawaited(FirebaseAnalytics.instance.logEvent(
        name: 'onboarding_paywall_close',
        parameters: {'premium': pm.isPremium ? 1 : 0},
      ));
    } catch (e) {
      debugPrint('[Intro] Trial offer skipped: $e');
    }
  }

  void _openAuth({required bool login}) {
    EmailAuthSheet.show(context, initialIsLogin: login, onSuccess: _finish);
  }

  void _next() {
    if (_index == _pageCount - 1) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.isDarkMode;
    final bg = dark ? const Color(0xFF1C1C1E) : Colors.white;
    final text = dark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = dark ? const Color(0xFFB0B0B5) : const Color(0xFF6D6D70);
    final line = dark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5EA);
    // Dil değişince sayfa sayısı azalabilir
    if (_index >= _pageCount) _index = _pageCount - 1;
    final color = _colorAt(_index);
    final isLast = _index == _pageCount - 1;

    return PopScope(
      canPop: false,
      // Geri tuşu "Geç" gibi davranır.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 6, 10, 0),
                child: Row(
                  children: [
                    Text(
                      l10n.markaAdi,
                      style: _inter(
                        size: 17,
                        weight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    const Spacer(),
                    AnimatedOpacity(
                      opacity: isLast ? 0 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: TextButton(
                        key: const Key('intro-skip'),
                        onPressed: isLast ? null : _finish,
                        child: Text(
                          l10n.gec,
                          style: _inter(
                            size: 15,
                            weight: FontWeight.w600,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pageCount,
                  onPageChanged: (i) => setState(() {
                    _index = i;
                    if (i > 0 && i <= _introPages.length && _introPages[i - 1].isNew) {
                      _sawAiPage = true;
                    }
                  }),
                  itemBuilder: (context, i) => i == 0
                      ? _LanguagePageView(
                          dark: dark,
                          textColor: text,
                          mutedColor: muted,
                        )
                      : _isAccountPage(i)
                      ? _AccountPageView(
                          dark: dark,
                          textColor: text,
                          mutedColor: muted,
                          onSignUp: () => _openAuth(login: false),
                          onSignIn: () => _openAuth(login: true),
                        )
                      : _IntroPageView(
                          page: _introPages[i - 1],
                          dark: dark,
                          textColor: text,
                          mutedColor: muted,
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pageCount, (i) {
                  final selected = i == _index;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: selected ? 22 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: selected ? color : line,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  );
                }),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    key: const Key('intro-next'),
                    onPressed: _next,
                    style: FilledButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      isLast ? l10n.tanitimBasla : l10n.tanitimDevam,
                      style: _inter(
                        size: 16,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// İlk sayfa: uygulama dili ve sözlük dili. Profildeki satırların aynısı kullanılır.
class _LanguagePageView extends StatelessWidget {
  final bool dark;
  final Color textColor;
  final Color mutedColor;

  const _LanguagePageView({
    required this.dark,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    final arabic = LanguageService().uiLocale.languageCode == 'ar';
    return _PanelPage(
      color: _languagePageColor,
      icon: Icons.translate_rounded,
      hideIconIfTight: arabic,
      title: l10n.introLanguageTitle,
      text: l10n.introLanguageText,
      dark: dark,
      textColor: textColor,
      mutedColor: mutedColor,
      children: [
        LanguageTile(
          key: const Key('intro-app-language'),
          isDarkMode: dark,
          // Sözlük dili burada seçilmediyse yeni arayüz dilini izler
          onChanged: DictionaryLanguage.followUiLanguage,
        ),
        const SizedBox(height: 12),
        // Arapça arayüzde iki sözlük vardır; hangisi olduğu listeye saklanmadan sorulur
        if (arabic)
          _ArabicDictionaryChoice(dark: dark)
        else
          DictionaryLanguageTile(
            key: const Key('intro-dictionary-language'),
            isDarkMode: dark,
          ),
      ],
    );
  }
}

/// Arapça arayüzde ilk sayfadaki soru: Arapça–İngilizce (seçili gelir) mi, Arapça–Arapça mı.
/// Diğer sözlük dilleri Profil'deki listede.
class _ArabicDictionaryChoice extends StatelessWidget {
  final bool dark;

  const _ArabicDictionaryChoice({required this.dark});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: DictionaryLanguage.current,
      builder: (context, current, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 10),
            child: Text(
              l10n.introDictionaryQuestion,
              style: _inter(size: 16, weight: FontWeight.w700, color: dark ? Colors.white : Colors.black),
            ),
          ),
          _option('en', l10n.arapcaTurkceSozluk, l10n.meaningsInEnglish, current),
          const SizedBox(height: 10),
          _option('ar', l10n.arabicArabicDictionary, l10n.explanationsInArabic, current),
        ],
      ),
    );
  }

  Widget _option(String code, String title, String hint, String current) {
    const accent = Color(0xFF007AFF);
    final selected = code == current;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: Key('intro-dictionary-$code'),
        // Seçili olana dokunmak da "kullanıcı seçti" sayılır
        onTap: () => DictionaryLanguage.change(code),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF2C2C2E) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : (dark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5EA)),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: _inter(size: 16, weight: FontWeight.w600, color: dark ? Colors.white : Colors.black),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hint,
                      style: _inter(
                        size: 13,
                        weight: FontWeight.w400,
                        color: dark ? const Color(0xFF8E8E93) : const Color(0xFF6D6D70),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected ? accent : const Color(0xFFC7C7CC),
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Son sayfa: isteğe bağlı kayıt / giriş. "Başla" ile hesapsız devam edilir.
class _AccountPageView extends StatelessWidget {
  final bool dark;
  final Color textColor;
  final Color mutedColor;
  final VoidCallback onSignUp;
  final VoidCallback onSignIn;

  const _AccountPageView({
    required this.dark,
    required this.textColor,
    required this.mutedColor,
    required this.onSignUp,
    required this.onSignIn,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return _PanelPage(
      color: _accountPageColor,
      icon: Icons.person_rounded,
      title: l10n.introAccountTitle,
      text: l10n.introAccountText,
      dark: dark,
      textColor: textColor,
      mutedColor: mutedColor,
      children: [
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            key: const Key('intro-sign-up'),
            onPressed: onSignUp,
            style: FilledButton.styleFrom(
              backgroundColor: _accountPageColor,
              foregroundColor: Colors.white,
              shape: shape,
            ),
            child: Text(
              l10n.kayitOl,
              style: _inter(size: 16, weight: FontWeight.w700, color: Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton(
            key: const Key('intro-sign-in'),
            onPressed: onSignIn,
            style: OutlinedButton.styleFrom(
              backgroundColor: dark ? const Color(0xFF2C2C2E) : Colors.white,
              foregroundColor: _accountPageColor,
              side: const BorderSide(color: _accountPageColor),
              shape: shape,
            ),
            child: Text(
              l10n.girisYap,
              style: _inter(size: 16, weight: FontWeight.w700, color: _accountPageColor),
            ),
          ),
        ),
      ],
    );
  }
}

/// Ekran görüntüsü yerine renkli panelde simge ve seçenekler gösteren sayfa; başlık ve
/// açıklama diğer sayfalardaki yerinde durur.
class _PanelPage extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String text;
  final bool dark;
  final Color textColor;
  final Color mutedColor;
  final List<Widget> children;

  /// Alçak ekranda simge gizlenir ki seçeneklerin hepsi kaydırmadan görünsün.
  final bool hideIconIfTight;

  const _PanelPage({
    required this.color,
    required this.icon,
    required this.title,
    required this.text,
    required this.dark,
    required this.textColor,
    required this.mutedColor,
    required this.children,
    this.hideIconIfTight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: ColoredBox(
                color: color.withValues(alpha: dark ? 0.18 : 0.1),
                child: LayoutBuilder(builder: (context, constraints) {
                  final tight = hideIconIfTight && constraints.maxHeight < 430;
                  return Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: 20, vertical: tight ? 10 : 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!tight) ...[
                            Container(
                              width: 76,
                              height: 76,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(icon, color: Colors.white, size: 38),
                            ),
                            const SizedBox(height: 28),
                          ],
                          ...children,
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Diğer sayfalarla aynı yükseklik: başlık kaydırırken zıplamaz
          SizedBox(
            height: 148,
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: _inter(
                      size: 23,
                      weight: FontWeight.w800,
                      color: textColor,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: _inter(
                      size: 14.5,
                      weight: FontWeight.w500,
                      color: mutedColor,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroPageView extends StatelessWidget {
  final _IntroPage page;
  final bool dark;
  final Color textColor;
  final Color mutedColor;

  const _IntroPageView({
    required this.page,
    required this.dark,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Expanded(
            child: _PhoneShowcase(page: page, dark: dark),
          ),
          const SizedBox(height: 16),
          // Sabit yükseklik: açıklama sayısı farklı olsa da başlık her
          // sayfada aynı yerde durur, kaydırırken zıplamaz.
          SizedBox(
            height: 148,
            // Büyük yazı tipi ayarında taşma hatası yerine kırpılır.
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          page.title,
                          textAlign: TextAlign.center,
                          style: _inter(
                            size: 23,
                            weight: FontWeight.w800,
                            color: textColor,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      if (page.isNew) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: page.color,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            l10n.yeni,
                            style: _inter(
                              size: 10.5,
                              weight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    page.text,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _inter(
                      size: 14.5,
                      weight: FontWeight.w500,
                      color: mutedColor,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Görseldeki numaraların açıklaması
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < page.callouts.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _NumberBadge(
                                number: i + 1,
                                color: page.color,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  page.callouts[i].label,
                                  style: _inter(
                                    size: 14,
                                    weight: FontWeight.w600,
                                    color: textColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NumberBadge extends StatelessWidget {
  final int number;
  final Color color;
  final double size;

  const _NumberBadge({
    required this.number,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.6),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
      ),
      child: Text(
        '$number',
        style: _inter(
          size: size * 0.55,
          weight: FontWeight.w800,
          color: Colors.white,
          height: 1,
        ),
      ),
    );
  }
}

/// Renkli panel içinde telefon çerçevesi; görüntünün tamamı görünür, anlatılan
/// alanlar vurgulanır ve numaralanır.
class _PhoneShowcase extends StatelessWidget {
  /// Ekran görüntülerinin piksel ölçüsü (görsel dosyası bunun 2/3'ü).
  static const _shotWidth = 1080.0;
  static const _shotHeight = 2035.0;
  static const _shotTop = 105.0;

  final _IntroPage page;
  final bool dark;

  const _PhoneShowcase({required this.page, required this.dark});

  @override
  Widget build(BuildContext context) {
    final bezel = dark ? const Color(0xFF48484A) : const Color(0xFF1C1C1E);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: ColoredBox(
        color: page.color.withValues(alpha: dark ? 0.18 : 0.1),
        child: LayoutBuilder(
          builder: (context, box) {
            const pad = 16.0;
            const bezelWidth = 5.0;
            final imageWidth = math.min(
              box.maxWidth * 0.86 - bezelWidth * 2,
              (box.maxHeight - pad * 2 - bezelWidth * 2) *
                  _shotWidth /
                  _shotHeight,
            );
            final scale = imageWidth / _shotWidth;
            final imageHeight = _shotHeight * scale;
            final rects = [
              for (final c in page.callouts)
                Rect.fromLTRB(
                  c.left * scale,
                  (c.top - _shotTop) * scale,
                  c.right * scale,
                  (c.bottom - _shotTop) * scale,
                ),
            ];

            return Center(
              child: Container(
                padding: const EdgeInsets.all(bezelWidth),
                decoration: BoxDecoration(
                  color: bezel,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 22,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(19),
                  child: SizedBox(
                    width: imageWidth,
                    height: imageHeight,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Image.asset(
                            page.image,
                            fit: BoxFit.fill,
                            filterQuality: FilterQuality.medium,
                            // Görsel eksikse çerçeve boş kalsın, ekran çökmesin.
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        // Sayfa açılınca işaretler yumuşakça belirir.
                        Positioned.fill(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 450),
                            curve: Curves.easeOut,
                            builder: (context, t, child) =>
                                Opacity(opacity: t, child: child),
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _SpotlightPainter(
                                      rects: rects,
                                      color: page.color,
                                    ),
                                  ),
                                ),
                                for (var i = 0; i < rects.length; i++)
                                  // Ekran görüntüsündeki yer: sağdan sola dilde de soldan ölçülür
                                  Positioned(
                                    left: (rects[i].left - 9).clamp(
                                      2.0,
                                      imageWidth - 22,
                                    ),
                                    top: (rects[i].top - 9).clamp(
                                      2.0,
                                      imageHeight - 22,
                                    ),
                                    child: _NumberBadge(
                                      number: i + 1,
                                      color: page.color,
                                      size: 20,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Vurgulanan alanların dışını hafifçe karartır, alanları renkli çerçeveyle
/// çizer.
class _SpotlightPainter extends CustomPainter {
  final List<Rect> rects;
  final Color color;

  const _SpotlightPainter({required this.rects, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final holes = [
      for (final r in rects)
        RRect.fromRectAndRadius(r, const Radius.circular(8)),
    ];
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    for (final h in holes) {
      dim.addRRect(h);
    }
    canvas.drawPath(dim, Paint()..color = const Color(0x52000000));

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final h in holes) {
      canvas.drawRRect(h, stroke);
    }
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.color != color || old.rects != rects;
}
