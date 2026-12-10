# İlaç Kullanım ve Yakınlık Takip Sistemi

Mobil uygulama dersi grup projesi. Hasta, ilaçlarını telefonuna ekler, karekodu okutarak
bilinen etkileşim kurallarına karşı kontrol ettirir ve dozlarını onaylar; izin verdiği yakını
doz onaylarını takip edebilir. Flutter (Android) + Supabase.

> ⚠️ **DEMO — klinik ürün değildir.**
> Uygulama tedavi önerisi vermez ve hekim/eczacı görüşünün yerini tutmaz. Etkileşim kontrolü,
> kaynak gösterilen **küçük bir kural alt kümesiyle** sınırlıdır; uyarı çıkmaması iki ilacın
> birlikte kullanılabileceği anlamına gelmez. Katalogdaki ürünler temsilidir.
> Uygulamaya **gerçek sağlık bilgisi girmeyin.**

**Güncel sürüm:** `v0.6.0` — değişiklikler için [`CHANGELOG.md`](CHANGELOG.md).

## Neler var?

Tablo `dev` dalının durumunu gösterir; hangi sürümde ne olduğu [`CHANGELOG.md`](CHANGELOG.md)'de.

| Parça | Durum |
|---|---|
| Giriş ve kayıt (Supabase Auth) | Var |
| Karekod (GS1 DataMatrix) okuma ve elle GTIN girişi | Var; katalogda olmayan ürün ayrıca belirtilir |
| Katalog sorgusu: ürün adı ve etken madde | Var; temsili alt küme |
| Etkileşim kontrolü (`check_drug_risk`) | Var; kaynaklı küçük kural alt kümesi |
| Hasta ana ekranı: bugünün ilaçları ve "İçtim" onayı | Var; onay sunucuya yazılır |
| Yerel hatırlatmalar | Var; sunucudaki ilaç listesinden kurulur |
| Hasta–yakın bağlantısı | Var: davet kodu ve karekodu, yakın ekranında günlük doz özeti, izni geri alma (aşağıda: Yakın hesabıyla deneme) |
| Yakına anlık bildirim (FCM) | Uygulama ve sunucu tarafı var; telefona yalnızca `google-services.json` ile derlenen APK'da gelir. Gönderim zamanlayıcısı ekip onayıyla açılacak (`docs/37`) |
| İnternet yokken doz onayını bekletme | Henüz yok |

Ayrıntılı sprint geçmişi: [`CHANGELOG.md`](CHANGELOG.md). Uçtan uca demo akışı:
`docs/33_SPRINT5_UCTAN_UCA_DEMO_SENARYOSU.md`.

## APK'yı indirip kurmak (Android)

