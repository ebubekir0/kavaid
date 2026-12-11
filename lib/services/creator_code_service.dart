import 'dart:convert';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kod girme sonucu.
enum CreatorCodeStatus {
  success,
  loginRequired,
  invalid,
  alreadyHasCode,
  notEligible,
  networkError,
}

class CreatorCodeResult {
  final CreatorCodeStatus status;

  /// Başarıda girilen kod; [CreatorCodeStatus.alreadyHasCode] durumunda hesaptaki kod.
  final String? code;
  const CreatorCodeResult(this.status, [this.code]);
}

/// Üretici (influencer) kodu: kullanıcı abonelik ekranında "Kodun var mı?" alanına
/// üreticinin kodunu (ör. SHEHAB) yazar. Kod hesaba kalıcı yazılır, aylık planda
/// 1 ay ücretsiz açılır; ödemeler RevenueCat üzerinden üreticiye sayılır.
///
/// Kodun üç kopyası tutulur:
/// - RevenueCat abone özelliği `creator_code`: komisyon hesabının asıl kaynağı
///   (webhook her ödemede bu özelliği kavaid.app'e gönderir).
/// - kavaid.app `claims` tablosu: sayım ve yedek eşleştirme.
/// - Firestore `users/{uid}.creatorCode` + cihazda SharedPreferences: başka cihazda
///   ve uygulama yeniden kurulunca kod kaybolmasın.
///
/// Eski promosyon kodları (PromoCodeService) aynı kod alanından girilir:
/// lib/widgets/code_entry_sheet.dart kod üretici kodu değilse onlara bakar.
/// Plan: docs/URETICI_KODU_PLANI.md
class CreatorCodeService extends ChangeNotifier {
  static final CreatorCodeService _instance = CreatorCodeService._internal();
  factory CreatorCodeService() => _instance;
  CreatorCodeService._internal();

  static const String apiBase = 'https://kavaid.app';
  static const String attributeKey = 'creator_code';
  static final RegExp _codeRe = RegExp(r'^[A-Z0-9]{3,20}$');

  String? _code;
  String? _codeUid;
  int? _trialDays;

  /// Doğrulanan kodların ücretsiz deneme süresi (kavaid.app'ten).
  final Map<String, int> _trialDaysByCode = {};

  /// Eski program: 1 ay (30 gün). Sunucu süre bildirmezse bu kabul edilir.
  static const int legacyTrialDays = 30;

  /// Oturumdaki hesabın kayıtlı kodu (yüklendiyse). Önce [load] çağrılmalı.
  String? get code {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid != null && uid == _codeUid ? _code : null;
  }

  bool get hasCode => code != null;

  /// Kodun verdiği ücretsiz deneme (gün). Eski üreticiler 30 (1 ay), yeni
  /// program 7. Bilinmiyorsa 30.
  int get trialDays => _trialDays ?? legacyTrialDays;

  /// Deneme bir aydan kısa mı? (Metinler "X gün ücretsiz" olur, Android'de
  /// `creator<N>d` etiketli Play teklifi kullanılır.)
  static bool isShortTrial(int days) => days < 28;

  static String _prefsKey(String uid) => 'creator_code_v1_$uid';
  static String _trialPrefsKey(String uid) => 'creator_trial_days_v1_$uid';

  /// Sunucu yanıtındaki `trial_days`; yoksa ya da anlamsızsa null.
  @visibleForTesting
  static int? parseTrialDays(Object? value) {
    final n = value is int ? value : (value is num ? value.toInt() : int.tryParse('$value'));
    return n != null && n >= 1 && n <= 366 ? n : null;
  }

