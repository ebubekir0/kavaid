import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/services/rating_prompt_service.dart';
import 'package:kavaid/widgets/rating_prompt_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RatingPromptService', () {
    late SharedPreferences prefs;
    late RatingPromptService service;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        // Eski sürümde değerlendirmiş kullanıcıya da yeniden sorulur.
        'has_rated_app_v2': true,
      });
      prefs = await SharedPreferences.getInstance();
      service = RatingPromptService(prefs: prefs);
    });

    test('10 dakikadan önce sormaz, 10 dakikada sorar', () async {
      expect(await service.addUsage(599), isFalse);
      expect(await service.addUsage(1), isTrue);
    });

    test('Şimdi değil: 20 dk sonra yeniden, en fazla 2 kez', () async {
      expect(await service.addUsage(600), isTrue);
      await service.markShown();
      expect(await service.addUsage(RatingPromptService.snoozeSeconds - 1),
          isFalse);
      expect(await service.addUsage(1), isTrue);
      await service.markShown();
      expect(prefs.getBool(RatingPromptService.doneKey), isTrue);
      expect(await service.addUsage(100000), isFalse);
    });

    test('iOS yalnız App Store penceresini ister, Android önce kendi penceremizi',
        () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(RatingPromptService.usesStorePromptOnly, isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(RatingPromptService.usesStorePromptOnly, isFalse);
    });

    test('puan verildiyse bir daha sormaz', () async {
      await service.markDone();
      expect(await service.addUsage(10000), isFalse);
    });
  });

  testWidgets('Gönder yıldız seçilmeden kapalı, seçilince yıldızı döndürür',
      (tester) async {
    int? result = -1;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await RatingPromptDialog.show(context, isDarkMode: false);
          },
          child: const Text('aç'),
        ),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();

    final submit = find.byKey(const ValueKey('rating_submit'));
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('rating_star_4')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);

    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(result, 4);
  });
}
