import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart' show Purchases;
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';
import '../services/creator_code_service.dart';
import '../services/purchase_manager.dart';
import '../services/learn_language.dart';
import '../widgets/code_entry_sheet.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:kavaid/services/language_service.dart';

class SubscriptionScreen extends StatefulWidget {
  /// Üretici kodu yeni uygulandı ve kullanıcı "1 ay ücretsiz başla"ya dokundu
  /// (ör. profildeki kod alanından): ekran açılınca ücretsiz ay satın alması başlar.
  final bool startFreeMonth;

  const SubscriptionScreen({super.key, this.startFreeMonth = false});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen>
    with WidgetsBindingObserver {
  bool _isLoading = false;
  String _selectedPlan = 'monthly';

  /// Kullanıcı planı kendisi seçti mi? Seçmediyse ve yıllıkta ücretsiz deneme
  /// varsa yıllık önceden seçili gelir.
  bool _userPickedPlan = false;

  /// iOS'ta Apple'ın kod sayfasına gidildi; uygulamaya dönünce satın alma tazelenir.
  bool _awaitingAppleRedeem = false;
  final CreatorCodeService _creator = CreatorCodeService();

  static const String _privacyPolicyUrl = 'https://kavaid.app/privacy';
  static const String _appleTermsUrl =
      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
  static const String _playTermsUrl = 'https://kavaid.app/terms';

  bool get _isApplePlatform =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.iOS;

  /// Kullanım koşulları linki platforma göre: iOS'ta Apple EULA,
  /// Android'de kendi koşullarımız (Apple'ın EULA'sı Android'de geçersiz).
  String get _termsOfUseUrl => _isApplePlatform ? _appleTermsUrl : _playTermsUrl;

  @override
  void initState() {
    super.initState();
    final pm = Provider.of<PurchaseManager>(context, listen: false);
    pm.addListener(_onPurchaseUpdate);
    pm.fetchProducts();
    WidgetsBinding.instance.addObserver(this);
    _creator.addListener(_onCreatorUpdate);
    _creator.load();
    if (widget.startFreeMonth) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startFreeMonthIfPossible());
    }
  }

  @override
  void dispose() {
    final pm = Provider.of<PurchaseManager>(context, listen: false);
    pm.removeListener(_onPurchaseUpdate);
    WidgetsBinding.instance.removeObserver(this);
    _creator.removeListener(_onCreatorUpdate);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingAppleRedeem) {
      _awaitingAppleRedeem = false;
      Provider.of<PurchaseManager>(context, listen: false).refreshAfterExternalPurchase();
    }
  }

  void _onCreatorUpdate() {
    if (!mounted) return;
    setState(() {
      if (_creator.hasCode) _selectedPlan = 'monthly';
    });
  }

  /// Üretici kodu aktif ve bu platformda ücretsiz ay verilebiliyor mu?
  /// iOS: Apple teklif koduyla her zaman. Android: Play'deki `creator` teklifi
  /// mağazadan geldiyse (gelmediyse normal fiyat gösterilir, yanıltıcı olmasın).
  bool _creatorFreeMonth(PurchaseManager pm) =>
      _creator.hasCode &&
      (_isApplePlatform || pm.creatorMonthlyOption(trialDays: _creator.trialDays) != null);

  /// Ortak kod penceresi (lib/widgets/code_entry_sheet.dart). Üretici kodu uygulanıp
  /// "1 ay ücretsiz başla" seçilirse satın alma hemen başlar.
  Future<void> _openCodeSheet() async {
    final outcome = await showCodeEntrySheet(context);
    if (!mounted) return;
    if (outcome == CodeEntryOutcome.creatorSubscribe) await _startFreeMonthIfPossible();
  }

  /// Aylık planı seçer; ücretsiz ay bu platformda gerçekten verilebiliyorsa satın
  /// almayı başlatır. Verilemiyorsa (ör. Play teklifi gelmedi) yalnız ekranı
  /// gösterir: kullanıcı ücretsiz sanıp normal fiyatla abone olmasın.
  Future<void> _startFreeMonthIfPossible() async {
    final pm = Provider.of<PurchaseManager>(context, listen: false);
    await _creator.load();
    if (pm.getPrice('monthly').isEmpty) await pm.fetchProducts();
    if (!mounted) return;
    setState(() {
      _selectedPlan = 'monthly';
      _userPickedPlan = true;
    });
    if (_creator.code != null && _creatorFreeMonth(pm) && !pm.isPremium) {
      await _handlePurchase();
    }
  }

  /// iOS: ücretsiz ay Apple'ın teklif kodu sayfasında kullanılır (kod hazır yazılı).
  Future<void> _redeemOnApple(String code) async {
    _awaitingAppleRedeem = true;
    await Provider.of<PurchaseManager>(context, listen: false).markExternalPurchasePending();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.kodAppleSayfasi), duration: const Duration(seconds: 3)),
    );
    final opened = await launchUrl(
      CreatorCodeService.appleRedeemUri(code),
      mode: LaunchMode.externalApplication,
    ).catchError((_) => false);
    if (!opened) {
      // Yedek: Apple'ın uygulama içi kod sayfası (kodu kullanıcı yazar; kod ekranda yazılı).
      try {
        await Purchases.presentCodeRedemptionSheet();
      } catch (e) {
        _awaitingAppleRedeem = false;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.baglantiAcilamadiE(e))),
          );
        }
      }
    }
  }

  void _onPurchaseUpdate() {
    if (!mounted) return;
    final pm = Provider.of<PurchaseManager>(context, listen: false);
    if (pm.isPremium) {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.premiumUyelikAktif),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.baglantiAcilamadiE(e))),
        );
      }
    }
  }

  /// Premium hesaba bağlıdır: giriş yapılmadan satın alma ve geri yükleme
  /// yapılmaz, altta uyarı çıkar.
  bool _requireSignIn() {
    if (AuthService().isSignedIn) return true;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            l10n.premiumSatinAlmakIcinLutfen,
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.black87,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 3),
        ),
      );
    return false;
  }

  Future<void> _handlePurchase() async {
    if (!_requireSignIn()) return;
    final pm = Provider.of<PurchaseManager>(context, listen: false);

    setState(() => _isLoading = true);
    try {
      if (pm.getPrice('monthly').isEmpty && pm.getPrice('yearly').isEmpty) {
        await pm.fetchProducts();
      }
      final creatorCode = _creator.code;
      if (_selectedPlan == 'monthly' && creatorCode != null && _creatorFreeMonth(pm)) {
        // Üretici kodu: aylık planda 1 ay ücretsiz.
        if (_isApplePlatform) {
          await _redeemOnApple(creatorCode);
        } else {
          await pm.buyMonthlyWithCreatorOffer();
        }
      } else if (_selectedPlan == 'monthly') {
        await pm.buyPremiumMonthly();
      } else {
        await pm.buyPremiumYearly();
      }

      // Hata kontrolü
      if (pm.lastError.isNotEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(pm.lastError),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: l10n.tekrarDene,
                textColor: Colors.white,
                onPressed: () {
                  pm.fetchProducts();
                },
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.hataE(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pm = Provider.of<PurchaseManager>(context);
    const gradientStart = Color(0xFF0D47A1);
    const gradientEnd = Color(0xFF1976D2);

    final rawMonthly = pm.getPrice('monthly');
    final rawYearly = pm.getPrice('yearly');
    final rawYearlyMonthly = pm.getMonthlyCostForYearly();

    // Fiyat yalnızca mağazadan gelir. Gelmezse sabit (ve zamanla eskiyen)
    // bir fiyat göstermek yerine boş bırakılır; yanlış fiyat gösterimi
    // mağaza incelemesinde red sebebi ve kullanıcıyı yanıltır.
    const unknownPrice = '—';
    final monthlyPrice = rawMonthly.isNotEmpty ? rawMonthly : (pm.isFetchingProducts ? '...' : unknownPrice);
    final yearlyPrice = rawYearly.isNotEmpty ? rawYearly : (pm.isFetchingProducts ? '...' : unknownPrice);
    final yearlyMonthlyCost = rawYearlyMonthly.isNotEmpty
        ? rawYearlyMonthly
        : (pm.isFetchingProducts ? '...' : '');

    final yearlyDiscount = pm.yearlyDiscountPercent();

    // Yıllık planda mağaza deneme teklifi (Play `yearly-free-7d`, Apple tanıtım
    // teklifi). Yalnız kullanıcı uygunsa gelir; değilse ekranda "ücretsiz" yazmaz.
    final yearlyTrialDays = pm.isPremium ? null : pm.yearlyTrialDays();
    if (!_userPickedPlan && _creator.code == null && yearlyTrialDays != null) {
      _selectedPlan = 'yearly';
    }
    final yearlyTrialSelected = yearlyTrialDays != null && _selectedPlan == 'yearly';

    final buttonPriceText = _selectedPlan == 'monthly'
        ? (rawMonthly.isNotEmpty ? " ($rawMonthly)" : "")
        : (rawYearly.isNotEmpty ? " ($rawYearly)" : "");

    // Üretici kodu: aylık planda ücretsiz deneme (eski program 1 ay, yeni 7 gün).
    final creatorCode = _creator.code;
    final freeMonth = _creatorFreeMonth(pm);
    final freeMonthSelected = freeMonth && _selectedPlan == 'monthly';
    final trialDays = _creator.trialDays;
    final shortTrial = CreatorCodeService.isShortTrial(trialDays);
    final freeBadge = shortTrial ? l10n.gunUcretsizP1(trialDays) : l10n.birAyUcretsiz;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [gradientStart, gradientEnd],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  // ÜST BAR: Çarpı Butonu
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 28),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        ),
                        const Spacer(),
                      ],
                    ),
                  ),

                  // ANA İÇERİK - SCROLLABLE (iPad ve her ekran boyutuna uygun)
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                      child: Column(
                        children: [
                          // 1. HEADER
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.workspace_premium_rounded, size: 36, color: Colors.white),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l10n.kavaidPremium,
                            style: GoogleFonts.outfit(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildBullet(l10n.aiAsistanASinirsizErisim, highlight: true),
                          const SizedBox(height: 8),
                          _buildBullet(l10n.ceviriyeSinirsizErisim),
                          const SizedBox(height: 8),
                          _buildBullet(l10n.m5500Fiilin24Siga),
                          const SizedBox(height: 8),
                          if (LearnLanguage.isEnabled) _buildBullet(l10n.ogrenKismindakiTumMateryallereErisim),
                          const SizedBox(height: 8),
                          if (LanguageService().isTurkishUi) _buildBullet(l10n.kuranSozluguneSinirsizErisim),
                          const SizedBox(height: 8),
                          _buildBullet(l10n.sinirsizKelimeKartiVeListe),
                          const SizedBox(height: 8),
                          _buildBullet(l10n.reklamsizDeneyim),

                          const SizedBox(height: 24),

                          // Kod alanı: "Kod gir" düğmesi ya da aktif kod satırı.
                          // Zaten Premium olan hesapta gösterilmez.
                          if (!pm.isPremium) ...[
                            _buildCodeArea(creatorCode, freeMonth ? freeBadge : null),
                            const SizedBox(height: 14),
                          ],

                          // 2. PLANLAR (Aylık ve Yıllık)
                          _buildPlanTile(
                            id: 'monthly',
                            title: l10n.aylikAbonelik,
                            subtitleText: freeMonth
                                ? (shortTrial
                                    ? l10n.gunUcretsizSonraP1(trialDays, monthlyPrice)
                                    : l10n.birAyUcretsizSonraP1(monthlyPrice))
                                : l10n.m1AyBoyuncaSinirsizErisim,
                            price: monthlyPrice,
                            badges: [if (freeMonth) freeBadge],
                          ),
                          const SizedBox(height: 12),
                          _buildPlanTile(
                            id: 'yearly',
                            title: l10n.yillikAbonelik,
                            subtitleText: yearlyTrialDays != null
                                ? l10n.gunUcretsizSonraYillikP1(yearlyTrialDays, yearlyPrice)
                                : yearlyMonthlyCost.isEmpty
                                    ? l10n.m1YilBoyuncaSinirsizErisim
                                    : l10n.m1YilBoyuncaSinirsizErisim2(yearlyMonthlyCost),
                            price: yearlyPrice,
                            // Mağaza fiyatlarından hesaplanır; fiyat değişince
                            // rozet kendiliğinden doğru kalır.
                            badges: [
                              if (yearlyTrialDays != null) l10n.gunUcretsizP1(yearlyTrialDays),
                              if (yearlyDiscount != null) l10n.yearlydiscountIndirim(yearlyDiscount),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // 3. SATIN ALMA BUTONU
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _handlePurchase,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: gradientStart,
                                disabledBackgroundColor: Colors.white70,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                elevation: 0,
                              ),
                              child: _isLoading
                                  ? SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(color: gradientStart, strokeWidth: 2.5),
                                    )
                                  : Text(
                                      freeMonthSelected
                                          ? (shortTrial
                                              ? l10n.gunUcretsizBaslaP1(trialDays)
                                              : l10n.birAyUcretsizBasla)
                                          : yearlyTrialSelected
                                              ? l10n.gunUcretsizBaslaP1(yearlyTrialDays)
                                          : _selectedPlan == 'monthly'
                                              ? l10n.aylikAboneOlButtonpricetext(buttonPriceText)
                                              : l10n.yillikAboneOlButtonpricetext(buttonPriceText),
                                      style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.bold),
                                    ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 4. ABONELİK AÇIKLAMASI
                          // Platform metni AYRI: Android'de Apple ID / App Store
                          // yazısı çıkması yanlış bilgi ve Google Play politikası
                          // ihlaliydi.
                          if (freeMonthSelected) ...[
                            Text(
                              shortTrial
                                  ? l10n.gunUcretsizYenilemeP1(trialDays, monthlyPrice)
                                  : l10n.ucretsizAyYenilemeP1(monthlyPrice),
                              textAlign: TextAlign.center,
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (yearlyTrialSelected) ...[
                            Text(
                              l10n.gunUcretsizYenilemeYillikP1(yearlyTrialDays, yearlyPrice),
                              textAlign: TextAlign.center,
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Text(
                            _isApplePlatform
                                ? l10n.odemeAppleIdHesabinizdanTahsil
                                : l10n.odemeGooglePlayUzerindenTahsil,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.75),
                              height: 1.35,
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 5. SATIN ALMALARI GERİ YÜKLE & YASAL LİNKLER (EULA & Gizlilik Politikası)
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              GestureDetector(
                                onTap: () async {
                                  if (!_requireSignIn()) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(l10n.satinAlmalarKontrolEdiliyor),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                  await Provider.of<PurchaseManager>(context, listen: false).restorePurchases();
                                },
                                child: Text(
                                  l10n.satinAlmalariGeriYukle,
                                  style: GoogleFonts.outfit(
                                    fontSize: 12,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                    decorationColor: Colors.white,
                                  ),
                                ),
                              ),
                              Text("•", style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12)),
                              GestureDetector(
                                onTap: () => _openUrl(_termsOfUseUrl),
                                child: Text(
                                  l10n.kullanimKosullariEula,
                                  style: GoogleFonts.outfit(
                                    fontSize: 12,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                    decorationColor: Colors.white,
                                  ),
                                ),
                              ),
                              Text("•", style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12)),
                              GestureDetector(
                                onTap: () => _openUrl(_privacyPolicyUrl),
                                child: Text(
                                  l10n.gizlilikPolitikasi,
                                  style: GoogleFonts.outfit(
                                    fontSize: 12,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                    decorationColor: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 16),
                        ],
                      ),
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

  /// Premium ekranındaki kod alanı. Kod yoksa planların üstünde çerçeveli "Kod gir"
  /// düğmesi, varsa yeşil "kod aktif" satırı.
  Widget _buildCodeArea(String? creatorCode, String? freeBadge) {
    if (creatorCode != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF4CAF50).withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF81C784).withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                freeBadge != null
                    ? '${l10n.kodAktifP1(creatorCode)} · $freeBadge'
                    : l10n.kodAktifP1(creatorCode),
                style: GoogleFonts.outfit(fontSize: 14.5, color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }
    return Center(
      child: OutlinedButton.icon(
        key: const ValueKey('subscription-code-tile'),
        onPressed: _isLoading ? null : _openCodeSheet,
        icon: const Icon(Icons.card_giftcard_rounded, size: 18),
        label: Text(
          l10n.kodunVarMi,
          style: GoogleFonts.outfit(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
    );
  }

  Widget _buildBullet(String text, {bool highlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          highlight ? Icons.auto_awesome_rounded : Icons.check_circle_outline,
          color: highlight ? const Color(0xFFFFD60A) : Colors.white70,
          size: 18,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: highlight ? 14.5 : 13.5,
              color: Colors.white.withValues(alpha: 0.95),
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlanTile({
    required String id,
    required String title,
    required String subtitleText,
    required String price,
    List<String> badges = const [],
  }) {
    final isSelected = _selectedPlan == id;

    return GestureDetector(
      onTap: () => setState(() {
        _selectedPlan = id;
        _userPickedPlan = true;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? Colors.white : Colors.white24,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: isSelected ? const Color(0xFF1976D2) : Colors.white54,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? const Color(0xFF0D47A1) : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleText,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: isSelected ? const Color(0xFF1976D2) : Colors.white70,
                      fontFamily: 'sans-serif',
                    ),
                  ),
                ],
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final badge in badges)
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4CAF50),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge,
                      style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                Text(
                  price,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? const Color(0xFF1976D2) : Colors.white,
                    fontFamily: 'sans-serif',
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