  /// Kodun deneme süresini kavaid.app'ten okur (ağ yoksa null).
  Future<int?> _fetchTrialDays(String code) async {
    try {
      final res = await http
          .get(Uri.parse('$apiBase/api/creator/$code.json'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      if (body is! Map || body['valid'] != true) return null;
      return parseTrialDays(body['trial_days']) ?? legacyTrialDays;
    } catch (e) {
      debugPrint('[CreatorCode] Deneme süresi okunamadı: $e');
      return null;
    }
  }

  static String? normalize(String raw) {
    final c = raw.trim().replaceAll(RegExp(r'\s+'), '').toUpperCase();
    return _codeRe.hasMatch(c) ? c : null;
  }

  /// Hesabın kodunu cihazdan, yoksa Firestore'dan yükler. Kod varsa RevenueCat
  /// özelliğini de tazeler (giriş sonrası kimlik değişince yeni kimliğe yazılsın).
  Future<String?> load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    if (_codeUid == uid && _code != null) {
      _setAttribute(_code!);
      if (_trialDays == null) await _loadTrialDays(uid, _code!);
      return _code;
    }
    String? found;
    _trialDays = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      found = prefs.getString(_prefsKey(uid));
      if (found == null) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get()
            .timeout(const Duration(seconds: 5));
        final remote = doc.data()?['creatorCode'];
        if (remote is String && _codeRe.hasMatch(remote)) {
          found = remote;
          await prefs.setString(_prefsKey(uid), remote);
        }
      }
    } catch (e) {
      debugPrint('[CreatorCode] Yükleme hatası: $e');
    }
    _codeUid = uid;
    _code = found;
    if (found != null) {
      _setAttribute(found);
      await _loadTrialDays(uid, found);
      notifyListeners();
    }
    return found;
  }

  /// Deneme süresi: önce cihazdan, yoksa sunucudan (sonra cihaza yazılır).
  Future<void> _loadTrialDays(String uid, String code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = parseTrialDays(prefs.getInt(_trialPrefsKey(uid)));
      final days = stored ?? _trialDaysByCode[code] ?? await _fetchTrialDays(code);
      if (days == null) return; // ağ yok: bir sonraki yüklemede tekrar denenir
      if (stored == null) await prefs.setInt(_trialPrefsKey(uid), days);
      if (_codeUid == uid && _code == code && _trialDays != days) {
        _trialDays = days;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[CreatorCode] Deneme süresi yükleme hatası: $e');
    }
  }

  /// Kod bir üretici kodu mu? true / false; bağlantı yoksa null.
  /// Ortak kod alanı bununla üretici kodunu eski promosyon kodlarından ayırır.
  Future<bool?> isCreatorCode(String raw) async {
    final code = normalize(raw);
    if (code == null) return false;
    try {
      final res = await http
          .get(Uri.parse('$apiBase/api/creator/$code.json'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 404) return false;
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      final valid = body is Map && body['valid'] == true;
      if (valid) {
        _trialDaysByCode[code] = parseTrialDays(body['trial_days']) ?? legacyTrialDays;
      }
      return valid;
    } catch (e) {
      debugPrint('[CreatorCode] Doğrulama hatası: $e');
      return null;
    }
  }

  /// Kullanıcının yazdığı kodu doğrular ve hesaba yazar. [validated]: kod az önce
  /// [isCreatorCode] ile denetlendiyse sunucuya ikinci kez sorulmaz.
  Future<CreatorCodeResult> apply(String raw, {bool validated = false}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const CreatorCodeResult(CreatorCodeStatus.loginRequired);

    final existing = await load();
    if (existing != null) {
      return CreatorCodeResult(CreatorCodeStatus.alreadyHasCode, existing);
    }

    final code = normalize(raw);
    if (code == null) return const CreatorCodeResult(CreatorCodeStatus.invalid);

    if (await _hasSubscribedBefore()) {
      return const CreatorCodeResult(CreatorCodeStatus.notEligible);
    }

    // kavaid.app'te kod geçerli mi?
    if (!validated) {
      final valid = await isCreatorCode(code);
      if (valid == null) return const CreatorCodeResult(CreatorCodeStatus.networkError);
      if (!valid) return const CreatorCodeResult(CreatorCodeStatus.invalid);
    }

    // Sunucuya kaydet. Hesap daha önce başka bir kod girdiyse sunucu ilk kodu döner.
    var saved = code;
    try {
      final res = await http
          .post(
            Uri.parse('$apiBase/api/creator/claim'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'code': code, 'uid': uid, 'platform': _platform}),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final serverCode = body is Map ? body['code'] : null;
        if (serverCode is String && _codeRe.hasMatch(serverCode)) saved = serverCode;
      }
    } catch (e) {
      // Kayıt düşerse komisyon yine RevenueCat özelliğinden hesaplanır.
      debugPrint('[CreatorCode] Claim hatası: $e');
    }

    await _store(uid, saved);
    return saved == code
        ? CreatorCodeResult(CreatorCodeStatus.success, saved)
        : CreatorCodeResult(CreatorCodeStatus.alreadyHasCode, saved);
  }

  Future<void> _store(String uid, String code) async {
    _codeUid = uid;
    _code = code;
    _trialDays = _trialDaysByCode[code];
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey(uid), code);
      await prefs.remove(_trialPrefsKey(uid));
    } catch (_) {}
    await _loadTrialDays(uid, code);
    _setAttribute(code);
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(uid);
      final doc = await ref.get().timeout(const Duration(seconds: 5));
      if (doc.data()?['creatorCode'] == null) {
        await ref.set({
          'creatorCode': code,
          'creatorCodeAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('[CreatorCode] Firestore hatası: $e');
    }
  }

  void _setAttribute(String code) {
    Purchases.setAttributes({attributeKey: code}).catchError((Object e) {
      debugPrint('[CreatorCode] RevenueCat özelliği yazılamadı: $e');
    });
  }

  /// Ücretsiz ay yalnız yeni abonelere: hesap daha önce bir abonelik aldıysa kod uygulanmaz.
  /// (Apple ve Google da yeni abone şartı koyuyor; burada erken ve anlaşılır mesaj için.)
  Future<bool> _hasSubscribedBefore() async {
    try {
      final info = await Purchases.getCustomerInfo().timeout(const Duration(seconds: 6));
      bool isSub(String id) {
        final s = id.toLowerCase();
        return s.contains('monthly') ||
            s.contains('yearly') ||
            s.contains('annual') ||
            s.contains('subscription');
      }

      return info.allPurchasedProductIdentifiers.any(isSub) ||
          info.entitlements.all.values.any((e) => isSub(e.productIdentifier));
    } catch (e) {
      debugPrint('[CreatorCode] Abonelik geçmişi okunamadı: $e');
      return false; // Mağaza zaten uygunluğu denetler.
    }
  }

  static String? get _platform {
    if (kIsWeb) return null;
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return null;
  }

  /// iOS: Apple'ın teklif kodu sayfası, kod hazır yazılı.
  static Uri appleRedeemUri(String code) => Uri.parse(
      'https://apps.apple.com/redeem?ctx=offercodes&id=6749201928&code=${Uri.encodeComponent(code)}');
}
