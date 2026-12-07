import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ilac_yakinlik_takip/services/reminder_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storage = ReminderStorage();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ReminderStorage', () {
    test('Ilk kullanimda bos liste doner', () async {
      final ids = await storage.loadManagedDoseIds('user1');

      expect(ids, isEmpty);
    });

    test('Doz kimlikleri kaydedilir ve okunur', () async {
      await storage.saveManagedDoseIds('user1', {1, 2, 3});

      final ids = await storage.loadManagedDoseIds('user1');

      expect(ids, {1, 2, 3});
    });

    test('Eski kayitlar yeni kayitlarla guncellenir', () async {
      await storage.saveManagedDoseIds('user1', {1, 2, 3});

      await storage.saveManagedDoseIds('user1', {2, 4});

      final ids = await storage.loadManagedDoseIds('user1');

      expect(ids, {2, 4});
    });

    test('Farkli kullanicilarin kayitlari karismaz', () async {
      await storage.saveManagedDoseIds('user1', {1, 2});

      await storage.saveManagedDoseIds('user2', {3, 4});

      expect(await storage.loadManagedDoseIds('user1'), {1, 2});

      expect(await storage.loadManagedDoseIds('user2'), {3, 4});
    });

    test('Yalnizca ilgili kullanicinin kayitlari silinir', () async {
      await storage.saveManagedDoseIds('user1', {1, 2});
      await storage.saveManagedDoseIds('user2', {3, 4});

      await storage.clearManagedDoseIds('user1');

      expect(await storage.loadManagedDoseIds('user1'), isEmpty);

      expect(await storage.loadManagedDoseIds('user2'), {3, 4});
    });

    test('Gecersiz kayitlar yok sayilir', () async {
      SharedPreferences.setMockInitialValues({
        'managed_reminders_user1': ['1', 'abc', '2', 'invalid', '3'],
      });

      final ids = await storage.loadManagedDoseIds('user1');

      expect(ids, {1, 2, 3});
    });
  });
  group('ReminderStorage - Hatirlatma ayarlari', () {
    test('Varsayilan olarak kapali hatirlatma yoktur', () async {
      final ids = await storage.loadDisabledDoseIds('user1');

      expect(ids, isEmpty);
    });

    test('Hatirlatma kapatma tercihi kaydedilir', () async {
      await storage.setReminderEnabled('user1', 1, false);

      expect(await storage.loadDisabledDoseIds('user1'), {1});
    });

    test('Kapali hatirlatma yeniden acilabilir', () async {
      await storage.setReminderEnabled('user1', 1, false);
      await storage.setReminderEnabled('user1', 1, true);

      expect(await storage.loadDisabledDoseIds('user1'), isEmpty);
    });

    test('Ilaclarin hatirlatma ayarlari birbirini etkilemez', () async {
      await storage.setReminderEnabled('user1', 1, false);
      await storage.setReminderEnabled('user1', 2, false);
      await storage.setReminderEnabled('user1', 1, true);

      expect(await storage.loadDisabledDoseIds('user1'), {2});
    });

    test('Kullanicilarin hatirlatma ayarlari karismaz', () async {
      await storage.setReminderEnabled('user1', 1, false);
      await storage.setReminderEnabled('user2', 2, false);

      expect(await storage.loadDisabledDoseIds('user1'), {1});

      expect(await storage.loadDisabledDoseIds('user2'), {2});
    });

    test('Kayit yeni storage nesnesinden okunabilir', () async {
      await storage.setReminderEnabled('user1', 3, false);

      final newStorage = ReminderStorage();

      expect(await newStorage.loadDisabledDoseIds('user1'), {3});
    });
  });
}
