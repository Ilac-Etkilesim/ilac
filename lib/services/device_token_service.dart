import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cihaz kaydı işleminin sonucu (Issue #74 / S7-05).
///
/// **Sınır:** `basarisiz` hiçbir zaman "kaydedildi" gibi sunulmaz. Cihaz kaydı
/// yapılamamışsa yakına bildirim gitmeyebilir; arayüz bunu kullanıcıya
/// söylemek zorundadır.
enum DeviceTokenStatus {
  /// Kayıt sunucuda tamamlandı.
  basarili,

  /// Supabase yapılandırılmamış (DEMO modu) — sunucuya hiç gidilmedi.
  yapilandirilmamis,

  /// Oturum yok veya yetki reddedildi.
  oturumGerekli,

  /// Bildirim izni verilmediği için token hiç alınamadı.
  izinYok,

  /// Sunucuya ulaşılamadı veya beklenmeyen hata.
  sunucuHatasi,

  /// Sunucu tarafı henüz hazır değil (`device_tokens` tablosu yok).
  /// Geçici bir durumdur; "kaydedildi" olarak gösterilmemelidir.
  sunucuHazirDegil,
}

@immutable
class DeviceTokenResult {
  const DeviceTokenResult(this.status, {this.message});

  final DeviceTokenStatus status;
  final String? message;

  bool get basarili => status == DeviceTokenStatus.basarili;
}

/// `device_tokens` tablosuna erişimi soyutlar.
/// Testlerde sahte kaynak verilebilsin diye ayrıştırılmıştır.
abstract class DeviceTokenSource {
  /// Token'ı kaydeder; aynı token zaten varsa sahibini ve zamanını günceller.
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  });

  /// Tek bir cihazın kaydını siler (çıkışta kullanılır).
  Future<void> deleteToken(String token);
}

/// Supabase/PostgREST üzerinden çalışan kaynak.
class SupabaseDeviceTokenSource implements DeviceTokenSource {
  const SupabaseDeviceTokenSource(this._client);

  final SupabaseClient _client;

  @override
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    // `token` benzersiz: aynı cihaz başka hesapla giriş yaparsa kayıt o hesaba
    // taşınır, iki hesaba birden bildirim gitmez.
    await _client.from('device_tokens').upsert(
      {
        'user_id': userId,
        'token': token,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'token',
    );
  }

  @override
  Future<void> deleteToken(String token) async {
    await _client.from('device_tokens').delete().eq('token', token);
  }
}

/// Cihaz bildirim token'ını hastanın/yakının hesabına bağlayan servis.
///
/// Bu servis **FCM'e bağımlı değildir**; token'ı dışarıdan metin olarak alır.
/// Firebase katmanı eklendiğinde yalnızca token'ı üreten taraf değişir, bu
/// sözleşme aynı kalır.
///
/// Hiçbir metot istisna fırlatmaz; her hata bir [DeviceTokenStatus] olarak
/// döner.
class DeviceTokenService {
  const DeviceTokenService({
    DeviceTokenSource? source,
    String? userId,
    TargetPlatform? platform,
  })  : _sourceOverride = source,
        _userIdOverride = userId,
        _platformOverride = platform;

  final DeviceTokenSource? _sourceOverride;
  final String? _userIdOverride;
  final TargetPlatform? _platformOverride;

