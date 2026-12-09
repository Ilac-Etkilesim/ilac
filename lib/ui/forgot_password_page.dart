import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/password_reset_service.dart';
import 'medication_app.dart';

/// "Şifremi unuttum" ekranı: e-posta → 6 haneli kod → yeni şifre.
///
/// Başarılı olunca e-posta adresiyle birlikte `pop` edilir; giriş ekranı
/// adresi doldurur ve bilgi mesajı gösterir. Kullanıcı yeni şifresiyle
/// kendisi giriş yapar (kurtarma oturumu kapatılır).
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({
    super.key,
    this.service = const PasswordResetService(),
    this.initialEmail = '',
    this.resendCooldown = const Duration(seconds: 60),
  });

  final PasswordResetService service;
  final String initialEmail;

  /// "Kodu tekrar gönder" düğmesinin bekleme süresi.
  final Duration resendCooldown;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

enum _Step { email, code, newPassword }

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordAgainController = TextEditingController();

  _Step _step = _Step.email;
  bool _isLoading = false;
  bool _obscure = true;
  String? _errorMessage;
  String? _infoMessage;

  /// Kod doğrulandı ama şifre henüz değişmedi: kurtarma oturumu açık.
  bool _recoverySessionOpen = false;

  Timer? _cooldownTimer;
  int _cooldownLeft = 0;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail.trim());
  }

  @override
  void dispose() {
    if (_recoverySessionOpen) {
      // Geri tuşu vb. ile 3. adımdan çıkıldı: açık oturumu kapat.
      unawaited(widget.service.cancelRecovery());
    }
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _passwordAgainController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    final seconds = widget.resendCooldown.inSeconds;
    if (seconds <= 0) return;
    setState(() => _cooldownLeft = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _cooldownLeft--);
      if (_cooldownLeft <= 0) t.cancel();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    // Tek kullanımlık kodla ikinci bir çağrı, ilki başarılı olsa bile
    // "kod geçersiz" hatası basardı.
    if (_isLoading) return;
    setState(() {
      _errorMessage = null;
      _isLoading = true;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage =
            'İşlem tamamlanamadı: Beklenmeyen bir hata oluştu.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendCode({bool resend = false}) async {
    if (!resend && !_formKey.currentState!.validate()) return;
    await _run(() async {
      await widget.service.sendResetCode(email: _emailController.text);
      if (!mounted) return;
      setState(() {
        _step = _Step.code;
        // Nötr metin: e-postanın kayıtlı olup olmadığını söylemez.
        _infoMessage =
            'Bu adresle kayıtlı bir hesap varsa ${PasswordResetService.codeLength} '
            'haneli bir kod gönderildi. E-postanızı (gerekirse gereksiz/spam '
            'klasörünü) kontrol ediniz.';
      });
      _startCooldown();
    });
  }

  Future<void> _verifyCode() async {
    if (!_formKey.currentState!.validate()) return;
    await _run(() async {
      await widget.service.verifyCode(
        email: _emailController.text,
        code: _codeController.text,
      );
      if (!mounted) {
        // Kod doğrulanırken sayfa kapatıldı (geri tuşu vb.): dispose() o anda
        // açık oturum görmediği için kapatmadı. Doğrulamanın açtığı kurtarma
        // oturumunu burada kapat; yoksa uygulama sonraki açılışta şifresiz
        // içeri alırdı.
        unawaited(widget.service.cancelRecovery());
        return;
      }
      _recoverySessionOpen = true;
      setState(() {
        _step = _Step.newPassword;
        _infoMessage = 'Kod doğrulandı. Şimdi yeni şifrenizi belirleyiniz.';
      });
    });
  }

  Future<void> _updatePassword() async {
    if (!_formKey.currentState!.validate()) return;
    await _run(() async {
      await widget.service.updatePassword(newPassword: _passwordController.text);
      _recoverySessionOpen = false; // updatePassword oturumu kendisi kapattı.
      if (!mounted) return;
      Navigator.of(context).pop(_emailController.text.trim());
    });
  }

  void _changeEmail() {
    _cooldownTimer?.cancel();
    setState(() {
      _step = _Step.email;
      _codeController.clear();
      _errorMessage = null;
      _infoMessage = null;
      _cooldownLeft = 0;
    });
  }

  InputDecoration _decoration(String hint, IconData icon, {Widget? suffix}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
    );
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, color: kNavy),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: kBlue, width: 2),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: kNavy,
          ),
        ),
      );

  Widget _messageBox({
    required String text,
    required Color bg,
    required Color border,
    required Color fg,
    required IconData icon,
    required Key key,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: fg,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _fields() {
    switch (_step) {
      case _Step.email:
        return [
          _label('E-posta Adresi'),
          TextFormField(
            key: const Key('reset_email_field'),
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            // Düğme gibi klavyenin "bitti" tuşu da işlem sürerken yok sayılır.
            onFieldSubmitted: (_) {
              if (!_isLoading) _sendCode();
            },
            decoration: _decoration('ornek@alanadi.com', Icons.email_outlined),
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.isEmpty) return 'Lütfen e-posta adresinizi giriniz.';
              if (!value.contains('@') || !value.contains('.')) {
                return 'Lütfen geçerli bir e-posta adresi giriniz.';
              }
              return null;
            },
          ),
        ];
      case _Step.code:
        return [
          Text(
            _emailController.text.trim(),
            style: const TextStyle(fontSize: 14, color: Color(0xFF4A5568)),
          ),
          const SizedBox(height: 12),
          _label('E-postadaki ${PasswordResetService.codeLength} haneli kod'),
          TextFormField(
            key: const Key('reset_code_field'),
            controller: _codeController,
            keyboardType: TextInputType.number,
            autocorrect: false,
            maxLength: PasswordResetService.codeLength,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_isLoading) _verifyCode();
            },
            style: const TextStyle(fontSize: 22, letterSpacing: 6),
            decoration: _decoration('••••••', Icons.pin_outlined),
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.length != PasswordResetService.codeLength ||
                  int.tryParse(value) == null) {
                return 'Lütfen e-postadaki ${PasswordResetService.codeLength} haneli kodu giriniz.';
              }
              return null;
            },
          ),
        ];
      case _Step.newPassword:
        final toggle = IconButton(
          icon: Icon(
            _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: kNavy,
          ),
          tooltip: _obscure ? 'Şifreyi göster' : 'Şifreyi gizle',
          onPressed: () => setState(() => _obscure = !_obscure),
        );
        return [
          _label('Yeni Şifre'),
          TextFormField(
            key: const Key('reset_password_field'),
            controller: _passwordController,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            decoration: _decoration('••••••••', Icons.lock_outline, suffix: toggle),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Lütfen yeni şifrenizi giriniz.';
              if (v.length < 6) return 'Şifre en az 6 karakter olmalıdır.';
              return null;
            },
          ),
          const SizedBox(height: 16),
          _label('Yeni Şifre (tekrar)'),
          TextFormField(
            key: const Key('reset_password_again_field'),
            controller: _passwordAgainController,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_isLoading) _updatePassword();
            },
            decoration: _decoration('••••••••', Icons.lock_outline),
            validator: (v) {
              if (v != _passwordController.text) return 'Şifreler eşleşmiyor.';
              return null;
            },
          ),
        ];
    }
  }

  ({String label, VoidCallback onPressed}) _primaryAction() {
    switch (_step) {
      case _Step.email:
        return (label: 'Kod Gönder', onPressed: () => _sendCode());
      case _Step.code:
        return (label: 'Kodu Doğrula', onPressed: _verifyCode);
      case _Step.newPassword:
        return (label: 'Şifreyi Değiştir', onPressed: _updatePassword);
    }
  }

  @override
  Widget build(BuildContext context) {
    final action = _primaryAction();
    final stepNo = _step.index + 1;

    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        title: const Text(
          'Şifremi Unuttum',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Adım $stepNo / 3',
                      key: const Key('reset_step_label'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: kBlue,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'E-postanıza gelen kodla yeni bir şifre belirleyebilirsiniz.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: Color(0xFF4A5568)),
                    ),
                    const SizedBox(height: 16),
                    if (_infoMessage != null) ...[
                      _messageBox(
                        key: const Key('reset_info_box'),
                        text: _infoMessage!,
                        bg: const Color(0xFFDBEAFE),
                        border: const Color(0xFF93C5FD),
                        fg: const Color(0xFF1E3A8A),
                        icon: Icons.info_outline,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_errorMessage != null) ...[
                      _messageBox(
                        key: const Key('reset_error_box'),
                        text: _errorMessage!,
                        bg: const Color(0xFFFDE8E8),
                        border: const Color(0xFFF98080),
                        fg: const Color(0xFF9B1C1C),
                        icon: Icons.error_outline,
                      ),
                      const SizedBox(height: 12),
                    ],
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: _fields(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        key: const Key('reset_submit_button'),
                        onPressed: _isLoading ? null : action.onPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          disabledBackgroundColor: kBlue.withValues(alpha: 0.6),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                action.label,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    if (_step == _Step.code) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        key: const Key('reset_resend_button'),
                        onPressed: (_isLoading || _cooldownLeft > 0)
                            ? null
                            : () => _sendCode(resend: true),
                        child: Text(
                          _cooldownLeft > 0
                              ? 'Kodu tekrar gönder ($_cooldownLeft sn)'
                              : 'Kodu tekrar gönder',
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                      TextButton(
                        key: const Key('reset_change_email_button'),
                        onPressed: _isLoading ? null : _changeEmail,
                        child: const Text(
                          'E-posta adresini değiştir',
                          style: TextStyle(fontSize: 15),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
