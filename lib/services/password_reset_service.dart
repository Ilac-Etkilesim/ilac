import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

/// "Şifremi unuttum" akışı: e-postaya kod → kodu doğrula → yeni şifre.
///
/// Bağlantı (deep link) yerine **6 haneli kod** kullanılır; böylece Android
/// manifest'ine ve Supabase'deki yönlendirme adresi listesine dokunmak
/// gerekmez. Bunun için Supabase panelindeki "Reset Password" e-posta
/// şablonunda `{{ .Token }}` bulunmalıdır (bkz. docs/35_SIFRE_SIFIRLAMA.md).
///
/// Güvenlik: Supabase, kayıtlı olmayan e-posta için de hata döndürmez; bu
/// servis de e-postanın kayıtlı olup olmadığını hiçbir zaman söylemez.
class PasswordResetService {
  const PasswordResetService({this.authService = const AuthService()});

  final AuthService authService;

  /// Kodun uzunluğu (Supabase varsayılanı 6).
  static const codeLength = 6;

  SupabaseClient _client() {
    final c = authService.client;
    if (c == null) {
      throw const AuthException(
        'Supabase bağlantısı yapılandırılmadığı için şifre sıfırlama bu modda '
        'kullanılamaz. DEMO modunda şifre gerekmez.',
      );
    }
    return c;
  }

  /// [email] adresine şifre sıfırlama kodu gönderilmesini ister.
  ///
  /// Başarılı dönmesi kodun gönderildiği anlamına gelmez: adres kayıtlı
  /// değilse Supabase yine başarı döner. Arayüz bu yüzden nötr metin gösterir.
  Future<void> sendResetCode({required String email}) async {
    final client = _client();
    try {
      await client.auth.resetPasswordForEmail(email.trim());
    } on AuthException catch (e) {
      throw AuthException(mapResetError(e.message, statusCode: e.statusCode));
    } catch (e) {
      throw AuthException(mapResetError(e.toString()));
    }
  }

  /// E-postaya gelen kodu doğrular. Başarılıysa geçici bir kurtarma
  /// oturumu açılır ve ardından [updatePassword] çağrılabilir.
  Future<void> verifyCode({
    required String email,
    required String code,
  }) async {
    final client = _client();
    try {
      final response = await client.auth.verifyOTP(
        email: email.trim(),
        token: code.trim(),
        type: OtpType.recovery,
      );
      if (response.session == null) {
        throw const AuthException(
          'Kod doğrulanamadı. Lütfen kodu kontrol edip tekrar deneyiniz.',
        );
      }
    } on AuthException catch (e) {
      throw AuthException(mapResetError(e.message, statusCode: e.statusCode));
    } catch (e) {
      throw AuthException(mapResetError(e.toString()));
    }
  }

