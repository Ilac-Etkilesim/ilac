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

  /// Şifre sıfırlamaya özgü hataları Türkçeleştirir; gerisini giriş
  /// hatalarıyla aynı eşlemeye bırakır.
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
    if (lower.contains('same_password') ||
        lower.contains('should be different from the old password')) {
      return 'Yeni şifre eski şifrenizden farklı olmalıdır.';
    }
    if (lower.contains('weak_password') ||
        lower.contains('password should be at least')) {
      return 'Şifre en az 6 karakter olmalıdır.';
    }
    if (lower.contains('auth session missing') ||
        lower.contains('session_not_found')) {
      return 'Kurtarma oturumu bulunamadı veya süresi doldu. Lütfen yeni kod isteyiniz.';
    }
    if (lower.contains('supabase bağlantısı') ||
        lower.contains('kod doğrulanamadı') ||
        lower.contains('kurtarma oturumu')) {
      return rawMessage; // Zaten Türkçe, bu servisin kendi metni.
    }

    final mapped = AuthService.mapAuthError(rawMessage, statusCode: statusCode);
    // Kayıt olmayan e-postayı ele vermemek için "kullanıcı bulunamadı" gösterilmez.
    if (mapped == 'Bu e-posta adresiyle kayıtlı bir kullanıcı bulunamadı.') {
      return 'İşlem tamamlanamadı. Lütfen bilgilerinizi kontrol edip tekrar deneyiniz.';
    }
    if (mapped.startsWith('Giriş yapılamadı: ')) {
      return 'Şifre sıfırlanamadı: ${mapped.substring('Giriş yapılamadı: '.length)}';
    }
    return mapped;
  }
}
