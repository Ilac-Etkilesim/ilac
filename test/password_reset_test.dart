import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/password_reset_service.dart';
import 'package:ilac_yakinlik_takip/ui/forgot_password_page.dart';
import 'package:ilac_yakinlik_takip/ui/login_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Çağrıları kaydeden, istenirse belirli adımda hata fırlatan sahte servis.
class _FakeResetService extends PasswordResetService {
  _FakeResetService({this.failOn, this.failMessage = 'Hata'});

  final String? failOn;
  final String failMessage;
  final calls = <String>[];

  /// Doluysa kod doğrulama bu tamamlanana kadar bekler (yavaş ağ).
  Completer<void>? verifyHold;

  void _maybeFail(String step) {
    if (failOn == step) throw AuthException(failMessage);
  }

  @override
  Future<void> sendResetCode({required String email}) async {
    calls.add('send:$email');
    _maybeFail('send');
  }

  @override
  Future<void> verifyCode({required String email, required String code}) async {
    calls.add('verify:$email:$code');
    final hold = verifyHold;
    if (hold != null) await hold.future;
    _maybeFail('verify');
  }

  @override
  Future<void> updatePassword({required String newPassword}) async {
    calls.add('update:$newPassword');
    _maybeFail('update');
  }

  @override
  Future<void> cancelRecovery() async => calls.add('cancel');
}

Future<void> _largeScreen(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1080, 1920));
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder, warnIfMissed: false);
  await tester.pumpAndSettle();
}

final _submit = find.byKey(const Key('reset_submit_button'));

