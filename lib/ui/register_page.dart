import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';
import 'medication_app.dart';

/// Hesap oluşturma ekranı.
///
/// Daha önce kullanıcı girişi olmayan kişiler buradan yeni bir hesap açar.
/// Projede e-posta doğrulaması açıksa hesap açılır ama oturum başlamaz;
/// ekran bu iki durumu birbirine karıştırmaz.
/// Doğrulama bekleyen gerçek kayıt sonrası giriş ekranında gösterilen metin.
const kDogrulamaBekleniyorMesaji =
    'Hesabınız oluşturuldu. Giriş yapabilmek için e-posta adresinize '
    'gönderilen doğrulama bağlantısına tıklayınız.';

/// Kayıtlı e-postayla tekrar kayıt denemesinde gösterilen nötr metin.
/// E-postanın var olduğunu söylemez.
const kEpostaZatenKayitliOlabilirMesaji =
    'Bu e-posta ile daha önce hesap açıldıysa yeni doğrulama e-postası '
    'gönderilmez. Giriş yapmayı ya da şifrenizi sıfırlamayı deneyiniz.';

class RegisterPage extends StatefulWidget {
  const RegisterPage({
    super.key,
    this.authService = const AuthService(),
  });

  final AuthService authService;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _adController = TextEditingController();
  final _emailController = TextEditingController();
  final _sifreController = TextEditingController();
  final _sifreTekrarController = TextEditingController();

  bool _gonderiliyor = false;
  bool _sifreGizli = true;
  String? _hata;

  @override
  void dispose() {
    _adController.dispose();
    _emailController.dispose();
    _sifreController.dispose();
    _sifreTekrarController.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    setState(() => _hata = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _gonderiliyor = true);

    try {
      final sonuc = await widget.authService.signUp(
        email: _emailController.text.trim(),
        password: _sifreController.text,
        displayName: _adController.text.trim(),
      );

      if (!mounted) return;

      if (sonuc.oturumVar) {
        // Doğrulama istenmiyor; hesap açıldı ve oturum başladı. Bu ekran
        // giriş ekranının üstüne açıldığı için yalnızca kendini değiştirmek
        // yetmez: altta giriş ekranı kalır ve geri tuşu oturum açıkken
        // oraya döner. Çıkıştaki gibi yığının tamamı temizlenir.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeShell(isDemoMode: false)),
          (route) => false,
        );
        return;
      }

      if (sonuc.outcome == SignUpOutcome.epostaZatenKayitliOlabilir) {
        // Hesap açılmadı ve doğrulama e-postası gitmedi. Metin e-postanın
        // kayıtlı olduğunu doğrulamaz; kullanıcı boşuna posta beklemesin.
        Navigator.of(context).pop(kEpostaZatenKayitliOlabilirMesaji);
        return;
      }

      // Hesap açıldı ama giriş yapılmadı. "Giriş yapıldı" denmez.
      Navigator.of(context).pop(kDogrulamaBekleniyorMesaji);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _gonderiliyor = false;
        _hata = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _gonderiliyor = false;
        _hata = 'Hesap oluşturulamadı: beklenmeyen bir hata oluştu.';
      });
    }
  }

  InputDecoration _kutu(String ipucu, IconData simge, {Widget? sonEk}) =>
      InputDecoration(
        hintText: ipucu,
        prefixIcon: Icon(simge, color: kNavy),
        suffixIcon: sonEk,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kBlue, width: 2),
        ),
      );

  Widget _etiket(String metin) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 16),
        child: Text(
          metin,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: kNavy,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hesap Oluştur')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Daha önce hesabınız yoksa buradan oluşturabilirsiniz.',
                  style: TextStyle(fontSize: 16, color: Color(0xFF526783)),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Text(
                    'Bu bir demo ortamıdır. Gerçek hasta bilgisi girmeyiniz.',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
                if (_hata != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    key: const Key('register_error_box'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: Color(0xFFB91C1C)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _hata!,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                _etiket('Adınız (isteğe bağlı)'),
                TextFormField(
                  key: const Key('register_name_field'),
                  controller: _adController,
                  enabled: !_gonderiliyor,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(fontSize: 17),
                  decoration: _kutu('Örnek: Ayşe', Icons.person_outline),
                ),
                _etiket('E-posta Adresi'),
                TextFormField(
                  key: const Key('register_email_field'),
                  controller: _emailController,
                  enabled: !_gonderiliyor,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(fontSize: 17),
                  decoration: _kutu('ornek@alanadi.com', Icons.email_outlined),
                  validator: (deger) {
                    final v = deger?.trim() ?? '';
                    if (v.isEmpty) return 'Lütfen e-posta adresinizi giriniz.';
                    if (!v.contains('@') || !v.split('@').last.contains('.')) {
                      return 'Lütfen geçerli bir e-posta adresi giriniz.';
                    }
                    return null;
                  },
                ),
                _etiket('Şifre'),
                TextFormField(
                  key: const Key('register_password_field'),
                  controller: _sifreController,
                  enabled: !_gonderiliyor,
                  obscureText: _sifreGizli,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(fontSize: 17),
                  decoration: _kutu(
                    'En az 6 karakter',
                    Icons.lock_outline,
                    sonEk: IconButton(
                      tooltip: _sifreGizli ? 'Şifreyi göster' : 'Şifreyi gizle',
                      icon: Icon(
                        _sifreGizli
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: kNavy,
                      ),
                      onPressed: _gonderiliyor
                          ? null
                          : () => setState(() => _sifreGizli = !_sifreGizli),
                    ),
                  ),
                  validator: (deger) {
                    final v = deger ?? '';
                    if (v.isEmpty) return 'Lütfen bir şifre belirleyiniz.';
                    // Sunucu da en az 6 karakter istiyor; burada erken söylenir.
                    if (v.length < 6) {
                      return 'Şifre en az 6 karakter olmalıdır.';
                    }
                    return null;
                  },
                ),
                _etiket('Şifre (tekrar)'),
                TextFormField(
                  key: const Key('register_password_confirm_field'),
                  controller: _sifreTekrarController,
                  enabled: !_gonderiliyor,
                  obscureText: _sifreGizli,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _kaydet(),
                  style: const TextStyle(fontSize: 17),
                  decoration: _kutu('Şifrenizi tekrar yazınız',
                      Icons.lock_outline),
                  validator: (deger) {
                    if ((deger ?? '') != _sifreController.text) {
                      return 'Şifreler aynı değil.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 28),
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    key: const Key('register_submit_button'),
                    onPressed: _gonderiliyor ? null : _kaydet,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      disabledBackgroundColor: kBlue.withValues(alpha: 0.6),
                    ),
                    child: Text(
                      _gonderiliyor ? 'Oluşturuluyor...' : 'Hesabı oluştur',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: TextButton(
                    onPressed: _gonderiliyor
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text(
                      'Zaten hesabım var, giriş yap',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: kNavy,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
