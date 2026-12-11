import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/services/creator_code_service.dart';
import 'package:kavaid/services/purchase_manager.dart';

/// Üretici kodu deneme süresi: eski program 1 ay (Play etiketi `creator`),
/// yeni program 7 gün (Play etiketi `creator7d`).
void main() {
  group('CreatorCodeService.parseTrialDays', () {
    test('sunucunun verdiği gün sayısını okur', () {
      expect(CreatorCodeService.parseTrialDays(7), 7);
      expect(CreatorCodeService.parseTrialDays(30), 30);
      expect(CreatorCodeService.parseTrialDays(7.0), 7);
      expect(CreatorCodeService.parseTrialDays('14'), 14);
    });

    test('alan yoksa ya da anlamsızsa null', () {
      expect(CreatorCodeService.parseTrialDays(null), isNull);
      expect(CreatorCodeService.parseTrialDays(0), isNull);
      expect(CreatorCodeService.parseTrialDays(-3), isNull);
      expect(CreatorCodeService.parseTrialDays(1000), isNull);
      expect(CreatorCodeService.parseTrialDays('abc'), isNull);
    });
  });

  group('deneme süresi → metin ve Play teklifi', () {
    test('7 gün kısa deneme, 30 gün eski ay programı', () {
      expect(CreatorCodeService.isShortTrial(7), isTrue);
      expect(CreatorCodeService.isShortTrial(14), isTrue);
      expect(CreatorCodeService.isShortTrial(30), isFalse);
      expect(CreatorCodeService.isShortTrial(CreatorCodeService.legacyTrialDays), isFalse);
    });

    test('Play etiketleri site ile aynı', () {
      // site/src/lib/creators.ts → playOfferTag
      expect(PurchaseManager.creatorOfferTag(30), 'creator');
      expect(PurchaseManager.creatorOfferTag(7), 'creator7d');
      expect(PurchaseManager.creatorOfferTag(14), 'creator14d');
    });
  });
}
