import 'package:kavaid/utils/app_theme.dart';
import 'package:flutter/material.dart';
import '../utils/dictionary_mode_notifier.dart';
import '../models/word_model.dart';
import '../services/credits_service.dart';
import '../utils/performance_utils.dart';
import '../services/tts_service.dart';
import '../services/turkce_analytics_service.dart';
import '../services/language_service.dart';
import '../services/auth_service.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show SynchronousFuture, ValueListenable;
import '../models/custom_word.dart';
import '../services/emsile_database_service.dart';
import 'ai_chat_sheet.dart';
import 'save_button.dart';
import 'search_result_card_parts.dart';
import '../services/arabic_definitions.dart';
import '../services/word_share_service.dart';
import 'package:kavaid/l10n/l10n.dart';
import '../features/sticker/sticker_sheet.dart';

// Global expanded card controller sınıfı ve ilgili mantık kaldırıldı.
// Artık bir kart açıldığında diğeri kapanmayacak.

class SearchResultCard extends StatefulWidget {
  final WordModel word;
  final VoidCallback onTap;
  final VoidCallback? onExpand;

  /// Detay açıldı (dokununca ya da açık başlayınca) ya da kapandı.
  final ValueChanged<bool>? onOpenChanged;
  // Optional controls for consumers
  final bool showExpandButton;
  final bool enableExpand; // controls tap-to-expand behavior
  final String? searchQuery; // Arama kelimesi vurgulamak için
  final bool showAddButton;
  final bool showRemoveButton;
  final VoidCallback? onRemove;
  final bool showAiTeacherButton;
  final bool initiallyExpanded;

  /// Kartın hemen altına, kartla birlikte gelen parça (karta dokunma ipucu).
  final Widget? below;

  /// Değeri bu kelimeyken paylaş simgesi halkayla belirtilir (paylaşma tanıtımı).
  final ValueListenable<WordModel?>? shareHighlight;

  const SearchResultCard({
    super.key,
    required this.word,
    required this.onTap,
    this.onExpand,
    this.onOpenChanged,
    this.showExpandButton = true,
    this.enableExpand = true,
    this.searchQuery, // Arama kelimesi parametresi
    this.showAddButton = true,
    this.showRemoveButton = false,
    this.onRemove,
    this.showAiTeacherButton = true,
    this.initiallyExpanded = false,
    this.below,
    this.shareHighlight,
  });

  @override
  State<SearchResultCard> createState() => _SearchResultCardState();
}

