import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/data/lang_packs_meta.dart';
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

  group('Sözlüğü yeni gelen dil: Fransızca ve Bengalce', () {
    final missing = ['fr', 'bn'].every(langPacks.containsKey) ? false : 'paketler daha üretilmedi';

    for (final ui in ['fr', 'bn']) {
      test('$ui arayüzde varsayılan İngilizce sözlük bir kez kendi diline geçer', () async {
        SharedPreferences.setMockInitialValues({EmbeddedWords.meaningLangKey: 'en', 'favori': true});
        await LanguageService().changeLanguage(ui);
        await DictionaryLanguage.load();
        expect(DictionaryLanguage.current.value, ui);
        expect(await EmbeddedWords.isExplicit(), isFalse);
        expect((await SharedPreferences.getInstance()).getBool('favori'), isTrue);

        // Sonra İngilizceye dönerse bir daha değiştirilmez
        await EmbeddedWords.setMeaningLang('en');
        await DictionaryLanguage.load();
        expect(DictionaryLanguage.current.value, 'en');
      }, skip: missing);
    }

    test('kendi seçtiği sözlük dili ve başka arayüzler değişmez', () async {
      for (final (ui, saved, explicit) in [('fr', 'en', true), ('fr', 'tr', false), ('de', 'en', false), ('en', 'en', false)]) {
        SharedPreferences.setMockInitialValues({
          EmbeddedWords.meaningLangKey: saved,
          if (explicit) 'meaning_lang_explicit': true,
        });
        await LanguageService().changeLanguage(ui);
        await DictionaryLanguage.load();
        expect(DictionaryLanguage.current.value, saved, reason: '$ui $saved $explicit');
      }
    });
  });

  group('Arapça kullanıcı Arapça–İngilizce sözlük kullanır', () {
    test('yeni kurulumda Arapça arayüzün sözlüğü İngilizcedir', () async {
      expect(EmbeddedWords.defaultFor('ar'), 'en');
      expect(EmbeddedWords.defaultFor('ar', deviceCountry: 'SA'), 'en');

      SharedPreferences.setMockInitialValues({});
      await LanguageService().changeLanguage('ar');
      await DictionaryLanguage.load();
      expect(DictionaryLanguage.current.value, 'en');
      expect(EmbeddedWords.currentLang, 'en');
      expect((await SharedPreferences.getInstance()).getString(EmbeddedWords.meaningLangKey), 'en');
    });

    for (final (ui, explicit) in [('ar', true), ('ar', false), ('tr', true), ('ur', true)]) {
      test('kayıtlı Arapça–Arapça sözlük İngilizceye geçer (arayüz $ui, seçilmiş: $explicit)', () async {
        // 7.4.0'daki Arapça–Arapça sözlüğün sürümü; yeni sürüm farklı olmalı ki sözlük yeniden kurulsun
        const oldVersion = '${embeddedWordsVersion}_ar_bfdf2bdaa1e6_65cda5f818d5';
        SharedPreferences.setMockInitialValues({
          EmbeddedWords.meaningLangKey: 'ar',
          if (explicit) 'meaning_lang_explicit': true,
          'embedded_words_version': oldVersion,
          'custom_word_lists': '["liste"]',
          'favori': true,
        });
        await LanguageService().changeLanguage(ui);
        await DictionaryLanguage.load();

        expect(DictionaryLanguage.current.value, 'en');
        expect(EmbeddedWords.currentLang, 'en');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(EmbeddedWords.meaningLangKey), 'en');
        expect(await EmbeddedWords.isExplicit(), explicit);
        // Kurulu sözlük eski sürümde: açılış akışı bunu görüp İngilizcesini kurar
        expect(prefs.getString('embedded_words_version'), oldVersion);
        expect(await EmbeddedWords.currentVersion(), isNot(oldVersion));
        // Başka hiçbir ayara dokunulmaz
        expect(prefs.getString('custom_word_lists'), '["liste"]');
        expect(prefs.getBool('favori'), isTrue);
      });
    }

    test('İngilizceye geçen kullanıcının sözlük sürümü, İngilizceyi seçeninkiyle aynıdır', () async {
      SharedPreferences.setMockInitialValues({EmbeddedWords.meaningLangKey: 'ar'});
      final migrated = await EmbeddedWords.currentVersion();
      SharedPreferences.setMockInitialValues({EmbeddedWords.meaningLangKey: 'en'});
      expect(migrated, await EmbeddedWords.currentVersion());
    });

    test('sözlük dilini sonra değiştirirse seçimi korunur', () async {
      SharedPreferences.setMockInitialValues({EmbeddedWords.meaningLangKey: 'ar'});
      await LanguageService().changeLanguage('ar');
      await DictionaryLanguage.load();
      await EmbeddedWords.setMeaningLang('ur');
      await DictionaryLanguage.load();
      expect(DictionaryLanguage.current.value, 'ur');
    });

    testWidgets('sözlük dili listesinde Arapça yoktur, uygulama dili listesinde vardır', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await LanguageService().changeLanguage('ar');
      await DictionaryLanguage.load();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(children: [DictionaryLanguageTile(isDarkMode: false), LanguageTile(isDarkMode: false)]),
          ),
        ),
      );
      // Satırda geçerli dil: sözlük İngilizce, uygulama Arapça
      expect(find.text('English'), findsOneWidget);
      expect(find.text('العربية'), findsOneWidget);

      await tester.tap(find.byType(DictionaryLanguageTile));
      await tester.pumpAndSettle();
      final choices = [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile))) (tile.title! as Text).data,
      ];
      expect(choices, ['Türkçe', 'English', 'Bahasa Indonesia', 'Bahasa Melayu', 'اردو', 'Français', 'বাংলা']);
      await tester.tap(find.descendant(of: find.byType(ListTile), matching: find.text('English')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(LanguageTile));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'العربية'), findsOneWidget);
    });
  });
}
