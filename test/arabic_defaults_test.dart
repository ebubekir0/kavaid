import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/models/dialect_language.dart';
import 'package:kavaid/services/gemini_service.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/services/translation_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Arapça arayüzde çeviri ekranı ve AI de Arapça–İngilizce açılır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async => LanguageService().changeLanguage('tr'));

  Future<TranslationNotifier> open(String ui, [Map<String, Object> saved = const {}]) async {
    SharedPreferences.setMockInitialValues(saved);
    await LanguageService().changeLanguage(ui);
    final notifier = TranslationNotifier();
    addTearDown(notifier.dispose);
    await pumpEventQueue();
    return notifier;
  }

  group('çeviri ekranının ilk dilleri', () {
    test('Arapça arayüz: İngilizceden Fushaya', () async {
      final t = await open('ar');
      expect(t.sourceLanguage.code, 'en');
      expect(t.targetLanguage.code, 'ar_standard');
    });

    test('kullanıcının seçimi korunur', () async {
      final first = await open('ar');
      first.toggleDirection();
      await pumpEventQueue();
      final prefs = await SharedPreferences.getInstance();
      final saved = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
      final again = await open('ar', saved);
      expect(again.sourceLanguage.code, 'ar_standard');
      expect(again.targetLanguage.code, 'en');
    });

    test('açıkken uygulama dili değişince çeviri de yeni dile geçer', () async {
      final t = await open('ar');
      await LanguageService().changeLanguage('bn');
      await pumpEventQueue();
      expect(t.sourceLanguage.code, 'bn');
      expect(t.targetLanguage.code, 'ar_syrian');
    });

    test('açıkken uygulama dili değişince kullanıcının seçimi korunur', () async {
      final t = await open('en');
      t.setLeftLanguage(DialectLanguage.supportedLanguages.firstWhere((l) => l.code == 'de'));
      await pumpEventQueue();
      await LanguageService().changeLanguage('fr');
      await pumpEventQueue();
      expect(t.sourceLanguage.code, 'de');
    });

    test('diğer arayüzler değişmedi', () async {
      for (final ui in ['tr', 'en', 'fr']) {
        final t = await open(ui);
        expect(t.sourceLanguage.code, ui);
        expect(t.targetLanguage.code, 'ar_syrian', reason: ui);
      }
    });
  });

  group('AI cevap dili', () {
    test('Türkçe arayüzde ek kural yok', () {
      expect(GeminiService.answerLanguageRule('tr', 'tr'), isEmpty);
    });

    test('Arapça arayüz: açıklama Arapça, karşılıklar sözlük dilinde', () {
      final rule = GeminiService.answerLanguageRule('ar', 'en');
      expect(rule, contains('Modern Standard Arabic'));
      expect(rule, contains('Arabic–English dictionary'));
      expect(rule, contains('give it in English'));
      expect(GeminiService.answerLanguageRule('ar', 'ur'), contains('give it in Urdu'));
    });

    test('diğer arayüzlerde cevap o dilde', () {
      expect(GeminiService.answerLanguageRule('en', 'en'), contains('the user speaks English'));
      expect(GeminiService.answerLanguageRule('fr', 'en'), contains('the user speaks French'));
    });
  });
}