class _SearchResultCardState extends State<SearchResultCard>
    with SingleTickerProviderStateMixin {
  static const bool _aiTeacherFeatureEnabled = true;

  // PERFORMANCE: Single ticker
  final CreditsService _creditsService = CreditsService();
  final TTSService _ttsService = TTSService();
  bool _isExpanded = false;
  // Kapanma animasyonu sürüyor: üst satır kapalı hâline baştan geçer ve
  // detayla aynı anda küçülür (eskiden fazla yazı animasyonun sonunda
  // birden kayboluyordu).
  bool _isCollapsing = false;
  bool get _headerExpanded => _isExpanded && !_isCollapsing;
  bool _hasEverExpanded = false; // İlk defa açılma durumu için
  bool _isSharing = false; // Paylaşım penceresi açılırken ikinci dokunuşu yok say

  // PERFORMANCE: Animasyon controller'ı lazy-loading ile optimize et
  AnimationController? _animationController;
  Animation<double>? _expandAnimation;
  Future<Map<String, dynamic>?>? _emsileLookupFuture;
  String? _emsileLookupMazi;

  // Aynı fiil için sorgu bir kez yapılır; tekrar açılışta sonuç anında gelir.
  static final Map<String, Map<String, dynamic>?> _emsileCache = {};

  // AI asistanı: kelime kartından bağımsız. Önceden kaydet/çıkar butonlarına
  // bağlıydı, bu yüzden kitap metinleri ve özel kelime listelerinde hiç
  // görünmüyordu.
  bool get _shouldShowAiTeacherButton =>
      _aiTeacherFeatureEnabled && widget.showAiTeacherButton;

  @override
  void initState() {
    super.initState();
    ArabicDefinitions.instance.loaded.addListener(_onArabicLoaded);
    if (widget.initiallyExpanded) {
      _ensureEmsileLookup();
      _initializeAnimation();
      _animationController!.value = 1;
      _isExpanded = _hasEverExpanded = true;
      widget.onOpenChanged?.call(true);
    }
  }

  void _onArabicLoaded() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant SearchResultCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.kelime != widget.word.kelime ||
        oldWidget.word.fiilCekimler != widget.word.fiilCekimler) {
      _emsileLookupMazi = null;
      _emsileLookupFuture = null;
    }
  }

  @override
  void dispose() {
    ArabicDefinitions.instance.loaded.removeListener(_onArabicLoaded);
    _animationController?.dispose();
    super.dispose();
  }

  // PERFORMANCE: Animasyon controller'ı lazy initialize et
  void _initializeAnimation() {
    if (_animationController == null) {
      _animationController = AnimationController(
        duration: const Duration(milliseconds: 150),
        vsync: this,
      );

      _expandAnimation = CurvedAnimation(
        parent: _animationController!,
        curve: Curves.easeOutCubic, // PERFORMANCE: Daha smooth curve
        reverseCurve: Curves.easeInCubic,
      );
    }
  }

  String? _maziFormForEmsile() {
    if (LanguageService().isEnglish) return null;
    if (widget.word.fiilCekimler?.isNotEmpty != true) return null;

    final fiilCekimler = widget.word.fiilCekimler!;
    final hasMazi =
        fiilCekimler.containsKey('maziForm') &&
        fiilCekimler['maziForm']?.toString().trim().isNotEmpty == true;
    final hasMuzari =
        fiilCekimler.containsKey('muzariForm') &&
        fiilCekimler['muzariForm']?.toString().trim().isNotEmpty == true;

    if (!hasMazi && !hasMuzari) return null;
    if (!hasMazi) return null;
    return fiilCekimler['maziForm'].toString().trim();
  }

  void _ensureEmsileLookup({bool force = false}) {
    final maziForm = _maziFormForEmsile();
    if (!force && _emsileLookupMazi == maziForm) return;
    _emsileLookupMazi = maziForm;
    final known = maziForm == null
        ? null
        : EmsileDatabaseService.instance.hasMazi(maziForm);
    if (maziForm == null) {
      _emsileLookupFuture = null;
    } else if (known != null) {
      // Bellekteki dizinden anında: veritabanı beklenmez.
      _emsileLookupFuture = SynchronousFuture(
        known ? const <String, dynamic>{'mazi': true} : null,
      );
    } else if (_emsileCache.containsKey(maziForm)) {
      _emsileLookupFuture = SynchronousFuture(_emsileCache[maziForm]);
    } else {
      _emsileLookupFuture = EmsileDatabaseService.instance
          .searchByMazi(maziForm)
          .then((r) {
            if (_emsileCache.length > 300) _emsileCache.clear();
            return _emsileCache[maziForm] = r;
          });
    }
  }

  void _toggleExpanded() {
    if (!mounted) return;

    // Klavyeyi kapat
    FocusScope.of(context).unfocus();

    // Arapça klavyeyi kapatmak için callback'i çağır
    widget.onExpand?.call();

    if (!_headerExpanded) {
      // Düğme kararı bellekteki dizinden anında verilir; kart beklemeden açılır.
      _ensureEmsileLookup();

      // PERFORMANCE: Animasyonu lazy initialize et ama anında başlat
      _initializeAnimation();

      // İlk defa açılıyorsa işaretle (kapanırken dokunulursa geri açılır)
      setState(() {
        _isExpanded = true;
        _isCollapsing = false;
        if (!_hasEverExpanded) {
          _hasEverExpanded = true;
        }
      });

      // Animasyonu anında başlat
      _animationController!.forward();
      widget.onOpenChanged?.call(true);

      // Arka plan işlemleri (analytics) kullanıcıyı bekletmeden yapılır
      Future.microtask(() {
        TurkceAnalyticsService.kelimeDetayiAcildi(widget.word.kelime);
      });
    } else {
      _collapseCard();
    }
  }

  void _collapseCard() {
    if (!mounted || _animationController == null) return;

    if (_headerExpanded) {
      setState(() => _isCollapsing = true);
      widget.onOpenChanged?.call(false);
      _animationController!.reverse().then((_) {
        if (mounted && _isCollapsing) {
          setState(() {
            _isExpanded = false;
            _isCollapsing = false;
          });
        }
      });
    }
  }

  Future<void> _speakArabic() async {
    // Analytics event gönder
    await TurkceAnalyticsService.kelimeTelaffuzEdildi(widget.word.kelime);

    // Harekeli kelime varsa onu kullan, yoksa normal kelimeyi kullan
    final textToSpeak = widget.word.harekeliKelime?.isNotEmpty == true
        ? widget.word.harekeliKelime!
        : widget.word.kelime;

    // Sessizce telaffuz et, hiç bildirim gösterme
    await _ttsService.speak(textToSpeak);
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    // PERFORMANCE: RepaintBoundary ve key optimizasyonu
    final card = RepaintBoundary(
      key: ValueKey('search_card_${widget.word.kelime}'),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Container(
          decoration: BoxDecoration(
            color: isDarkMode ? const Color(0xFF1C1C1E) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDarkMode
                  ? const Color(0xFF48484A)
                  : const Color(0xFFD0D0D0),
              width: 0.8,
            ),
            // PERFORMANCE: Shadow optimizasyonu
            boxShadow: (isDarkMode || !PerformanceUtils.enableShadows)
                ? null
                : [
                    BoxShadow(
                      color: const Color(0x0D000000), // Colors.black @ 0.05
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            mainAxisSize:
                MainAxisSize.min, // PERFORMANCE: Column boyutunu minimize et
            children: [
              // Ana kart içeriği
              _buildMainContent(isDarkMode),

              // PERFORMANCE: Genişleyebilir detay alanını optimize et
              if (_isExpanded && _expandAnimation != null)
                SizeTransition(
                  sizeFactor: _expandAnimation!,
                  child: _buildExpandedContent(isDarkMode),
                ),
            ],
          ),
        ),
      ),
    );

    final below = widget.below;
    if (below == null) return card;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [card, below],
    );
  }

  // PERFORMANCE: Ana içeriği ayrı widget'a al
  Widget _buildMainContent(bool isDarkMode) {
    return InkWell(
      onTap: widget.enableExpand ? _toggleExpanded : null,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        // Arapça madde açıkken ilk anlamla ikincisinin arası diğer anlamlarınkiyle aynı kalsın
        padding: EdgeInsets.fromLTRB(12, 12, 12, _headerExpanded && _arabicEntry != null ? 4 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Üst satır: kelime, yanında kök ve tür; kenarda butonlar
            // (Arapça ve Urduca arayüzde kelime sağda, butonlar solda)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: WordHeadline(
                    word: widget.word,
                    isDarkMode: isDarkMode,
                  ),
                ),
                _buildActionButtons(isDarkMode),
              ],
            ),

            // Arapça–Arapça: ilk anlam; açılınca yerinde kalır, altına örneği gelir
            if (_arabicEntry case final entry?) ...[
              const SizedBox(height: 6),
              _animatedHeader(
                ArabicQuickLine(
                  word: widget.word,
                  entry: entry,
                  isDarkMode: isDarkMode,
                  expanded: _headerExpanded,
                ),
              ),
            ]
            // Sözlük dilinde anlam ve harfi cerler (tam genişlikte)
            else if (widget.word.sadeAnlam?.isNotEmpty == true ||
                widget.word.harfiCerler.isNotEmpty) ...[
              const SizedBox(height: 6),
              _animatedHeader(
                MeaningText(
                  word: widget.word,
                  isDarkMode: isDarkMode,
                  expanded: _headerExpanded,
                  searchQuery: widget.searchQuery,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Üst satırdaki anlam açılıp kapanırken boyu detay alanıyla aynı sürede
  /// değişir (boyu değişmedikçe ek iş yapmaz).
  Widget _animatedHeader(Widget child) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 150),
      curve: _isCollapsing ? Curves.easeInCubic : Curves.easeOutCubic,
      alignment: AlignmentDirectional.topStart,
      child: child,
    );
  }

  /// Paylaş (kart açıkken, en solda), AI asistanı, genişlet, seslendir ve kaydet butonları.
  Widget _buildActionButtons(bool isDarkMode) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Paylaş yalnız açık kartta: paylaşılan görsel kartın açık hâlidir.
        AnimatedSize(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          child: _headerExpanded
              ? Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: _buildShareButton(isDarkMode),
                )
              : const SizedBox.shrink(),
        ),
        if (_shouldShowAiTeacherButton) ...[
          _buildAiTeacherButton(isDarkMode),
          const SizedBox(width: 4),
        ],
        if (widget.showExpandButton) _buildExpandButton(isDarkMode),
        _buildSpeakButton(isDarkMode),
        if (widget.showAddButton || widget.showRemoveButton)
          SaveButton(
            target: SaveTarget.fromWordModel(widget.word),
            isDarkMode: isDarkMode,
            onRemove: widget.showRemoveButton ? widget.onRemove : null,
            // Uzun listelerde ilk çizimi yavaşlatmamak için kayıt sorgusu
            // kelimeye göre hafifçe dağıtılır.
            checkDelay: Duration(
              milliseconds: 700 + (widget.word.kelime.hashCode & 0x7f),
            ),
          ),
      ],
    );
  }

  Widget _buildExpandButton(bool isDarkMode) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _toggleExpanded,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          child: AnimatedRotation(
            turns: _headerExpanded ? 0.5 : 0,
            duration: const Duration(milliseconds: 200),
            child: Icon(
              Icons.keyboard_arrow_down,
              color: isDarkMode
                  ? const Color(0xFF8E8E93)
                  : const Color(0xFF6D6D70),
              size: 22,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpeakButton(bool isDarkMode) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _speakArabic,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          child: Icon(
            Icons.volume_up,
            color: isDarkMode
                ? const Color(0xFF8E8E93)
                : const Color(0xFF6D6D70),
            size: 20,
          ),
        ),
      ),
    );
  }

  /// Header'daki AI asistanı düğmesi: ikonların en solunda, yumuşak mavi
  /// yuvarlatılmış kare zeminde sade bir simge.
  Widget _buildAiTeacherButton(bool isDarkMode) {
    return Tooltip(
      message: l10n.aiAsistan,
      child: Material(
        color: AppTheme.accent.withValues(alpha: isDarkMode ? 0.18 : 0.09),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: const ValueKey('ai-button'),
          onTap: _showAiChatSheet,
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            width: 32,
            height: 28,
            child: Icon(
              Icons.auto_awesome_rounded,
              color: AppTheme.accent,
              size: 16,
            ),
          ),
        ),
      ),
    );
  }

  /// Kelimeye bağlı AI sohbeti açar.
  void _showAiChatSheet({String? openingMessage}) {
    // AI asistanı için giriş şart: sohbet açılmadan alttan uyarı çıkar.
    if (!AuthService().isSignedIn) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              l10n.aiAsistaniKullanmakIcinLutfen,
              style: TextStyle(color: Colors.white),
            ),
            backgroundColor: Colors.black87,
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }
    FocusScope.of(context).unfocus();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AiChatSheet(
        word: widget.word,
        isDarkMode: Theme.of(context).brightness == Brightness.dark,
        openingMessage: openingMessage,
      ),
    );
  }

  /// Arapça–Arapça sözlükte kelimenin Arapça maddesi; başka dilde ya da maddesi yoksa null.
  Map<String, dynamic>? get _arabicEntry => ArabicDefinitions.instance.of(widget.word);

  Widget _buildExpandedContent(bool isDarkMode) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Arapça madde: diğer anlamlar ve harf-i cerler; çoğul ve çekim kutuları altında
          if (_arabicEntry case final entry?) ...[
            ArabicDefinitionView(word: widget.word, entry: entry, isDarkMode: isDarkMode),
            const SizedBox(height: 12),
          ] else ...[
            Container(
              height: 1.0,
              color: isDarkMode
                  ? const Color(0xFF48484A)
                  : const Color(0xFFD1D1D6),
            ),
            const SizedBox(height: 8),
          ],

          // Kök ana kartta kelimenin yanında; çoğul alt kartta
          PluralBox(word: widget.word, isDarkMode: isDarkMode),

          // Fiil çekimleri (yan yana, sadece varsa göster)
          ConjugationRow(word: widget.word, isDarkMode: isDarkMode),

          // Emsile (fiil çekimleri tablosu) butonu
          _buildEmsileButton(isDarkMode),

          // Örnek cümleler ve sözlük dilindeki çevirileri (Arapça maddede anlamların altında)
          if (_arabicEntry == null)
            ExampleSentences(
              word: widget.word,
              isDarkMode: isDarkMode,
              onSpeak: _ttsService.speak,
              onMore: _shouldShowAiTeacherButton
                  ? () => _showAiChatSheet(openingMessage: l10n.buKelimeyleSeviyemeUygun5)
                  : null,
            ),

          // Alt satır: çıkartma ve AI asistanı (paylaş düğmesi başlıkta, AI'ın solunda)
          if (StickerSheet.isSupported || _shouldShowAiTeacherButton)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                spacing: 8,
                children: [
                  if (StickerSheet.isSupported)
                    Expanded(
                      child: CardActionButton(
                        key: const ValueKey('sticker-button'),
                        label: l10n.cikartmaYap,
                        icon: Icons.emoji_emotions_outlined,
                        isDarkMode: isDarkMode,
                        onTap: () => StickerSheet.show(context, widget.word),
                      ),
                    ),
                  if (_shouldShowAiTeacherButton)
                    Expanded(
                      child: CardActionButton(
                        label: l10n.aiAsistanASor2,
                        icon: Icons.auto_awesome_rounded,
                        isDarkMode: isDarkMode,
                        onTap: () => _showAiChatSheet(),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Başlıktaki paylaş düğmesi: AI düğmesinin solunda, zeminsiz sade simge.
  /// Kartın açık hâlini görsel olarak paylaşır (WordShareService). Builder,
  /// paylaşım penceresinin iPad'de bu düğmeye bağlanması için.
  Widget _buildShareButton(bool isDarkMode) {
    return Builder(
      builder: (buttonContext) => Tooltip(
        message: l10n.paylas,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('share-button'),
            onTap: () => _shareWord(buttonContext),
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 30,
              height: 28,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (widget.shareHighlight case final highlight?)
                    Positioned(
                      left: -3,
                      right: -3,
                      top: -4,
                      bottom: -4,
                      child: ValueListenableBuilder<WordModel?>(
                        valueListenable: highlight,
                        builder: (_, word, ring) => AnimatedOpacity(
                          opacity: identical(word, widget.word) ? 1 : 0,
                          duration: const Duration(milliseconds: 250),
                          child: ring,
                        ),
                        child: DecoratedBox(
                          key: const ValueKey('share-highlight'),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTheme.accent.withValues(alpha: 0.14),
                            border: Border.all(color: AppTheme.accent, width: 1.6),
                          ),
                        ),
                      ),
                    ),
                  Icon(
                    Icons.share_rounded,
                    size: 19,
                    color: isDarkMode
                        ? AppTheme.accentLight
                        : AppTheme.accent,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _shareWord(BuildContext buttonContext) async {
    if (_isSharing) return;
    _isSharing = true;
    try {
      await WordShareService.share(buttonContext, widget.word);
    } catch (e) {
      debugPrint('❌ [SearchResultCard] Paylaşım hatası: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(l10n.paylasimSirasindaBirHataOlustu)),
          );
      }
    } finally {
      _isSharing = false;
    }
  }

  Widget _buildEmsileButton(bool isDarkMode) {
    _ensureEmsileLookup();
    final cachedMaziForm = _emsileLookupMazi;
    final cachedLookupFuture = _emsileLookupFuture;
    if (cachedMaziForm == null || cachedLookupFuture == null) {
      return const SizedBox.shrink();
    }
    // Sadece fiil çekimi olan kelimelerde göster. İngilizcede gizle
    if (LanguageService().isEnglish) return const SizedBox.shrink();
    if (widget.word.fiilCekimler?.isNotEmpty != true) {
      return const SizedBox.shrink();
    }

    // En az mazi veya müzari form olmalı
    final hasMazi =
        widget.word.fiilCekimler!.containsKey('maziForm') &&
        widget.word.fiilCekimler!['maziForm']?.toString().trim().isNotEmpty ==
            true;
    final hasMuzari =
        widget.word.fiilCekimler!.containsKey('muzariForm') &&
        widget.word.fiilCekimler!['muzariForm']?.toString().trim().isNotEmpty ==
            true;

    if (!hasMazi && !hasMuzari) return const SizedBox.shrink();

    final maziForm = hasMazi
        ? widget.word.fiilCekimler!['maziForm'].toString().trim()
        : '';

    return FutureBuilder<Map<String, dynamic>?>(
      future: cachedLookupFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data == null) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: CardActionButton(
            label: l10n.tumFiilCekimleri,
            isDarkMode: isDarkMode,
            onTap: () {
              emsileSearchNotifier.value =
                  "$maziForm|${DateTime.now().millisecondsSinceEpoch}";
              dictionaryModeNotifier.value = DictionaryMode.emsile;
            },
          ),
        );
      },
    );
  }

}
