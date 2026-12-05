import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/services/dictionary_language.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/widgets/language_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Uygulama (arayüz) dili ile sözlük (anlam) dili birbirinden bağımsızdır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    await LanguageService().changeLanguage('tr');
    DictionaryLanguage.current.value = 'tr';
  });

  test('ilk açılışta varsayılan sözlük dili kaydedilir, arayüz dili değişince değişmez', () async {
    SharedPreferences.setMockInitialValues({});
    await LanguageService().changeLanguage('en');
    await DictionaryLanguage.load();
    expect(DictionaryLanguage.current.value, 'en');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(EmbeddedWords.meaningLangKey), 'en');
    // Kullanıcı seçmiş sayılmaz (tanıtım ekranında arayüz dilini izleyebilsin)
    expect(await EmbeddedWords.isExplicit(), isFalse);

    await LanguageService().changeLanguage('id');
    expect(await EmbeddedWords.meaningLang(), 'en');
  });

  testWidgets('profilde uygulama dili değişince seçilen sözlük dili korunur', (tester) async {
    SharedPreferences.setMockInitialValues({
      EmbeddedWords.meaningLangKey: 'ur',
    });
    await LanguageService().changeLanguage('en');
    await DictionaryLanguage.load();
    expect(DictionaryLanguage.current.value, 'ur');

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LanguageTile(isDarkMode: false))),
    );
    await tester.tap(find.byType(LanguageTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bahasa Indonesia'));
    await tester.pumpAndSettle();

    expect(LanguageService().uiLocale.languageCode, 'id');
    expect(DictionaryLanguage.current.value, 'ur');
    expect(await EmbeddedWords.meaningLang(), 'ur');
  });
}