1. [Releases](https://github.com/Ilac-Etkilesim/ilac/releases) sayfasını telefondan açın.
2. En üstteki sürümün altında **Assets** bölümündeki `ilac-takip-vX.Y.Z.apk` dosyasını indirin.
3. Dosyayı açın. Android "bilinmeyen uygulamaları yükleme" izni isterse, indirdiğiniz uygulamaya
   (tarayıcı veya Dosyalar) bu izni verin ve kurulumu onaylayın.
4. Uygulama sorduğunda bildirim ve kamera izinlerini verin; hatırlatmalar ve karekod okuma bunlara bağlıdır.
   Giriş yapmadan denemek için giriş ekranında **Giriş Yapmadan Demo Olarak Devam Et** seçilebilir.

- APK, ekibin **geliştirme sunucusuna** (`ilac-dev`) bağlıdır.
- Telefonda daha önce `flutter run` ile kurulmuş bir sürüm varsa önce onu kaldırın: imzaları farklı
  olduğu için Release APK'sı onun üzerine kurulmaz. Release'ler aynı anahtarla imzalandığı için
  sonraki sürümler (`v0.6.0`…) birbirinin üzerine kurulur.

## Test hesabı

`ilac-dev` üzerinde kalıcı iki test hesabı vardır:

| Rol | E-posta |
|---|---|
| Hasta | `test-hasta@example.invalid` |
| Yakın | `test-yakin@example.invalid` |

Şifreler **yalnızca ekip içinde** paylaşılır; bu depoya yazılmaz. Ayrıntı:
`docs/19_SUPABASE_CANLI_KURULUM_2026-11-23.md` §4. Giriş ekranındaki **Hesap Oluştur** düğmesiyle kendi
deneme hesabınızı da açabilirsiniz.

## Yakın hesabıyla deneme

Hasta, bir yakınına davet kodu verir. Yakın bu kodu kullandığında hastanın **yalnızca doz onaylarını**
görebilir; diğer sağlık bilgileri paylaşılmaz ve hasta izni istediği zaman geri alabilir.

Denemek için iki hesap gerekir: yukarıdaki test hesapları ya da **Hesap Oluştur** ile açacağınız iki
deneme hesabı. İki telefon yoksa tek telefonda da olur: hesaplar arasında **Çıkış Yap** ile geçin ve
karekodu okutmak yerine kodu elle girin.

1. **Hasta hesabıyla** giriş yapın ve **Karekod / İlaç Okut** ile bir iki temsili ilaç ekleyin.
2. Üst çubuktaki **Yakın Yönetimi** düğmesine dokunun → **Yakınımı ekle**. Ekranda 8 karakterli davet
   kodu ve karekodu görünür. Kod 24 saat geçerlidir ve bir kez kullanılır; bir hastanın aynı anda en
   fazla 3 geçerli kodu olabilir.
3. **Yakın hesabıyla** giriş yapın, alttaki **Yakınım** sekmesine geçin → **Daveti okut**. Hastanın
   ekranındaki karekodu okutun ya da **Davet kodunu elle gir** ile 8 karakteri yazın. Bağlantı kurulunca
   hasta listede görünür.
4. Yakın ekranında hastanın bugünkü dozları görünür. Hasta **İçtim** dediyse doz "onaylandı", demediyse
   "Alımı onaylanmadı" olarak görünür. Bu ifade ilacın alınmadığı anlamına gelmez; yalnızca uygulamada o
   doz için onay kaydı olmadığını gösterir.
5. Hasta bir dozu onaylamazsa sunucu, planlanan saatten 60–75 dakika sonra bir uyarı yazar
   (`docs/31`). Uyarı yakının **Uyarı Geçmişi** ekranında görünür.
6. **İzni geri alma:** hasta hesabında **Yakın Yönetimi** → yakının satırında **İzni geri al**. Yakın
   ekranı yenilendiğinde o hastanın verisi artık görünmez. Aynı yakını yeniden bağlamak için yeni bir
   davet kodu yeterlidir.

Notlar:

- Test hesapları `ilac-dev`'de zaten bağlı olabilir. O durumda kod kullanılınca "Bu hastaya zaten
  bağlısınız." mesajı çıkar; bağlantıyı baştan denemek için önce 6. adımla izni geri alın.
- Telefona anlık bildirim (FCM) yalnızca `android/app/google-services.json` dosyasıyla derlenen APK'da
  gelir. Bu dosya Git'te yoktur: CI APK'sı bildirim almaz, Release APK'sı ise dosyayı
  `GOOGLE_SERVICES_JSON` secret'ından alır. Uyarılar her durumda **Uyarı Geçmişi**'nde görünür. Ayrıntı:
  `docs/37`, `docs/38`.
- Ekranlardaki bilgiler tıbbi tavsiye değildir; ilaçlarla ilgili sorular için eczacıya veya hekime
  danışılmalıdır.

## Geliştirme ortamı

### Gerekenler
- Flutter **3.38.1** (CI ile aynı sürüm) ve onunla gelen Dart SDK
- Android Studio / Android SDK ve USB hata ayıklaması açık bir Android telefon (veya emülatör)
- Git

### Kurulum
```
git clone https://github.com/Ilac-Etkilesim/ilac.git
cd ilac
git checkout dev
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter run
```

Anahtar verilmeden çalıştırılırsa uygulama **DEMO modunda** açılır: sunucuya hiç gitmez,
temsili verilerle çalışır.

### Supabase'e bağlanmak
`dart_define.example.json` dosyasını `dart_define.json` adıyla kopyalayın ve içine proje URL'sini
ve **publishable** anahtarı yazın (değerler ekip içinde paylaşılır):

```
cp dart_define.example.json dart_define.json
flutter run --dart-define-from-file=dart_define.json
```

- `dart_define.json` `.gitignore` içindedir; Git'e girmez.
- `service_role` veya başka bir gizli sunucu anahtarını **asla** uygulamaya koymayın.
- Katalog ve ilaç tabloları yalnızca giriş yapmış kullanıcılara açıktır; giriş yapılmamışsa
  servisler sunucuya istek göndermez, "oturum açılmadı" durumu döner.

### Veritabanı değişiklikleri
- Migration'lar `supabase/migrations/` altındadır; dosya adındaki tarih öneki sürüm numarasıdır ve
  her dosyada farklı olmalıdır (`supabase/ci/README.md`).
- Migration'lar `ilac-dev`'e **elle ve ekip onayıyla** uygulanır; otomatik uygulanmaz.
- `supabase/tests/` altındaki SQL testleri, `supabase/` klasörüne dokunan her PR'da CI'da çalışır.

## Ekip akışı

`feature/...` dalı → PR (`dev`'e) → teknik inceleme → liderin süreç onayı → `dev`.
Kararlı sürümler `dev` → `main` birleştirmesiyle alınır. Her PR'da `flutter analyze`,
`flutter test` ve Android derlemesi CI'da çalışır. Ayrıntı: `docs/05_GITHUB_VE_KALITE.md`,
Claude Code çalışma kuralları: `CLAUDE.md`.

## Sürüm çıkarma (ekip için)

1. `dev` üzerinde bir PR ile:
   - `pubspec.yaml` → `version: X.Y.Z+N` (`N` her sürümde bir artar; `0.5.0+5`, `0.6.0+6`…).
   - `CHANGELOG.md` → `## [X.Y.Z] - GG.AA.YYYY` bölümü. Bu bölüm Release notu olur.
2. Lider onayıyla `dev` → `main` PR'ı açılır ve birleştirilir.
3. `main` üzerinden etiket atılır:
   ```
   git checkout main
   git pull
   git tag vX.Y.Z
   git push origin vX.Y.Z
   ```
4. **Sürüm** workflow'u (`.github/workflows/release.yml`) etiketin `main`'de olduğunu ve
   `pubspec.yaml`/`CHANGELOG.md` ile uyuştuğunu denetler, testleri çalıştırır, imzalı APK'yı derler
   ve GitHub Release'e ekler.

Workflow'un ihtiyaç duyduğu repository secret'ları: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`,
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`. İsteğe bağlı: `GOOGLE_SERVICES_JSON`
(`android/app/google-services.json` dosyasının tamamı); tanımlıysa APK Firebase'li derlenir ve yakın
uyarısı bildirimlerini alabilir, değilse APK yine derlenir ama telefona bildirim gelmez. İmza anahtarı (`upload-keystore.jks`)
Git'e girmez; yedeği ekipte güvenli bir yerde tutulur. Anahtar kaybolursa yeni sürümler eskisinin
üzerine kurulamaz; kullanıcıların uygulamayı silip yeniden kurması gerekir.

## Dosyalar
- `lib/`: Flutter uygulaması · `test/`: Dart/Flutter testleri
- `supabase/migrations/`: veritabanı ve erişim kuralları · `supabase/tests/`: SQL testleri
- `supabase/ci/`: CI'daki Supabase taklit katmanı
- `data/`: **yalnızca kurgusal** test verisi · `docs/`: kararlar, kurulum ve test raporları
- `.github/`: CI, sürüm workflow'u, Issue/PR şablonları

## Kaynaklar
- https://docs.flutter.dev/
- https://supabase.com/docs/guides/getting-started/quickstarts/flutter
- https://docs.flutter.dev/deployment/android#sign-the-app
- https://pub.dev/packages/mobile_scanner
- https://pub.dev/packages/flutter_local_notifications
