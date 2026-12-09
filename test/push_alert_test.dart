import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/alert_event.dart';
import 'package:ilac_yakinlik_takip/models/push_alert.dart';

void main() {
  group('PushAlert.fromData', () {
    test('sözleşmeye uyan mesajı ayrıştırır', () {
      final uyari = PushAlert.fromData({
        'tur': 'yakin_uyarisi',
        'alert_id': 'a-1',
        'patient_id': 'p-1',
        'kind': 'major_interaction',
      });

      expect(uyari, isNotNull);
      expect(uyari!.alertId, 'a-1');
      expect(uyari.patientId, 'p-1');
      expect(uyari.kind, AlertKind.majorInteraction);
    });

    test('başka türdeki veri mesajı yakın uyarısı sayılmaz', () {
      expect(
        PushAlert.fromData({'tur': 'baska_sey', 'alert_id': 'a-1'}),
        isNull,
      );
    });

    test('alert_id yoksa null döner', () {
      expect(PushAlert.fromData({'tur': 'yakin_uyarisi'}), isNull);
      expect(
        PushAlert.fromData({'tur': 'yakin_uyarisi', 'alert_id': '  '}),
        isNull,
      );
    });

    test('boş mesaj ve null veri sessizce elenir', () {
      expect(PushAlert.fromData(null), isNull);
      expect(PushAlert.fromData(const {}), isNull);
    });

    test('tanınmayan kind gizlenmez, genel uyarı olur', () {
      final uyari = PushAlert.fromData({
        'tur': 'yakin_uyarisi',
        'alert_id': 'a-2',
        'kind': 'yeni_bir_tur',
      });

      expect(uyari!.kind, AlertKind.unknown);
      expect(uyari.patientId, '');
      expect(uyari.body, contains('Yeni bir yakın uyarınız var'));
    });
  });

  group('bildirim metni', () {
    PushAlert uyariYap(String kind) => PushAlert.fromData({
          'tur': 'yakin_uyarisi',
          'alert_id': 'a-1',
          'kind': kind,
        })!;

    test('her türde DEMO etiketi taşır ve ilaç adı içermez', () {
      for (final kind in ['major_interaction', 'unconfirmed_dose', 'x']) {
        final uyari = uyariYap(kind);
        expect(uyari.title, 'Yakın uyarısı (DEMO)');
        expect(uyari.body, startsWith('DEMO · '));
        expect(uyari.body, contains('uygulamayı açın'));
      }
    });

    test('doz uyarısı "alınmadı" demez, onay kaydedilmedi der', () {
      final metin = uyariYap('unconfirmed_dose').body;
      expect(metin, contains('doz onayı kaydedilmedi'));
      expect(metin, isNot(contains('alınmadı')));
    });
  });
}
