import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'push_token_provider.dart';

/// FCM token'ını üreten sağlayıcı (Issue #74 / S7-05).
///
/// [PushTokenYok]'un yerini alır. `DeviceTokenService` ve `DeviceRegistration`
/// bu sınıfı tanımaz; yalnızca [PushTokenProvider] sözleşmesini görürler.
///
/// **Bildirim izni burada İSTENMEZ.** Android'de `getToken()` izin olmadan da
/// token döndürür (izin yalnızca bildirimin gösterilmesini etkiler).
/// `NotificationService` izni zaten hatırlatma kurulurken istiyor; burada
/// ikinci bir `requestPermission()` çağrısı kullanıcıya arka arkaya iki
/// diyalog gösterirdi.
class FirebasePushTokenProvider implements PushTokenProvider {
  const FirebasePushTokenProvider();

  /// Firebase başlatıldı mı? `Firebase.initializeApp()` çağrılmadıysa ya da
  /// `google-services.json` olmadan derlendiyse false.
  @override
  bool get isConfigured {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> getToken() async {
    if (!isConfigured) return null;
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('FCM token alınamadı: $e');
      return null;
    }
  }

  @override
  Stream<String> get onTokenRefresh {
    if (!isConfigured) return const Stream<String>.empty();
    try {
      return FirebaseMessaging.instance.onTokenRefresh;
    } catch (e) {
      debugPrint('FCM token yenileme dinlenemedi: $e');
      return const Stream<String>.empty();
    }
  }
}

/// Firebase'i başlatır; başlatılamazsa uygulama Firebase'siz sürer.
///
/// `google-services.json` olmadan derlenen APK'da ya da yapılandırma
/// bozuksa `initializeApp()` hata verir. Bu durumda uygulama DEMO/Supabase
/// akışıyla normal çalışmaya devam eder, yalnızca bildirim kaydı yapılmaz —
/// ve bu sessizce "bildirim çalışıyor" gibi gösterilmez.
///
/// Dönen değer: Firebase kullanılabilir mi.
Future<bool> initializeFirebase() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    return true;
  } catch (e) {
    debugPrint(
      'Firebase başlatılamadı; bildirim (FCM) bu derlemede çalışmayacak: $e',
    );
    return false;
  }
}
