# 35 · Şifremi Unuttum (e-posta kodu ile şifre sıfırlama)

> DEMO prototipi. Gerçek hasta hesabı yoktur; yalnızca test kullanıcıları içindir.

## Akış

Giriş ekranı → **Şifremi unuttum** → 3 adım:

1. **E-posta:** `resetPasswordForEmail(email)` çağrılır. Ekranda nötr metin gösterilir:
   "Bu adresle kayıtlı bir hesap varsa 6 haneli bir kod gönderildi." Uygulama
   e-postanın kayıtlı olup olmadığını **hiçbir zaman söylemez** (Supabase de söylemez).
2. **Kod:** `verifyOTP(email, token, type: OtpType.recovery)` → geçici kurtarma oturumu.
   "Kodu tekrar gönder" 60 saniye bekletilir; "E-posta adresini değiştir" 1. adıma döner.
3. **Yeni şifre:** iki kez girilir (en az 6 karakter, eşleşmeli) →
   `updateUser(UserAttributes(password: ...))` → **oturum kapatılır**. Giriş ekranına
   dönülür, e-posta alanı doldurulur, "Şifreniz değiştirildi. Yeni şifrenizle giriş
   yapabilirsiniz." giriş ekranının bilgi kutusunda gösterilir. Kullanıcı kendisi
   giriş yapar.

Supabase bağlı değilse (DEMO modu) üç adım da anlaşılır bir mesajla durur, uygulama çökmez.

## Neden bağlantı (deep link) değil de kod?

Bağlantılı yöntem için Android'de `intent-filter`, Supabase'de yönlendirme adresi
(Redirect URL) listesi ve uygulamada `passwordRecovery` olayını yakalayan bir dinleyici
gerekir. Kod yönteminde bunların hiçbiri gerekmiyor; emülatörde ve gerçek cihazda aynı
çalışıyor. İleride bağlantıya geçilirse servis aynı kalır, yalnız 2. adım değişir.

## Supabase panelinde yapılması gereken (ekip onayıyla, bir kez)

**Authentication → Emails → Templates → Reset Password** şablonunda kod görünmeli.
Varsayılan şablonda yalnızca bağlantı (`{{ .ConfirmationURL }}`) vardır, kod yoktur.
Örnek gövde:

```html
<h2>Şifre sıfırlama</h2>
<p>İlaç ve Yakınlık Takibi (DEMO) için şifre sıfırlama kodunuz:</p>
<p style="font-size:24px;letter-spacing:6px"><strong>{{ .Token }}</strong></p>
<p>Bu isteği siz yapmadıysanız bu e-postayı yok sayabilirsiniz.</p>
```

Bu ayar yapılmadan 1. adım çalışır ama e-postada kod olmadığı için 2. adıma geçilemez.

Not: Supabase'in yerleşik e-posta sunucusu saatte çok az e-postaya izin verir
(`over_email_send_rate_limit`). Uygulama bunu "Kısa sürede çok fazla kod istendi"
olarak gösterir. Demo öncesi birden çok deneme yapılacaksa özel SMTP gerekebilir.

## Hata metinleri

| Supabase | Ekranda |
|---|---|
| `otp_expired`, "Token has expired or is invalid" | Kod hatalı veya süresi dolmuş… |
| `over_email_send_rate_limit`, "Email rate limit exceeded" | Kısa sürede çok fazla kod istendi… |
| `same_password` | Yeni şifre eski şifrenizden farklı olmalıdır. |
| `weak_password`, "Password should be at least N…" | Şifre en az N karakter olmalıdır. (N sunucunun bildirdiği sınır) |
| "Password should contain…" | Şifre … farklı karakter türleri içermelidir. |
| Genel istek sınırı (`over_request_rate_limit`, 429) | Çok fazla deneme yapıldı… |
| `email_address_invalid`, "Unable to validate email address" | Lütfen geçerli bir e-posta adresi giriniz. |
| Ağ hatası | Sunucuya bağlanılamadı… |
| Diğer her şey ("User not found", "User already registered" dahil) | İşlem tamamlanamadı. Lütfen bilgilerinizi kontrol edip tekrar deneyiniz. |

Eşleme bir izin listesidir: giriş ve kayıt akışının metinleri kullanılmaz. Listede
olmayan hata, hesabın var olup olmadığını ele vermemek için nötr metne düşer.

## Kurtarma oturumu ve sınırları

Kod doğrulanınca Supabase geçici bir oturum açar. Şifre değiştirilmeden çıkılırsa bu
oturum kapatılır; aksi halde uygulama sonraki açılışta şifre sormadan içeri alırdı.

- **3. adımda geri dönmek:** Sayfa kapanırken oturum kapatılır.
- **Kod doğrulanırken geri dönmek:** Doğrulama sayfa kapandıktan sonra sonuçlanırsa
  açılan oturum hemen kapatılır.
- **Sınır:** 2. adımdan sonra uygulama işletim sistemi tarafından öldürülürse
  (görev yöneticisinden kapatma, pil tasarrufu) sayfanın kapanış kodu çalışmaz ve
  kurtarma oturumu telefonda kalır. Uygulama yeniden açıldığında şifresiz içeri alınır.
  Bu, kimlik doğrulama atlatması değildir: akışı başlatan kişi e-posta kutusuna zaten
  erişebiliyor. Kapatmak için açılışta "kurtarma oturumu" işaretini kontrol eden bir
  ek gerekir; şimdilik kapsam dışı.

## Dosyalar

- `lib/services/password_reset_service.dart`: üç adım ve hata eşlemesi.
- `lib/ui/forgot_password_page.dart`: üç adımlı ekran.
- `lib/ui/login_page.dart`: "Şifremi unuttum" düğmesi ve dönüşte bilgi mesajı.
- `test/password_reset_test.dart`: hata eşlemesi, DEMO modu, ekran akışı, giriş ekranı dönüşü.

## Elle deneme (ilac-dev, şablon ayarlandıktan sonra)

1. Kalıcı test hesabıyla (bkz. docs/15) giriş ekranında **Şifremi unuttum**.
2. E-postaya gelen 6 haneli kodu gir, yeni şifre belirle.
3. Giriş ekranına dönüldüğünü ve e-postanın dolu olduğunu kontrol et; yeni şifreyle gir.
4. Eski şifreyle girişin reddedildiğini kontrol et.
5. Kayıtlı olmayan bir adresle 1. adımın aynı nötr metni gösterdiğini kontrol et.