  static bool get isConfigured {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool get hasSession {
    try {
      return Supabase.instance.client.auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  /// Sunucuya yazmaya hazır mı? Testlerde kaynak verildiyse de true döner.
  bool get sunucuyaHazir => _sourceOverride != null || hasSession;

  /// Kullanılacak kaynak; oturum yoksa null.
  DeviceTokenSource? get source {
    if (_sourceOverride != null) return _sourceOverride;
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return null;
      return SupabaseDeviceTokenSource(client);
    } catch (_) {
      return null;
    }
  }

  String? get _currentUserId {
    if (_userIdOverride != null) return _userIdOverride;
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Kayıtta saklanan platform adı. Sunucu tarafı bu değere göre gönderim
  /// yapacağı için sabit ve küçük harf tutulur.
  String get platformAdi {
    final p = _platformOverride ?? defaultTargetPlatform;
    return switch (p) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => 'diger',
    };
  }

  DeviceTokenStatus get _kaynakYokDurumu => isConfigured
      ? DeviceTokenStatus.oturumGerekli
      : DeviceTokenStatus.yapilandirilmamis;

  String _kaynakYokMesaji(String sonuc) => isConfigured
      ? 'Oturum açılmadı. $sonuc'
      : 'Sunucu bağlantısı yapılandırılmadı (DEMO modu). $sonuc';

  /// Girişten sonra veya token yenilendiğinde çağrılır.
  ///
  /// [token] boşsa sunucuya gidilmez; boş token kaydetmek, bildirim gitmeyen
  /// bir cihazı "kayıtlı" göstermek olurdu.
  Future<DeviceTokenResult> registerToken(String token) async {
    final temiz = token.trim();
    if (temiz.isEmpty) {
      return const DeviceTokenResult(
        DeviceTokenStatus.izinYok,
        message: 'Cihaz bildirim kimliği alınamadı. Bildirim izni verilmemiş '
            'olabilir; bu cihaza bildirim gönderilemez.',
      );
    }

    final src = source;
    if (src == null) {
      return DeviceTokenResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('Cihaz kaydı yapılmadı.'),
      );
    }

    final userId = _currentUserId;
    if (userId == null) {
      return const DeviceTokenResult(
        DeviceTokenStatus.oturumGerekli,
        message: 'Cihaz kaydı için giriş yapmanız gerekiyor. '
            'Cihaz kaydı yapılmadı.',
      );
    }

    try {
      await src.upsertToken(
        userId: userId,
        token: temiz,
        platform: platformAdi,
      );
      return const DeviceTokenResult(DeviceTokenStatus.basarili);
    } catch (e) {
      debugPrint('Cihaz kaydı yapılamadı: $e');
      return DeviceTokenResult(_hataDurumu(e), message: mapTokenError(e));
    }
  }

  /// Çıkışta bu cihazın kaydını siler.
  ///
  /// Silinmezse kullanıcı çıkış yaptıktan sonra bile cihaza bildirim gitmeye
  /// devam eder; bu bir gizlilik sorunudur.
  Future<DeviceTokenResult> removeToken(String token) async {
    final temiz = token.trim();
    if (temiz.isEmpty) {
      return const DeviceTokenResult(DeviceTokenStatus.basarili);
    }

    final src = source;
    if (src == null) {
      return DeviceTokenResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('Cihaz kaydı silinmedi.'),
      );
    }

    try {
      await src.deleteToken(temiz);
      return const DeviceTokenResult(DeviceTokenStatus.basarili);
    } catch (e) {
      debugPrint('Cihaz kaydı silinemedi: $e');
      return DeviceTokenResult(_hataDurumu(e), message: mapTokenError(e));
    }
  }

  static DeviceTokenStatus _hataDurumu(Object error) {
    final lower = error.toString().toLowerCase();
    if (lower.contains('42p01') ||
        lower.contains('does not exist') ||
        lower.contains('could not find the table') ||
        lower.contains('pgrst205')) {
      return DeviceTokenStatus.sunucuHazirDegil;
    }
    if (lower.contains('jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('permission denied') ||
        lower.contains('row-level security') ||
        lower.contains('42501')) {
      return DeviceTokenStatus.oturumGerekli;
    }
    return DeviceTokenStatus.sunucuHatasi;
  }

  /// Hataları kullanıcıya gösterilebilir Türkçe metne çevirir.
  /// Hiçbiri işlemin başarılı olduğunu ima etmez.
  @visibleForTesting
  static String mapTokenError(Object error) {
    final lower = error.toString().toLowerCase();

    if (lower.contains('42p01') ||
        lower.contains('does not exist') ||
        lower.contains('could not find the table') ||
        lower.contains('pgrst205')) {
      return 'Cihaz kaydı sunucuya yazılamadı; sunucu tarafı henüz hazır '
          'değil. Bu cihaza bildirim gönderilemeyebilir.';
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network') ||
        lower.contains('connection refused') ||
        lower.contains('timeout')) {
      return 'Sunucuya bağlanılamadı; cihaz kaydı tamamlanmadı. '
          'İnternet bağlantınızı kontrol ediniz.';
    }
    if (lower.contains('jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('permission denied') ||
        lower.contains('row-level security') ||
        lower.contains('42501')) {
      return 'Bu işlem için oturum gerekiyor; cihaz kaydı tamamlanmadı.';
    }
    return 'Cihaz kaydı tamamlanamadı.';
  }
}
