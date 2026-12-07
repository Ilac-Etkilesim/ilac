import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/auth_service.dart';
import 'package:ilac_yakinlik_takip/ui/login_page.dart';
import 'package:ilac_yakinlik_takip/ui/register_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Kayıt akışı için sahte kimlik servisi.
class FakeAuthService extends AuthService {
  FakeAuthService({this.sonuc, this.hata});

  final SignUpResult? sonuc;
  final AuthException? hata;

  String? verilenEposta;
  String? verilenSifre;
  String? verilenAd;
  int cagriSayisi = 0;

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    cagriSayisi++;
    verilenEposta = email;
    verilenSifre = password;
    verilenAd = displayName;
    if (hata != null) throw hata!;
    return sonuc ??
        const SignUpResult(outcome: SignUpOutcome.dogrulamaBekleniyor);
  }
}

Future<void> kayitEkraniAc(
  WidgetTester tester,
  AuthService service,
) async {
  await tester.pumpWidget(
    MaterialApp(home: RegisterPage(authService: service)),
  );
  await tester.pumpAndSettle();
}

/// Düğme kaydırma alanının dışında kalabiliyor; önce görünür yapılır.
Future<void> dokun(WidgetTester tester, Key anahtar) async {
  final hedef = find.byKey(anahtar);
  await tester.ensureVisible(hedef);
  await tester.pumpAndSettle();
  await tester.tap(hedef);
  await tester.pumpAndSettle();
}

Future<void> formuDoldur(
  WidgetTester tester, {
  String eposta = 'yeni@example.com',
  String sifre = '123456',
  String? sifreTekrar,
  String ad = 'Test Ornek',
}) async {
  await tester.enterText(find.byKey(const Key('register_name_field')), ad);
  await tester.enterText(
      find.byKey(const Key('register_email_field')), eposta);
  await tester.enterText(
      find.byKey(const Key('register_password_field')), sifre);
  await tester.enterText(
    find.byKey(const Key('register_password_confirm_field')),
    sifreTekrar ?? sifre,
  );
}

