import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_message_source.dart';

/// [PushMessageSource]'un FCM uygulaması (Issue #74 / S7-05).
///
/// Yalnızca `data` alanını yukarı taşır. Sunucu mesajı `notification` **ve**
/// `data` ile gönderir (docs/37): arka planda ve kapalı uygulamada bildirimi
/// Android'in kendisi gösterir, bu yüzden burada arka plan işleyicisi
/// (`onBackgroundMessage`) **bilinçli olarak kurulmaz** — kurulsaydı ve o da
/// bildirim gösterseydi kullanıcı aynı uyarıyı iki kez görürdü.
class FirebasePushMessageSource implements PushMessageSource {
  const FirebasePushMessageSource();

  @override
  bool get isConfigured {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<Map<String, dynamic>> get onMessage {
    if (!isConfigured) return const Stream<Map<String, dynamic>>.empty();
    return FirebaseMessaging.onMessage.map((mesaj) => mesaj.data);
  }

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp {
    if (!isConfigured) return const Stream<Map<String, dynamic>>.empty();
    return FirebaseMessaging.onMessageOpenedApp.map((mesaj) => mesaj.data);
  }

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async {
    if (!isConfigured) return null;
    final mesaj = await FirebaseMessaging.instance.getInitialMessage();
    return mesaj?.data;
  }
}
