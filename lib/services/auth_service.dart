import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Kimlik doğrulama işlemlerini yöneten servis sınıfı.
///
/// Supabase bağlantısı yoksa veya publishable key tanımlanmamışsa
/// güvenli bir şekilde demo modunu destekler.
class AuthService {
  const AuthService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;

  /// Supabase istemcisinin başlatılıp başlatılmadığını güvenli şekilde döndürür.
  static bool get isConfigured {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Aktif Supabase istemcisini döndürür; henüz başlatılmamışsa null döner.
  SupabaseClient? get client {
    if (_clientOverride != null) return _clientOverride;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Aktif oturumdaki kullanıcı (varsa).
  User? get currentUser => client?.auth.currentUser;

  /// Kullanıcının e-posta adresi (varsa).
  String? get currentUserEmail => currentUser?.email;

  /// Kullanıcının oturum açıp açmadığı bilgisi.
  bool get isAuthenticated => currentUser != null;

  /// Auth durum değişikliklerini dinleyen stream.
  Stream<AuthState>? get authStateChanges => client?.auth.onAuthStateChange;

  /// E-posta ve şifre ile giriş yapar.
  ///
  /// Başarısızlık durumunda anlaşılır Türkçe mesaj içeren [AuthException] fırlatır.
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final supabase = client;
    if (supabase == null) {
      throw const AuthException(
        'Supabase bağlantısı henüz yapılandırılmadı. Lütfen Demo modunda devam ediniz.',
      );
    }

    try {
      final response = await supabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      return response;
    } on AuthException catch (e) {
      throw AuthException(mapAuthError(e.message, statusCode: e.statusCode));
    } catch (e) {
      throw AuthException(
        'Giriş yapılırken beklenmeyen bir hata oluştu: $e',
      );
    }
  }

  /// Yeni hesap açar (Issue #24 devamı).
  ///
  /// **Üç ayrı sonuç vardır ve birbirine karıştırılmamalıdır:**
  /// - [SignUpOutcome.oturumAcildi]: hesap açıldı ve oturum başladı.
  /// - [SignUpOutcome.dogrulamaBekleniyor]: hesap açıldı ama projede e-posta
  ///   doğrulaması açık; kullanıcı doğrulama bağlantısına tıklamadan giriş
  ///   yapamaz. Bu durumda arayüz "giriş yapıldı" dememelidir.
  /// - [SignUpOutcome.epostaZatenKayitliOlabilir]: e-posta doğrulaması açıkken
  ///   kayıtlı bir e-postayla tekrar kayıt denenirse Supabase hata dönmez;
  ///   e-posta sızdırmamak için kimlik listesi boş (`user.identities == []`)
  ///   sahte bir kullanıcı ve oturumsuz yanıt döner. Hesap açılmamış ve
  ///   doğrulama e-postası gitmemiştir. Arayüz "hesabınız oluşturuldu"
  ///   dememeli, e-postanın varlığını da doğrulamayan nötr bir metin
  ///   göstermelidir.
  ///
  /// Başarısızlıkta anlaşılır Türkçe mesaj içeren [AuthException] fırlatır.
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final supabase = client;
    if (supabase == null) {
      throw const AuthException(
        'Supabase bağlantısı yapılandırılmadı; hesap oluşturulamadı.',
      );
    }

    final ad = displayName?.trim();
    try {
      final response = await supabase.auth.signUp(
        email: email.trim(),
        password: password,
        data: (ad == null || ad.isEmpty) ? null : {'display_name': ad},
      );

      final outcome = signUpOutcomeFor(
        oturumVar: response.session != null,
        kimlikListesiBos: response.user?.identities?.isEmpty ?? false,
      );
      return SignUpResult(outcome: outcome, user: response.user);
    } on AuthException catch (e) {
      throw AuthException(
        mapAuthError(e.message, statusCode: e.statusCode, kayit: true),
      );
    } catch (e) {
      throw AuthException('Hesap oluşturulamadı: $e');
    }
  }

  /// Supabase `signUp` yanıtını [SignUpOutcome] değerine çevirir.
  ///
  /// Sıra önemlidir: oturum varsa hesap kesin açılmıştır. Oturum yok ve
  /// kimlik listesi boşsa bu, doğrulama açıkken kayıtlı e-postayla tekrar
  /// kayıt denemesidir; hesap açılmamıştır. Geri kalan durum doğrulama
  /// bekleyen gerçek bir kayıttır.
  @visibleForTesting
  static SignUpOutcome signUpOutcomeFor({
    required bool oturumVar,
    required bool kimlikListesiBos,
  }) {
    if (oturumVar) return SignUpOutcome.oturumAcildi;
    if (kimlikListesiBos) return SignUpOutcome.epostaZatenKayitliOlabilir;
    return SignUpOutcome.dogrulamaBekleniyor;
  }