Widget _page(PasswordResetService service) => MaterialApp(
      home: ForgotPasswordPage(
        service: service,
        resendCooldown: Duration.zero,
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('PasswordResetService.mapResetError', () {
    test('süresi dolmuş/hatalı kod Türkçeleşir', () {
      expect(PasswordResetService.mapResetError('Token has expired or is invalid'),
          contains('Kod hatalı veya süresi dolmuş'));
      expect(PasswordResetService.mapResetError('otp_expired'),
          contains('Kod hatalı veya süresi dolmuş'));
    });

    test('e-posta gönderim sınırı, giriş denemesi sınırından ayrı söylenir', () {
      final msg = PasswordResetService.mapResetError('Email rate limit exceeded');
      expect(msg, contains('çok fazla kod istendi'));
      expect(msg, isNot(contains('başarısız deneme')));
    });

    test('aynı şifre ve kısa şifre', () {
      expect(
          PasswordResetService.mapResetError(
              'New password should be different from the old password.'),
          'Yeni şifre eski şifrenizden farklı olmalıdır.');
      expect(PasswordResetService.mapResetError('Password should be at least 6 characters'),
          'Şifre en az 6 karakter olmalıdır.');
    });

    test('kayıtlı olmayan e-postayı ele vermez', () {
      final msg = PasswordResetService.mapResetError('User not found');
      expect(msg, isNot(contains('kayıtlı bir kullanıcı bulunamadı')));
    });

    test('bilinmeyen hata nötr metne düşer, ham mesaj gösterilmez', () {
      expect(PasswordResetService.mapResetError('weird'),
          PasswordResetService.neutralErrorMessage);
    });

    test('kayıt akışının metinleri sıfırlamada çıkmaz, hesabın varlığı sızmaz', () {
      final registered = PasswordResetService.mapResetError('User already registered');
      expect(registered, PasswordResetService.neutralErrorMessage);
      expect(registered, isNot(contains('zaten var')));

      final invalid = PasswordResetService.mapResetError(
          'Email address "x@y.z" is invalid', statusCode: '400');
      expect(invalid, 'Lütfen geçerli bir e-posta adresi giriniz.');
      expect(invalid, isNot(contains('hesap oluşturulmadı')));
    });

    test('zayıf şifrede sunucunun bildirdiği kural gösterilir', () {
      expect(
        PasswordResetService.mapResetError('Password should be at least 8 characters.'),
        'Şifre en az 8 karakter olmalıdır.',
      );
      final mixed = PasswordResetService.mapResetError(
          'Password should contain at least one character of each: '
          'abcdefghijklmnopqrstuvwxyz, ABCDEFGHIJKLMNOPQRSTUVWXYZ, 0123456789');
      expect(mixed, contains('farklı karakter türleri'));
      expect(mixed, isNot(contains('en az 6')));
    });
  });

  group('PasswordResetService Supabase yokken', () {
    const service = PasswordResetService();
    final notConfigured = throwsA(isA<AuthException>()
        .having((e) => e.message, 'message', contains('Supabase bağlantısı')));

    test('üç adım da istisnayla anlaşılır mesaj verir', () {
      expect(() => service.sendResetCode(email: 'a@b.com'), notConfigured);
      expect(() => service.verifyCode(email: 'a@b.com', code: '123456'), notConfigured);
      expect(() => service.updatePassword(newPassword: '123456'), notConfigured);
    });
  });

  group('ForgotPasswordPage', () {
    testWidgets('üç adımı tamamlayınca e-postayla döner', (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      String? popped;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await Navigator.of(context).push<String>(MaterialPageRoute(
                builder: (_) => ForgotPasswordPage(
                    service: service, resendCooldown: Duration.zero),
              ));
            },
            child: const Text('aç'),
          ),
        ),
      ));
      await _tap(tester, find.text('aç'));

      expect(find.text('Adım 1 / 3'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('reset_email_field')), ' hasta@ornek.com ');
      await _tap(tester, _submit);

      expect(find.text('Adım 2 / 3'), findsOneWidget);
      // Nötr metin: hesabın varlığını doğrulamaz.
      expect(find.textContaining('kayıtlı bir hesap varsa'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '123456');
      await _tap(tester, _submit);

      expect(find.text('Adım 3 / 3'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('reset_password_field')), 'yeni-sifre');
      await tester.enterText(find.byKey(const Key('reset_password_again_field')), 'yeni-sifre');
      await _tap(tester, _submit);

      expect(service.calls, [
        'send: hasta@ornek.com ',
        'verify: hasta@ornek.com :123456',
        'update:yeni-sifre',
      ]);
      expect(service.calls, isNot(contains('cancel')));
      expect(popped, 'hasta@ornek.com');
      expect(find.byType(ForgotPasswordPage), findsNothing);
    });

    testWidgets('geçersiz e-posta sunucuya gitmez', (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(_page(service));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'gecersiz');
      await _tap(tester, _submit);
      expect(find.text('Lütfen geçerli bir e-posta adresi giriniz.'), findsOneWidget);
      expect(service.calls, isEmpty);
    });

    testWidgets('6 haneli olmayan kod reddedilir', (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(_page(service));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '12ab');
      await _tap(tester, _submit);
      expect(find.text('Lütfen e-postadaki 6 haneli kodu giriniz.'), findsOneWidget);
      expect(service.calls.where((c) => c.startsWith('verify')), isEmpty);
    });

    testWidgets('şifreler eşleşmezse güncellenmez', (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(_page(service));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '123456');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_password_field')), 'abcdef');
      await tester.enterText(find.byKey(const Key('reset_password_again_field')), 'abcdeg');
      await _tap(tester, _submit);
      expect(find.text('Şifreler eşleşmiyor.'), findsOneWidget);
      expect(service.calls.where((c) => c.startsWith('update')), isEmpty);
    });

    testWidgets('hatalı kodda hata gösterilir ve 2. adımda kalınır', (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService(
          failOn: 'verify', failMessage: 'Kod hatalı veya süresi dolmuş.');
      await tester.pumpWidget(_page(service));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '000000');
      await _tap(tester, _submit);
      expect(find.byKey(const Key('reset_error_box')), findsOneWidget);
      expect(find.text('Kod hatalı veya süresi dolmuş.'), findsOneWidget);
      expect(find.text('Adım 2 / 3'), findsOneWidget);
    });

    testWidgets('kodu tekrar gönder ve e-postayı değiştir', (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(_page(service));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await _tap(tester, find.byKey(const Key('reset_resend_button')));
      expect(service.calls.where((c) => c.startsWith('send')), hasLength(2));
      await _tap(tester, find.byKey(const Key('reset_change_email_button')));
      expect(find.text('Adım 1 / 3'), findsOneWidget);
    });

    testWidgets('kod doğrulandıktan sonra geri dönülürse oturum kapatılır',
        (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(MaterialApp(
        home: LoginPage(passwordResetService: service),
      ));
      await _tap(tester, find.byKey(const Key('login_forgot_password_button')));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '123456');
      await _tap(tester, _submit);
      expect(find.text('Adım 3 / 3'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(service.calls.last, 'cancel');
    });

    testWidgets('kod doğrulanırken sayfadan çıkılırsa açılan oturum kapatılır',
        (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(MaterialApp(
        home: LoginPage(passwordResetService: service),
      ));
      await _tap(tester, find.byKey(const Key('login_forgot_password_button')));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '123456');

      final hold = Completer<void>();
      service.verifyHold = hold;
      await tester.ensureVisible(_submit);
      await tester.tap(_submit, warnIfMissed: false);
      await tester.pump();

      // Doğrulama sürerken geri dönülür; sayfa kapanır.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(service.calls, isNot(contains('cancel')));

      // Doğrulama şimdi başarıyla sonuçlanır: açılan oturum kapatılmalı.
      hold.complete();
      await tester.pumpAndSettle();
      expect(service.calls.last, 'cancel');
    });

    testWidgets('klavyeden iki kez gönderilen kod bir kez doğrulanır',
        (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(_page(service));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '123456');

      final hold = Completer<void>();
      service.verifyHold = hold;
      final codeField = tester.widget<TextField>(find.descendant(
        of: find.byKey(const Key('reset_code_field')),
        matching: find.byType(TextField),
      ));
      codeField.onSubmitted!('123456');
      codeField.onSubmitted!('123456');
      await tester.pump();

      hold.complete();
      await tester.pumpAndSettle();
      expect(service.calls.where((c) => c.startsWith('verify:')).length, 1);
      expect(find.text('Adım 3 / 3'), findsOneWidget);
    });

    testWidgets('kod doğrulanmadan çıkılırsa oturum kapatma çağrılmaz',
        (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(MaterialApp(
        home: LoginPage(passwordResetService: service),
      ));
      await _tap(tester, find.byKey(const Key('login_forgot_password_button')));
      await tester.enterText(find.byKey(const Key('reset_email_field')), 'a@b.com');
      await _tap(tester, _submit);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(service.calls, isNot(contains('cancel')));
    });
  });

  group('LoginPage', () {
    testWidgets('"Şifremi unuttum" akışı bitince e-posta dolar ve bilgi gösterilir',
        (tester) async {
      await _largeScreen(tester);
      final service = _FakeResetService();
      await tester.pumpWidget(MaterialApp(
        home: LoginPage(passwordResetService: service),
      ));

      await _tap(tester, find.byKey(const Key('login_forgot_password_button')));
      expect(find.byType(ForgotPasswordPage), findsOneWidget);

      await tester.enterText(find.byKey(const Key('reset_email_field')), 'hasta@ornek.com');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_code_field')), '123456');
      await _tap(tester, _submit);
      await tester.enterText(find.byKey(const Key('reset_password_field')), 'yeni-sifre');
      await tester.enterText(find.byKey(const Key('reset_password_again_field')), 'yeni-sifre');
      await _tap(tester, _submit);

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('Şifreniz değiştirildi. Yeni şifrenizle giriş yapabilirsiniz.'),
          findsOneWidget);
      final emailField = tester.widget<TextFormField>(
          find.byKey(const Key('login_email_field')));
      expect(emailField.controller?.text, 'hasta@ornek.com');
    });

    testWidgets('geri dönülürse giriş ekranı değişmez', (tester) async {
      await _largeScreen(tester);
      await tester.pumpWidget(MaterialApp(
        home: LoginPage(passwordResetService: _FakeResetService()),
      ));
      await _tap(tester, find.byKey(const Key('login_forgot_password_button')));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.textContaining('Şifreniz değiştirildi'), findsNothing);
    });
  });
}