void main() {
  group('Hesap oluştur — doğrulama', () {
    testWidgets('Kısa şifre sunucuya gönderilmez', (tester) async {
      final service = FakeAuthService();
      await kayitEkraniAc(tester, service);
      await formuDoldur(tester, sifre: '12345');

      await dokun(tester, const Key('register_submit_button'));

      expect(find.text('Şifre en az 6 karakter olmalıdır.'), findsOneWidget);
      expect(service.cagriSayisi, 0);
    });

    testWidgets('Şifreler farklıysa sunucuya gönderilmez', (tester) async {
      final service = FakeAuthService();
      await kayitEkraniAc(tester, service);
      await formuDoldur(tester, sifre: '123456', sifreTekrar: '654321');

      await dokun(tester, const Key('register_submit_button'));

      expect(find.text('Şifreler aynı değil.'), findsOneWidget);
      expect(service.cagriSayisi, 0);
    });

    testWidgets('Alan adı olmayan e-posta sunucuya gönderilmez',
        (tester) async {
      final service = FakeAuthService();
      await kayitEkraniAc(tester, service);
      await formuDoldur(tester, eposta: 'test-ornek@example');

      await dokun(tester, const Key('register_submit_button'));

      expect(
        find.text('Lütfen geçerli bir e-posta adresi giriniz.'),
        findsOneWidget,
      );
      expect(service.cagriSayisi, 0);
    });
  });

  group('Hesap oluştur — sonuç', () {
    testWidgets('Geçerli form sunucuya doğru veriyle gider', (tester) async {
      final service = FakeAuthService();
      await kayitEkraniAc(tester, service);
      await formuDoldur(tester, eposta: '  yeni@example.com  ');

      await dokun(tester, const Key('register_submit_button'));

      expect(service.cagriSayisi, 1);
      expect(service.verilenEposta, 'yeni@example.com');
      expect(service.verilenSifre, '123456');
      expect(service.verilenAd, 'Test Ornek');
    });

    testWidgets('Hata durumunda ekranda kalınır ve mesaj gösterilir',
        (tester) async {
      final service = FakeAuthService(
        hata: const AuthException(
          'Bu e-posta ile kayıtlı bir hesap zaten var. Giriş yapmayı deneyiniz.',
        ),
      );
      await kayitEkraniAc(tester, service);
      await formuDoldur(tester);

      await dokun(tester, const Key('register_submit_button'));

      expect(find.byKey(const Key('register_error_box')), findsOneWidget);
      expect(find.textContaining('hesap zaten var'), findsOneWidget);
      // Form açık kalmalı ki kullanıcı düzeltebilsin.
      expect(
        find.byKey(const Key('register_submit_button')),
        findsOneWidget,
      );
    });
  });

  group('Giriş ekranı — hesap oluştur bağlantısı', () {
    testWidgets('Hesap Oluştur düğmesi giriş ekranında vardır',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginPage()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_register_button')), findsOneWidget);
      expect(find.text('Hesap Oluştur'), findsOneWidget);
    });

    testWidgets(
        'Doğrulama bekleniyorsa giriş ekranında bilgi gösterilir, '
        '"giriş yapıldı" denmez', (tester) async {
      final service = FakeAuthService(
        sonuc: const SignUpResult(
          outcome: SignUpOutcome.dogrulamaBekleniyor,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(home: LoginPage(authService: service)),
      );
      await tester.pumpAndSettle();

      await dokun(tester, const Key('login_register_button'));

      await formuDoldur(tester);
      await dokun(tester, const Key('register_submit_button'));

      // Giriş ekranına dönülmüş ve bilgi kutusu çıkmış olmalı.
      expect(find.byKey(const Key('login_info_box')), findsOneWidget);
      expect(find.textContaining('doğrulama bağlantısına'), findsOneWidget);
      expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
    });

    testWidgets(
        'Kayıtlı e-postayla tekrar kayıtta "hesabınız oluşturuldu" denmez, '
        'nötr metin gösterilir', (tester) async {
      final service = FakeAuthService(
        sonuc: const SignUpResult(
          outcome: SignUpOutcome.epostaZatenKayitliOlabilir,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(home: LoginPage(authService: service)),
      );
      await tester.pumpAndSettle();

      await dokun(tester, const Key('login_register_button'));
      await formuDoldur(tester, eposta: 'zaten@example.com');
      await dokun(tester, const Key('register_submit_button'));

      expect(find.byKey(const Key('login_info_box')), findsOneWidget);
      expect(find.text(kEpostaZatenKayitliOlabilirMesaji), findsOneWidget);
      expect(find.textContaining('oluşturuldu'), findsNothing);
      // E-postanın var olduğu doğrulanmaz.
      expect(find.textContaining('zaten var'), findsNothing);
    });

    testWidgets(
        'Oturum dönünce giriş ekranı yığında kalmaz, geri tuşu girişe dönmez',
        (tester) async {
      final service = FakeAuthService(
        sonuc: const SignUpResult(outcome: SignUpOutcome.oturumAcildi),
      );
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          home: LoginPage(authService: service),
        ),
      );
      await tester.pumpAndSettle();

      await dokun(tester, const Key('login_register_button'));
      await formuDoldur(tester);
      await dokun(tester, const Key('register_submit_button'));

      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LoginPage), findsNothing);
      expect(navKey.currentState!.canPop(), isFalse);
    });
  });

  group('signUp sonucu eşlemesi', () {
    test('Oturum varsa hesap açıldı ve giriş yapıldı', () {
      expect(
        AuthService.signUpOutcomeFor(oturumVar: true, kimlikListesiBos: true),
        SignUpOutcome.oturumAcildi,
      );
    });

    test('Oturum yok, kimlik listesi boşsa e-posta zaten kayıtlı olabilir', () {
      expect(
        AuthService.signUpOutcomeFor(oturumVar: false, kimlikListesiBos: true),
        SignUpOutcome.epostaZatenKayitliOlabilir,
      );
    });

    test('Oturum yok, kimlik varsa doğrulama bekleniyor', () {
      expect(
        AuthService.signUpOutcomeFor(oturumVar: false, kimlikListesiBos: false),
        SignUpOutcome.dogrulamaBekleniyor,
      );
    });
  });

  group('Kayıt hata metinleri', () {
    test('Kayıtlı hesap, geçersiz adres ve gönderim sınırı ayrı ayrı', () {
      expect(
        AuthService.mapAuthError('User already registered', kayit: true),
        contains('hesap zaten var'),
      );
      expect(
        AuthService.mapAuthError(
          'Email address "a@b" is invalid',
          kayit: true,
        ),
        contains('kabul edilmedi'),
      );
      expect(
        AuthService.mapAuthError('email rate limit exceeded', kayit: true),
        contains('gönderim sınırına'),
      );
      expect(
        AuthService.mapAuthError('Password should be at least 6 characters',
            kayit: true),
        contains('en az 6 karakter'),
      );
    });

    test('Bilinmeyen hata kayıt akışında "giriş yapılamadı" demez', () {
      final mesaj = AuthService.mapAuthError('beklenmeyen', kayit: true);
      expect(mesaj, contains('Hesap oluşturulamadı'));
      expect(mesaj, isNot(contains('Giriş yapılamadı')));
    });
  });
}