  /// Kurtarma oturumundaki kullanıcının şifresini değiştirir, sonra oturumu
  /// kapatır: kullanıcı yeni şifresiyle giriş ekranından girer.
  Future<void> updatePassword({required String newPassword}) async {
    final client = _client();
    if (client.auth.currentSession == null) {
      throw const AuthException(
        'Kurtarma oturumu bulunamadı veya süresi doldu. Lütfen yeni kod isteyiniz.',
      );
    }
    try {
      await client.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (e) {
      throw AuthException(mapResetError(e.message, statusCode: e.statusCode));
    } catch (e) {
      throw AuthException(mapResetError(e.toString()));
    }
    await authService.signOut();
  }

  /// Kod doğrulandıktan sonra şifre değiştirilmeden çıkılırsa açık kalan
  /// kurtarma oturumunu kapatır. Aksi halde uygulama yeniden açıldığında
  /// kullanıcı şifre girmeden içeri alınırdı.
  Future<void> cancelRecovery() => authService.signOut();

  /// Bilinmeyen her hata için gösterilen nötr metin. Hesabın var olup
  /// olmadığı hakkında hiçbir şey söylemez.
  static const neutralErrorMessage =
      'İşlem tamamlanamadı. Lütfen bilgilerinizi kontrol edip tekrar deneyiniz.';

  /// Şifre sıfırlama hatalarını Türkçeleştirir.
  ///
  /// Yalnızca bu akışta anlamı olan ve hesabın varlığını ele vermeyen
  /// hatalar açık metne çevrilir (izin listesi). Giriş ve kayıt akışının
  /// eşlemesi kullanılmaz: orada "hesap zaten var" gibi metinler var. Listede
  /// olmayan her şey [neutralErrorMessage] olur.
  static String mapResetError(String rawMessage, {String? statusCode}) {
    final lower = rawMessage.toLowerCase();

    if (lower.contains('token has expired') ||
        lower.contains('otp_expired') ||
        lower.contains('invalid otp') ||
        lower.contains('token is invalid') ||
        lower.contains('otp has expired')) {
      return 'Kod hatalı veya süresi dolmuş. Lütfen kodu kontrol ediniz ya da yeni kod isteyiniz.';
    }
    if (lower.contains('email rate limit') ||
        lower.contains('over_email_send_rate_limit') ||
        lower.contains('for security purposes, you can only request')) {
      return 'Kısa sürede çok fazla kod istendi. Lütfen bir süre bekleyip tekrar deneyiniz.';
    }
    if (lower.contains('too many requests') ||
        lower.contains('rate limit') ||
        lower.contains('over_request_rate_limit') ||
        statusCode == '429') {
      return 'Çok fazla deneme yapıldı. Lütfen biraz bekleyip tekrar deneyiniz.';
    }
    if (lower.contains('same_password') ||
        lower.contains('should be different from the old password')) {
      return 'Yeni şifre eski şifrenizden farklı olmalıdır.';
    }
    if (lower.contains('weak_password') ||
        lower.contains('password should be at least') ||
        lower.contains('password should contain')) {
      return weakPasswordMessage(rawMessage);
    }
    if (lower.contains('auth session missing') ||
        lower.contains('session_not_found')) {
      return 'Kurtarma oturumu bulunamadı veya süresi doldu. Lütfen yeni kod isteyiniz.';
    }
    if (lower.contains('unable to validate email address') ||
        lower.contains('email_address_invalid') ||
        (lower.contains('email address') && lower.contains('is invalid'))) {
      // Biçim veya engellenmiş adres; hesabın varlığıyla ilgisi yok.
      return 'Lütfen geçerli bir e-posta adresi giriniz.';
    }
    if (lower.contains('network') ||
        lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('timeout')) {
      return 'Sunucuya bağlanılamadı. Lütfen internet bağlantınızı kontrol ediniz.';
    }
    if (lower.contains('supabase bağlantısı') ||
        lower.contains('kod doğrulanamadı') ||
        lower.contains('kurtarma oturumu')) {
      return rawMessage; // Zaten Türkçe, bu servisin kendi metni.
    }
    return neutralErrorMessage;
  }

  /// Sunucunun bildirdiği şifre kuralını gösterir. İstemci en az 6 karakter
  /// istiyor ama Supabase projesinin alt sınırı daha yüksek olabilir ya da
  /// karakter çeşitliliği isteyebilir; sabit "en az 6" metni kullanıcıyı
  /// zaten yaptığı şeye yönlendirirdi.
  static String weakPasswordMessage(String rawMessage) {
    final lower = rawMessage.toLowerCase();
    final match = RegExp(r'at least (\d+) characters').firstMatch(lower);
    final hasCharRule = lower.contains('should contain') ||
        lower.contains('character of each') ||
        lower.contains('characters of each');
    final parts = <String>[
      if (match != null) 'en az ${match.group(1)} karakter olmalıdır',
      if (hasCharRule)
        'küçük harf, büyük harf, rakam ve sembol gibi farklı karakter türleri '
            'içermelidir',
    ];
    if (parts.isEmpty) {
      return 'Şifre, sunucunun şifre kurallarını karşılamıyor. Daha uzun ve '
          'farklı karakter türleri içeren bir şifre deneyiniz.';
    }
    return 'Şifre ${parts.join(' ve ')}.';
  }
}
