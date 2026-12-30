import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/services/dictionary_language.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/widgets/dictionary_language_tile.dart';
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

  group('Arapça arayüz: varsayılan Arapça–İngilizce, isteyen Arapça–Arapça', () {
    test('yeni kurulumda Arapça arayüzün sözlüğü İngilizcedir', () async {
      expect(EmbeddedWords.defaultFor('ar'), 'en');
      expect(EmbeddedWords.defaultFor('ar', deviceCountry: 'SA'), 'en');

      SharedPreferences.setMockInitialValues({});
      await LanguageService().changeLanguage('ar');
      await DictionaryLanguage.load();
      expect(DictionaryLanguage.current.value, 'en');
      expect((await SharedPreferences.getInstance()).getString(EmbeddedWords.meaningLangKey), 'en');
    });

    for (final explicit in [true, false]) {
      test('Arapça–Arapça kullanan güncellemede kendi sözlüğünde kalır (seçilmiş: $explicit)', () async {
        // 7.4.0'daki Arapça–Arapça sözlüğün sürümü: aynı kalınca sözlük yeniden kurulmaz
        const installed = '${embeddedWordsVersion}_ar_bfdf2bdaa1e6_65cda5f818d5';
        SharedPreferences.setMockInitialValues({
          EmbeddedWords.meaningLangKey: 'ar',
          if (explicit) 'meaning_lang_explicit': true,
        });
        await LanguageService().changeLanguage('ar');
        await DictionaryLanguage.load();

        expect(DictionaryLanguage.current.value, 'ar');
        expect(await EmbeddedWords.isExplicit(), explicit);
        expect(await EmbeddedWords.currentVersion(), installed);
      });
    }

    testWidgets('Profil listesinde Arapça–Arapça seçeneği vardır', (tester) async {
      tester.view.physicalSize = const Size(360, 780); // telefon
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await LanguageService().changeLanguage('ar');
      await DictionaryLanguage.load();
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: DictionaryLanguageTile(isDarkMode: false))),
      );
      expect(find.text('English'), findsOneWidget);

      await tester.tap(find.byType(DictionaryLanguageTile));
      await tester.pumpAndSettle();
      final choices = [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile))) (tile.title! as Text).data,
      ];
      expect(choices, ['Türkçe', 'English', 'العربية', 'Bahasa Indonesia', 'Bahasa Melayu', 'اردو']);
      expect(find.text('قاموس عربي–عربي'), findsOneWidget);
    });
  });
}
