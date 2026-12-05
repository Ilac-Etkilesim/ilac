import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/notification_service.dart';

void main() {
  group('Bildirim kimliği testleri', () {
    test('DEMO günlük bildirim kimliği korunur', () {
      expect(NotificationService.dailyReminderId(1), 1001);
    });

    test('DEMO erteleme kimliği korunur', () {
      expect(NotificationService.snoozeReminderId(1001), 11001);
    });

    test('Sunucu günlük bildirim kimliği korunur', () {
      const doseId = 0x20000000;

      expect(NotificationService.dailyReminderId(doseId), doseId);
    });

    test('Sunucu erteleme kimliği farklı aralıktadır', () {
      const doseId = 0x20000000;

      expect(
        NotificationService.snoozeReminderId(doseId),
        0x40000000,
      );
    });

    test('DEMO bildiriminden doğru doz kimliği bulunur', () {
      expect(NotificationService.doseIdFromReminderId(1001), 1);
    });

    test('Sunucu bildiriminden doğru doz kimliği bulunur', () {
      const doseId = 0x20000001;

      expect(
        NotificationService.doseIdFromReminderId(doseId),
        doseId,
      );
    });

    test('Günlük ve ertelenen kimlik aralıkları çakışmaz', () {
      const maxDailyId = 0x3FFFFFFF;
      const minDailyId = 0x20000000;

      expect(
        NotificationService.snoozeReminderId(minDailyId),
        greaterThan(maxDailyId),
      );
    });

    test('En büyük erteleme kimliği Android sınırını aşmaz', () {
      expect(
        NotificationService.snoozeReminderId(0x3FFFFFFF),
        lessThanOrEqualTo(0x7FFFFFFF),
      );
    });
  });
}