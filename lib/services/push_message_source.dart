import 'dart:async';

import 'package:flutter/foundation.dart';

/// FCM'den gelen mesajları uygulamaya veren katman (Issue #74 / S7-05).
///
/// [PushTokenProvider] token üreten tarafı ayırdığı gibi, bu arayüz de
/// **mesaj alan** tarafı Firebase'den ayırır: köprü yalnızca `data`
/// haritasını görür, mesajın nereden geldiğini bilmez. Testler Firebase
/// kurmadan köprüyü uçtan uca çalıştırabilir.
abstract class PushMessageSource {
  /// Bildirim altyapısı kurulu mu? `false` ise hiçbir akış dinlenmez.
  bool get isConfigured;

  /// Uygulama **ön plandayken** gelen mesajlar.
  ///
  /// Android bu durumda bildirimi kendisi göstermez; göstermek uygulamanın
  /// işidir (docs/37).
  Stream<Map<String, dynamic>> get onMessage;

  /// Android'in gösterdiği bildirime dokunulup uygulama **arka plandan**
  /// öne getirildiğinde gelen mesajlar.
  Stream<Map<String, dynamic>> get onMessageOpenedApp;

  /// Uygulama **kapalıyken** bildirime dokunulup açıldıysa o mesaj;
  /// aksi hâlde null. Yalnızca bir kez okunur.
  Future<Map<String, dynamic>?> getInitialMessage();
}

/// Bildirim altyapısı kurulu olmadığında kullanılan kaynak.
///
/// `google-services.json` olmadan derlenmiş APK'da Firebase başlatılamaz;
/// bu durumda hiçbir mesaj gelmez ve köprü hiç kurulmaz.
@immutable
class PushMesajYok implements PushMessageSource {
  const PushMesajYok();

  @override
  bool get isConfigured => false;

  @override
  Stream<Map<String, dynamic>> get onMessage =>
      const Stream<Map<String, dynamic>>.empty();

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp =>
      const Stream<Map<String, dynamic>>.empty();

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async => null;
}

/// Testlerin üç senaryoyu (ön plan / arka plan / kapalı uygulama) ayrı ayrı
/// tetikleyebilmesi için sahte kaynak.
@visibleForTesting
class SahtePushMessageSource implements PushMessageSource {
  SahtePushMessageSource({
    this.configured = true,
    Map<String, dynamic>? baslangicMesaji,
  }) : _baslangicMesaji = baslangicMesaji;

  final bool configured;
  Map<String, dynamic>? _baslangicMesaji;

  final _onPlan = StreamController<Map<String, dynamic>>.broadcast();
  final _acilan = StreamController<Map<String, dynamic>>.broadcast();

  @override
  bool get isConfigured => configured;

  @override
  Stream<Map<String, dynamic>> get onMessage => _onPlan.stream;

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp => _acilan.stream;

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async {
    final mesaj = _baslangicMesaji;
    _baslangicMesaji = null;
    return mesaj;
  }

  /// Ön planda mesaj geldi.
  void onPlandaGeldi(Map<String, dynamic> data) => _onPlan.add(data);

  /// Arka plandaki bildirime dokunuldu.
  void bildirimeDokunuldu(Map<String, dynamic> data) => _acilan.add(data);

  Future<void> kapat() async {
    await _onPlan.close();
    await _acilan.close();
  }
}
