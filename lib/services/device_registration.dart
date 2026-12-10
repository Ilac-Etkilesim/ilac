import 'dart:async';

import 'package:flutter/foundation.dart';

import 'device_token_service.dart';
import 'firebase_push_token_provider.dart';
import 'push_token_provider.dart';

/// Cihaz kaydı akışını yöneten katman (Issue #74 / S7-05).
///
/// [PushTokenProvider]'dan token'ı alır ve [DeviceTokenService] ile hesaba
/// bağlar. Token'ı ayrıca hatırlar, çünkü çıkışta silinecek token'ın
/// bilinmesi gerekir ve çıkış anında sağlayıcı artık token veremeyebilir.
///
/// Hiçbir metot istisna fırlatmaz.
class DeviceRegistration {
  /// [provider] verilmezse FCM kullanılır. Firebase başlatılamamışsa
  /// ([FirebasePushTokenProvider.isConfigured] false) kayıt hiç denenmez ve
  /// kullanıcıya hata gösterilmez.
  DeviceRegistration({
    PushTokenProvider provider = const FirebasePushTokenProvider(),
    DeviceTokenService tokenService = const DeviceTokenService(),
  }) : _provider = provider,
       _tokenService = tokenService;

  final PushTokenProvider _provider;
  final DeviceTokenService _tokenService;

  StreamSubscription<String>? _yenilemeAbonesi;

  String? _sonToken;

  /// En son sunucuya bağlanan token; hiç kayıt yapılmadıysa null.
  @visibleForTesting
  String? get sonToken => _sonToken;

  /// Bildirim altyapısı kurulu mu? `false` ise kayıt hiç denenmez.
  bool get isConfigured => _provider.isConfigured;

  /// Giriş sonrası cihazı hesaba bağlar.
  ///
  /// Dönen değer **null** ise işlem bilinçli olarak atlanmıştır (altyapı
  /// kurulu değil ya da token yok); bu bir hata değildir ve kullanıcıya
  /// gösterilmemelidir. Dolu dönen sonuç başarısızsa arayüz nedeni
  /// söylemek zorundadır: kaydı yapılmamış cihaza bildirim gitmez.
  Future<DeviceTokenResult?> registerCurrentDevice() async {
    if (!_provider.isConfigured) return null;

    String? token;
    try {
      token = await _provider.getToken();
    } catch (e) {
      debugPrint('Cihaz bildirim kimliği alınamadı: $e');
      return null;
    }

    if (token == null || token.trim().isEmpty) return null;

    final sonuc = await _tokenService.registerToken(token);
    if (sonuc.basarili) _sonToken = token.trim();
    return sonuc;
  }

  /// Token yenilendiğinde yeniden kaydeder.
  ///
  /// [onSonuc] yalnızca gerçekten bir kayıt denemesi yapıldığında çağrılır.
  void listenTokenRefresh(void Function(DeviceTokenResult sonuc) onSonuc) {
    if (!_provider.isConfigured) return;

    _yenilemeAbonesi?.cancel();
    _yenilemeAbonesi = _provider.onTokenRefresh.listen((yeniToken) async {
      if (yeniToken.trim().isEmpty) return;
      final sonuc = await _tokenService.registerToken(yeniToken);
      if (sonuc.basarili) _sonToken = yeniToken.trim();
      onSonuc(sonuc);
    });
  }

  /// Çıkıştan **önce** çağrılır.
  ///
  /// Oturum kapandıktan sonra çağrılırsa JWT düşmüş olur ve RLS silmeyi
  /// reddeder; kayıt sunucuda kalır ve kullanıcı çıktıktan sonra bile bu
  /// cihaza bildirim gitmeye devam eder (gizlilik sorunu, docs/26).
  Future<DeviceTokenResult?> removeCurrentDevice() async {
    final token = _sonToken;
    if (token == null || token.isEmpty) return null;

    final sonuc = await _tokenService.removeToken(token);
    if (sonuc.basarili) _sonToken = null;
    return sonuc;
  }

  Future<void> dispose() async {
    await _yenilemeAbonesi?.cancel();
    _yenilemeAbonesi = null;
  }
}
