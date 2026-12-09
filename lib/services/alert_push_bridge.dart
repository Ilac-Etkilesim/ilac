import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/push_alert.dart';
import 'firebase_push_message_source.dart';
import 'notification_service.dart';
import 'push_message_source.dart';

/// FCM mesajlarını uygulamanın bildirim ve ekran akışına bağlayan köprü
/// (Issue #74 / S7-05, sunucu tarafı #73 / docs/37).
///
/// Üç durum ayrı ele alınır:
///
/// | Durum | Bildirimi kim gösterir | Bu sınıfın işi |
/// |---|---|---|
/// | Ön plan | Uygulama | `onMessage` → yerel bildirim göster |
/// | Arka plan | Android (sunucunun `notification` alanı) | dokunuşu yakala |
/// | Kapalı | Android | açılışta `getInitialMessage()` ile dokunuşu yakala |
///
/// Arka planda ve kapalı uygulamada bildirimi **göstermez**: Android zaten
/// göstermiştir, ikinci bir bildirim çift görünürdü.
///
/// Dokunuş sonucu `NotificationService.selectedAlertId`'ye yazılır; ekranı
/// açmak arayüzün işidir. Bildirimdeki veri yalnızca yön gösterir, uyarının
/// içeriği ekranda RLS ile yeniden okunur.
class AlertPushBridge {
  AlertPushBridge({
    PushMessageSource source = const FirebasePushMessageSource(),
    required bool Function() hasSession,
    NotificationService? notifications,
  }) : _hasSession = hasSession,
       _source = source,
       _notifications = notifications ?? NotificationService.instance;

  final bool Function() _hasSession;
  final PushMessageSource _source;
  final NotificationService _notifications;

  StreamSubscription<Map<String, dynamic>>? _onPlanAbonesi;
  StreamSubscription<Map<String, dynamic>>? _dokunusAbonesi;

  bool _started = false;

  /// Köprüyü kurar. Altyapı yoksa hiçbir şey yapmaz ve hata vermez:
  /// `google-services.json` olmadan derlenmiş APK'da mesaj zaten gelmez.
  ///
  /// Birden çok kez çağrılırsa ikinci çağrı yok sayılır; aksi hâlde aynı
  /// mesaj için iki bildirim gösterilirdi.
  Future<void> start() async {
    if (_started || !_source.isConfigured) return;
    _started = true;

    await _notifications.ensureYakinUyariKanali();

    _onPlanAbonesi = _source.onMessage.listen(_onPlandaGelen);
    _dokunusAbonesi = _source.onMessageOpenedApp.listen(_dokunuldu);

    // Uygulama bildirime dokunularak kapalıdan açıldıysa.
    try {
      _dokunuldu(await _source.getInitialMessage() ?? const {});
    } catch (e) {
      debugPrint('Açılış bildirimi okunamadı: $e');
    }
  }

  Future<void> _onPlandaGelen(Map<String, dynamic> data) async {
    if (!_hasSession()) return;
    final uyari = PushAlert.fromData(data);
    if (uyari == null) return;

    try {
      await _notifications.showYakinUyarisi(uyari);
    } catch (e) {
      debugPrint('Yakın uyarısı bildirimi gösterilemedi: $e');
    }
  }

  void _dokunuldu(Map<String, dynamic> data) {
    if (!_hasSession()) return;
    final uyari = PushAlert.fromData(data);
    if (uyari == null) return;

    _notifications.selectedAlertId.value = uyari.alertId;
  }

  Future<void> dispose() async {
    await _onPlanAbonesi?.cancel();
    await _dokunusAbonesi?.cancel();
    _onPlanAbonesi = null;
    _dokunusAbonesi = null;
    _started = false;
  }
}
