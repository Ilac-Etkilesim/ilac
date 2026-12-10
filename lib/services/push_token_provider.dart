import 'dart:async';

import 'package:flutter/foundation.dart';

/// Cihazın bildirim token'ını üreten katman (Issue #74 / S7-05).
///
/// Bu arayüz, [DeviceTokenService]'i Firebase'den ayırır: servis token'ı
/// düz metin olarak alır, token'ın nereden geldiğini bilmez. Firebase
/// paketleri eklendiğinde yalnızca bu dosyaya bir uygulama eklenir;
/// `DeviceTokenService` ve çağrı yerleri değişmez.
abstract class PushTokenProvider {
  /// Bildirim altyapısı kurulu mu?
  ///
  /// `false` ise cihaz kaydı **hiç denenmez** ve kullanıcıya hata
  /// gösterilmez: ortada bir arıza yoktur, özellik henüz kurulmamıştır.
  bool get isConfigured;

  /// Cihazın güncel token'ı; alınamazsa null.
  Future<String?> getToken();

  /// Token yenilendiğinde yeni değeri yayınlar.
  Stream<String> get onTokenRefresh;
}

/// Bildirim altyapısı kurulmadan kullanılan sağlayıcı (bugünkü varsayılan).
///
/// Firebase projesi henüz açılmadığı ve `firebase_messaging` paketi
/// eklenmediği için uygulama bu sağlayıcıyla çalışır: token üretilmez,
/// sunucuya hiçbir kayıt gönderilmez.
@immutable
class PushTokenYok implements PushTokenProvider {
  const PushTokenYok();

  @override
  bool get isConfigured => false;

  @override
  Future<String?> getToken() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();
}

/// Testlerde ve elle denemede kullanılan sabit token sağlayıcısı.
@visibleForTesting
class SabitPushTokenProvider implements PushTokenProvider {
  SabitPushTokenProvider(this.token, {this.configured = true});

  final String? token;
  final bool configured;

  final _yenilemeler = StreamController<String>.broadcast();

  @override
  bool get isConfigured => configured;

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => _yenilemeler.stream;

  /// Testin token yenilemesini tetiklemesi için.
  void yenile(String yeniToken) => _yenilemeler.add(yeniToken);

  Future<void> kapat() => _yenilemeler.close();
}
