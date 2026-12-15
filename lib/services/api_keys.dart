import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Gemini API anahtarının tek kaynağı: Firebase Remote Config `gemini_api`.
///
/// Uygulamadaki bütün yapay zekâ özellikleri (AI öğretmen, AI sohbet,
/// lehçe çevirisi) anahtarı buradan alır. Anahtar kodda veya derlemede yoktur.
/// Değiştirmek için: Firebase Console → Remote Config → `gemini_api` →
/// değeri değiştir → Yayınla. Açık uygulamalar yeni değeri kendiliğinden alır
/// (GlobalConfigService değişiklikleri dinler).
///
/// Not: Remote Config değerleri gizli değildir; uygulamayı indiren biri
/// okuyabilir. Asıl güvenli yol anahtarı sunucuda (Cloud Function) tutmaktır.
class ApiKeys {
  ApiKeys._();

  static const String _param = 'gemini_api';

  static Future<String> gemini() async {
    try {
      final rc = FirebaseRemoteConfig.instance;
      var value = rc.getString(_param).trim();
      if (value.isEmpty) {
        // Açılışta GlobalConfigService henüz çekmemiş olabilir.
        await rc.fetchAndActivate().timeout(const Duration(seconds: 8));
        value = rc.getString(_param).trim();
      }
      return value;
    } catch (e) {
      debugPrint('[ApiKeys] Remote Config okunamadı: $e');
      return '';
    }
  }
}