  /// Oturumu kapatır.
  Future<void> signOut() async {
    final supabase = client;
    if (supabase != null) {
      try {
        await supabase.auth.signOut();
      } catch (e) {
        debugPrint('Çıkış yapılırken hata oluştu: $e');
      }
    }
  }

  /// Supabase veya ağdan gelen hata mesajlarını anlaşılır Türkçe metinlere dönüştürür.
  ///
  /// [kayit] true ise mesajlar hesap oluşturma akışına göre yazılır; aksi
  /// halde bir giriş denemesi varsayılır.
  static String mapAuthError(
    String rawMessage, {
    String? statusCode,
    bool kayit = false,
  }) {
    final lower = rawMessage.toLowerCase();

    // Yalnızca kayıt akışında görülen durumlar.
    if (lower.contains('user already registered') ||
        lower.contains('user_already_exists') ||
        lower.contains('already been registered')) {
      return 'Bu e-posta ile kayıtlı bir hesap zaten var. '
          'Giriş yapmayı deneyiniz.';
    }
    if (lower.contains('email address') && lower.contains('is invalid') ||
        lower.contains('email_address_invalid')) {
      return 'Bu e-posta adresi kabul edilmedi. '
          'Gerçek bir e-posta adresi giriniz; hesap oluşturulmadı.';
    }
    if (lower.contains('over_email_send_rate_limit') ||
        lower.contains('email rate limit')) {
      return 'Doğrulama e-postası gönderim sınırına ulaşıldı. '
          'Bir süre bekleyip tekrar deneyiniz; hesap oluşturulmadı.';
    }
    if (lower.contains('signups not allowed') ||
        lower.contains('signup_disabled')) {
      return 'Yeni hesap açma şu anda kapalı. Yöneticinize başvurunuz.';
    }

    if (lower.contains('invalid login credentials') ||
        lower.contains('invalid_credentials') ||
        lower.contains('invalid email or password')) {
      return 'E-posta veya şifre hatalı. Lütfen bilgilerinizi kontrol ediniz.';
    }
    if (lower.contains('email not confirmed')) {
      return 'E-posta adresiniz henüz onaylanmamış. Lütfen e-postanızı kontrol ediniz.';
    }
    if (lower.contains('user not found')) {
      return 'Bu e-posta adresiyle kayıtlı bir kullanıcı bulunamadı.';
    }
    if (lower.contains('too many requests') ||
        lower.contains('rate limit') ||
        lower.contains('over_request_rate_limit')) {
      return 'Çok fazla başarısız deneme yapıldı. Lütfen biraz bekleyip tekrar deneyiniz.';
    }
    if (lower.contains('network') ||
        lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused')) {
      return 'Sunucuya bağlanılamadı. Lütfen internet bağlantınızı kontrol ediniz.';
    }
    if (lower.contains('password should be at least')) {
      return 'Şifre en az 6 karakter olmalıdır.';
    }
    if (lower.contains('unable to validate email address')) {
      return 'Lütfen geçerli bir e-posta adresi giriniz.';
    }

    return kayit
        ? 'Hesap oluşturulamadı: $rawMessage'
        : 'Giriş yapılamadı: $rawMessage';
  }
}

/// [AuthService.signUp] sonucunun üç olası hâli.
enum SignUpOutcome {
  /// Hesap açıldı ve oturum başladı.
  oturumAcildi,

  /// Hesap açıldı ama e-posta doğrulaması bekleniyor. Giriş yapılmadı.
  dogrulamaBekleniyor,

  /// Hesap açılmadı: e-posta büyük olasılıkla zaten kayıtlı. Sunucu e-posta
  /// sızdırmamak için bunu hata olarak bildirmez; arayüz de bildirmemeli.
  epostaZatenKayitliOlabilir,
}

@immutable
class SignUpResult {
  const SignUpResult({required this.outcome, this.user});

  final SignUpOutcome outcome;
  final User? user;

  bool get oturumVar => outcome == SignUpOutcome.oturumAcildi;
}
