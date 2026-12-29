import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/data/embedded_words.dart';
import 'package:kavaid/l10n/l10n.dart';
import 'package:kavaid/services/language_service.dart';
import 'package:kavaid/widgets/app_intro_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => AppIntroScreen.show(context, isDarkMode: false),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('aç'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('yeni kurulumda tanıtım bekler, güncelleme alanda beklemez', () async {
    SharedPreferences.setMockInitialValues({});
    await LanguageService().initialize();
    expect(await AppIntroScreen.shouldShow(), isTrue);

    SharedPreferences.setMockInitialValues({'is_first_launch': false});
    await LanguageService().initialize();
    expect(await AppIntroScreen.shouldShow(), isFalse);
  });

  testWidgets('tüm sayfalar gezilir, Başla ile kapanır ve bir daha çıkmaz', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LanguageService.appIntroPendingKey: true,
    });
    // Metinler Türkçe arayüze göre; test ortamının dili İngilizce olabilir
    await LanguageService().changeLanguage('tr');
    await _open(tester);
    // İlk sayfa: uygulama dili ve sözlük dili seçimi
    expect(find.text('Dillerini seç'), findsOneWidget);
    expect(find.byKey(const Key('intro-app-language')), findsOneWidget);
    expect(find.byKey(const Key('intro-dictionary-language')), findsOneWidget);

    await tester.tap(find.byKey(const Key('intro-next')));
    await tester.pumpAndSettle();
    expect(find.text('Arapça–Türkçe sözlük'), findsOneWidget);

    var pages = 2;
    while (find.text('Devam').evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('intro-next')));
      await tester.pumpAndSettle();
      pages++;
    }
    expect(pages, 10);
    // Son sayfa: isteğe bağlı kayıt / giriş; "Başla" hesapsız devam eder
    expect(find.text('Hesap oluştur'), findsOneWidget);
    expect(find.byKey(const Key('intro-sign-up')), findsOneWidget);
    expect(find.byKey(const Key('intro-sign-in')), findsOneWidget);

    await tester.tap(find.byKey(const Key('intro-next')));
    await tester.pumpAndSettle();
    expect(find.byType(AppIntroScreen), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(LanguageService.appIntroPendingKey), isFalse);
    // AI sayfası görüldü: ana ekrandaki AI tanıtım kartı tekrar çıkmaz.
    expect(prefs.getBool('ai_intro_seen_v1'), isTrue);
    expect(await AppIntroScreen.shouldShow(), isFalse);
  });

  testWidgets('ilk sayfada uygulama dili seçilince tanıtım o dile geçer', (
    tester,
  ) async {
    // Sözlük dili daha önce seçilmiş: arayüz dili değişince korunur
    SharedPreferences.setMockInitialValues({
      LanguageService.appIntroPendingKey: true,
      EmbeddedWords.meaningLangKey: 'tr',
      'meaning_lang_explicit': true,
    });
    await LanguageService().changeLanguage('tr');
    await _open(tester);
    expect(find.text('Dillerini seç'), findsOneWidget);

    await tester.tap(find.byKey(const Key('intro-app-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(LanguageService().uiLocale.languageCode, 'en');
    expect(find.text('Choose your languages'), findsOneWidget);
    expect(await EmbeddedWords.meaningLang(), 'tr');

    await tester.tap(find.byKey(const Key('intro-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(AppIntroScreen), findsNothing);
    await LanguageService().changeLanguage('tr');
  });

  testWidgets('açılış ekranının içinde gösterilince Geç ile onDone çağrılır', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LanguageService.appIntroPendingKey: true,
    });
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AppIntroScreen(isDarkMode: false, onDone: () => done = true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('intro-skip')));
    await tester.pumpAndSettle();

    expect(done, isTrue);
    expect(LanguageService().introPending, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(LanguageService.appIntroPendingKey), isFalse);
  });

  testWidgets('Arapça arayüz: sözlük sayfası Arapça–İngilizce; işaretler ekran görüntüsündeki yerinde', (
    tester,
  ) async {
    addTearDown(() => LanguageService().changeLanguage('tr'));
    // Telefon görselinin sol kenarına göre 1 numaralı işaretin yeri
    Future<Offset> badge(String ui, String title) async {
      SharedPreferences.setMockInitialValues({
        LanguageService.appIntroPendingKey: true,
      });
      await LanguageService().changeLanguage(ui);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          locale: LanguageService().uiLocale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const AppIntroScreen(isDarkMode: false),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('intro-next')));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      final phone = find.byType(Image);
      final number = find.descendant(
        of: find.ancestor(of: phone, matching: find.byType(Stack)).first,
        matching: find.text('1'),
      );
      return tester.getCenter(number) - tester.getTopLeft(phone);
    }

    final english = await badge('en', 'Arabic–English Dictionary');
    final arabic = await badge('ar', 'قاموس عربي–إنجليزي');
    expect(arabic.dx, closeTo(english.dx, 0.5));
    expect(arabic.dy, closeTo(english.dy, 0.5));
  });

  testWidgets('Geç ile kapanır; AI sayfası görülmediyse AI kartı kalır', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LanguageService.appIntroPendingKey: true,
    });
    await _open(tester);
    await tester.tap(find.byKey(const Key('intro-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(AppIntroScreen), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(LanguageService.appIntroPendingKey), isFalse);
    expect(prefs.getBool('ai_intro_seen_v1'), isNull);
  });
}
