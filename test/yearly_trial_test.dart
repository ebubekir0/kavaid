import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/services/purchase_manager.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// Yıllık plan ücretsiz denemesi: Play teklifi `yearly-free-7d` (7 gün),
/// App Store tanıtım teklifi (1 hafta). Süre mağazadan gün olarak okunur.
void main() {
  group('PurchaseManager.trialPeriodToDays', () {
    test('Play 7 gün ve Apple 1 hafta aynı süreye çevrilir', () {
      expect(PurchaseManager.trialPeriodToDays(PeriodUnit.day, 7), 7);
      expect(PurchaseManager.trialPeriodToDays(PeriodUnit.week, 1), 7);
    });

    test('daha uzun süreler', () {
      expect(PurchaseManager.trialPeriodToDays(PeriodUnit.week, 2), 14);
      expect(PurchaseManager.trialPeriodToDays(PeriodUnit.month, 1), 30);
      expect(PurchaseManager.trialPeriodToDays(PeriodUnit.year, 1), 365);
    });

    test('anlamsız süre gösterilmez', () {
      expect(PurchaseManager.trialPeriodToDays(PeriodUnit.day, 0), isNull);
      expect(PurchaseManager.trialPeriodToDays(PeriodUnit.unknown, 7), isNull);
    });
  });
}
