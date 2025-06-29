import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CreditsService extends ChangeNotifier {
  static const String _creditsKey = 'user_credits';
  static const String _premiumKey = 'is_premium';
  static const String _premiumExpiryKey = 'premium_expiry';
  static const String _sessionIdKey = 'session_id';
  static const String _sessionWordsKey = 'session_opened_words';
  static const String _firstLaunchKey = 'first_launch';
  static const String _lastResetDateKey = 'last_reset_date';
  static const String _initialCreditsUsedKey = 'initial_credits_used';
  
  static const int _initialCredits = 50; // İlk açılışta 50 hak
  static const int _dailyCredits = 5; // Günlük 5 hak
  
  int _credits = 0;
  bool _isPremium = false;
  DateTime? _premiumExpiry;
  String _currentSessionId = '';
  Set<String> _sessionOpenedWords = {};
  DateTime? _lastResetDate;
  bool _initialCreditsUsed = false;
  
  // Singleton instance
  static final CreditsService _instance = CreditsService._internal();
  factory CreditsService() => _instance;
  CreditsService._internal();
  
  // Getter'lar
  int get credits => _credits;
  bool get isPremium => _isPremium && (_premiumExpiry?.isAfter(DateTime.now()) ?? false);
  DateTime? get premiumExpiry => _premiumExpiry;
  bool get isUsingDailySystem => _initialCreditsUsed;
  
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    
    // İlk açılış kontrolü
    final isFirstLaunch = prefs.getBool(_firstLaunchKey) ?? true;
    if (isFirstLaunch) {
      // İlk açılışta 50 hak ver
      await prefs.setInt(_creditsKey, _initialCredits);
      await prefs.setBool(_firstLaunchKey, false);
      await prefs.setBool(_initialCreditsUsedKey, false);
      _credits = _initialCredits;
      _initialCreditsUsed = false;
    } else {
      // Mevcut durumu yükle
      _credits = prefs.getInt(_creditsKey) ?? 0;
      _initialCreditsUsed = prefs.getBool(_initialCreditsUsedKey) ?? false;
      
      // Eğer ilk 50 hak bittiyse ve günlük sisteme geçilmişse
      if (_initialCreditsUsed) {
        // Son sıfırlama tarihini kontrol et
        final lastResetStr = prefs.getString(_lastResetDateKey);
        if (lastResetStr != null) {
          _lastResetDate = DateTime.parse(lastResetStr);
        }
        
        // Günlük sıfırlama kontrolü
        await _checkDailyReset(prefs);
      }
    }
    
    // Premium durumunu yükle
    _isPremium = prefs.getBool(_premiumKey) ?? false;
    
    final expiryMillis = prefs.getInt(_premiumExpiryKey);
    if (expiryMillis != null) {
      _premiumExpiry = DateTime.fromMillisecondsSinceEpoch(expiryMillis);
    }
    
    // Session yönetimi
    await _initializeSession(prefs);
    
    notifyListeners();
  }
  
  // Günlük sıfırlama kontrolü (sadece ilk 50 hak bittiyse çalışır)
  Future<void> _checkDailyReset(SharedPreferences prefs) async {
    if (!_initialCreditsUsed) return; // İlk 50 hak henüz bitmemişse günlük sıfırlama yapma
    
    final now = DateTime.now();
    final turkeyTime = now.toUtc().add(const Duration(hours: 3)); // Türkiye saati (UTC+3)
    final today = DateTime(turkeyTime.year, turkeyTime.month, turkeyTime.day);
    
    if (_lastResetDate == null || 
        _lastResetDate!.isBefore(today)) {
      // Yeni gün, kredileri günlük limite sıfırla
      _credits = _dailyCredits;
      _lastResetDate = today;
      
      await prefs.setInt(_creditsKey, _credits);
      await prefs.setString(_lastResetDateKey, today.toIso8601String());
      
      // Günlük kelime setini temizle
      _sessionOpenedWords.clear();
      await prefs.setStringList(_sessionWordsKey, []);
    }
  }
  
  Future<void> _initializeSession(SharedPreferences prefs) async {
    final savedSessionId = prefs.getString(_sessionIdKey) ?? '';
    final currentSessionId = DateTime.now().toIso8601String();
    
    // Yeni oturum oluştur
    if (savedSessionId != currentSessionId.substring(0, 10)) { // Gün bazlı oturum
      _currentSessionId = currentSessionId;
      _sessionOpenedWords.clear();
      await prefs.setString(_sessionIdKey, _currentSessionId);
      await prefs.setStringList(_sessionWordsKey, []);
    } else {
      _currentSessionId = savedSessionId;
      _sessionOpenedWords = (prefs.getStringList(_sessionWordsKey) ?? []).toSet();
    }
  }
  
  // Kelime açılımı kontrolü
  Future<bool> canOpenWord(String wordId) async {
    // Premium kullanıcılar sınırsız erişime sahip
    if (isPremium) return true;
    
    // Günlük sıfırlama kontrolü yap (sadece günlük sisteme geçilmişse)
    if (_initialCreditsUsed) {
      final prefs = await SharedPreferences.getInstance();
      await _checkDailyReset(prefs);
    }
    
    // Hak kontrolü
    if (_credits <= 0) return false;
    
    return true;
  }
  
  // Kelime açıldığında hak düşür
  Future<bool> consumeCredit(String wordId) async {
    // Premium kullanıcılar için hak düşürme
    if (isPremium) return true;
    
    // Bu oturumda daha önce açılmış mı?
    if (_sessionOpenedWords.contains(wordId)) {
      return true; // Hak düşürme, zaten açılmış
    }
    
    // Günlük sıfırlama kontrolü yap (sadece günlük sisteme geçilmişse)
    final prefs = await SharedPreferences.getInstance();
    if (_initialCreditsUsed) {
      await _checkDailyReset(prefs);
    }
    
    // Hak kontrolü
    if (_credits <= 0) return false;
    
    // Hak düşür ve kaydet
    _credits--;
    _sessionOpenedWords.add(wordId);
    
    // Eğer ilk 50 hak bittiyse, günlük sisteme geç
    if (!_initialCreditsUsed && _credits <= 0) {
      _initialCreditsUsed = true;
      await prefs.setBool(_initialCreditsUsedKey, true);
      // Yarın için son sıfırlama tarihini ayarla
      final now = DateTime.now();
      final turkeyTime = now.toUtc().add(const Duration(hours: 3));
      _lastResetDate = DateTime(turkeyTime.year, turkeyTime.month, turkeyTime.day);
      await prefs.setString(_lastResetDateKey, _lastResetDate!.toIso8601String());
    }
    
    await prefs.setInt(_creditsKey, _credits);
    await prefs.setStringList(_sessionWordsKey, _sessionOpenedWords.toList());
    
    notifyListeners();
    return true;
  }
  
  // Premium üyelik aktifleştir (30 gün)
  Future<void> activatePremiumMonthly() async {
    _isPremium = true;
    _premiumExpiry = DateTime.now().add(const Duration(days: 30)); // 1 ay
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_premiumKey, true);
    await prefs.setInt(_premiumExpiryKey, _premiumExpiry!.millisecondsSinceEpoch);
    
    notifyListeners();
  }
  
  // Premium durumu kontrol et
  Future<void> checkPremiumStatus() async {
    if (_premiumExpiry != null && _premiumExpiry!.isBefore(DateTime.now())) {
      _isPremium = false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_premiumKey, false);
      notifyListeners();
    }
  }
  
  // Test için: Kredileri belirli bir değere ayarla
  Future<void> setCredits(int amount) async {
    _credits = amount;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_creditsKey, _credits);
    
    // Eğer 0'a ayarlanıyorsa ve henüz günlük sisteme geçilmemişse, geç
    if (amount <= 0 && !_initialCreditsUsed) {
      _initialCreditsUsed = true;
      await prefs.setBool(_initialCreditsUsedKey, true);
      final now = DateTime.now();
      final turkeyTime = now.toUtc().add(const Duration(hours: 3));
      _lastResetDate = DateTime(turkeyTime.year, turkeyTime.month, turkeyTime.day);
      await prefs.setString(_lastResetDateKey, _lastResetDate!.toIso8601String());
    }
    
    notifyListeners();
  }
  
  // Test için: İlk 50 hak sistemine geri dön
  Future<void> resetToInitialCredits() async {
    _credits = _initialCredits;
    _initialCreditsUsed = false;
    _sessionOpenedWords.clear();
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_creditsKey, _credits);
    await prefs.setBool(_initialCreditsUsedKey, false);
    await prefs.setStringList(_sessionWordsKey, []);
    await prefs.remove(_lastResetDateKey);
    
    notifyListeners();
  }
  
  // Premium'u iptal et (test için)
  Future<void> cancelPremium() async {
    _isPremium = false;
    _premiumExpiry = null;
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_premiumKey, false);
    await prefs.remove(_premiumExpiryKey);
    
    notifyListeners();
  }
  
  // Tüm verileri sıfırla (test için)
  Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    _credits = _initialCredits;
    _isPremium = false;
    _premiumExpiry = null;
    _initialCreditsUsed = false;
    _sessionOpenedWords.clear();
    _lastResetDate = null;
    
    await prefs.setInt(_creditsKey, _initialCredits);
    await prefs.setBool(_firstLaunchKey, false);
    await prefs.setBool(_initialCreditsUsedKey, false);
    
    notifyListeners();
  }
} 