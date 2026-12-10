# Sprint 7 — Uygulamanın FCM bildirimlerini alması (Melike)

**İlgili Issue:** #74 ([S7-05] Uygulamada FCM kurulumu: cihaz kaydı ve bildirim alma)
**Teknik gözden geçiren:** Afra
**Dayandığı işler:** #125 (cihaz kaydı, Firebase bağlantısı), #73 / docs/37 (sunucu gönderimi),
docs/26 (cihaz kaydı sözleşmesi), docs/28 (FCM hazırlık notları)

**Dosyalar:**
- `lib/models/push_alert.dart`: bildirimin `data` alanının ayrıştırılması ve bildirim metinleri
- `lib/services/push_message_source.dart`: mesaj alan tarafın soyutlaması (+ sahte kaynak)
- `lib/services/firebase_push_message_source.dart`: FCM uygulaması
- `lib/services/alert_push_bridge.dart`: köprü — üç durumu birbirinden ayırır
- `lib/services/notification_service.dart`: `yakin_uyarilari` kanalı, bildirim gösterimi, izin
- `lib/ui/medication_app.dart`: dokunuşta uyarı ekranını açma, izin reddinin açıklanması
- `lib/main.dart`: köprünün arayüzden önce kurulması

> **Durum:** Kod tarafı tamam. Gerçek bir bildirimin telefonda göründüğü **henüz
> doğrulanmadı**: sunucu tarafı (#127) `ilac-dev`'e uygulanmadı ve zamanlayıcı
> açılmadı (docs/37 §7). Doğrulama bu adımlardan sonra, docs/37 §6 ile birlikte
> yapılacak. Aşağıdaki "Doğrulama" bölümünde ne denendiği ve nenin denenmediği ayrı yazılıdır.

## Üç durum ve bildirimi kimin gösterdiği

Sunucu mesajı `notification` **ve** `data` ile gönderiyor (docs/37). Bu, bildirimi
kimin göstereceğini uygulamanın durumuna göre değiştirir:

| Uygulama durumu | Bildirimi gösteren | Köprünün işi |
|---|---|---|
| Ön planda | **Uygulama** | `onMessage` → `data`'dan yerel bildirim göster |
| Arka planda | **Android** | yalnızca dokunuşu yakala (`onMessageOpenedApp`) |
| Kapalı | **Android** | açılışta `getInitialMessage()` ile dokunuşu yakala |

Arka planda ve kapalı uygulamada köprü bildirim **göstermez**. Gösterseydi
kullanıcı aynı uyarıyı iki kez görürdü. Aynı nedenle `onBackgroundMessage`
işleyicisi bilinçli olarak kurulmadı.

## Kararlar

| Konu | Karar | Gerekçe |
|---|---|---|
| Bildirim metni | `alerts.safe_message` **kullanılmıyor**; `kind`'e göre genel DEMO metni, `visibility` PRIVATE | `safe_message` ilaç adı içeriyor; kilit ekranında sağlık bilgisi gösterilmez (docs/28 §4). Metinler docs/37'deki tabloyla birebir aynı — kullanıcı ön planda ve arka planda farklı iki metin görmesin. |
| Kanal | Uygulama açılışında `yakin_uyarilari` kanalı oluşturuluyor | Kanal yoksa Android bildirimi varsayılan kanala düşürür; kullanıcı da bu uyarıları ayrı yönetemez. |
| Bildirim kimliği | `alert_id`'den sabit karma (FNV-1a), `0x60000000` üstünde bir aralıkta; `tag` = `alert_id` | Android bildirimi `tag` + kimlik çiftiyle tanır. Dart'ın `hashCode`'u çalıştırmalar arasında aynı kalmayı garanti etmiyor; sabit karma olmasaydı aynı uyarı alt alta iki kez görünebilirdi. Aralık, hatırlatma ve erteleme kimliklerinin (`0x5FFFFFFF`'a kadar) üstünde: bir uyarı hiçbir hatırlatmanın yerine geçmez. |
| Dokunma | `data.alert_id` yalnızca **yön gösterir**; ekran listeyi sunucudan yeniden okur | Bildirimdeki veriye güvenilseydi, uydurma bir `alert_id` ile içerik gösterilebilirdi. Yetki her durumda RLS'te. |
| Mesaj denetimi | `tur != 'yakin_uyarisi'` ya da `alert_id` boşsa mesaj sessizce elenir | İleride başka türde veri mesajları gelirse köprü onları yakın uyarısı sanıp bildirim göstermemeli. |
| Firebase yoksa | Köprü hiç kurulmaz, hata gösterilmez | `google-services.json` olmadan derlenen APK'da mesaj zaten gelmez (#125). |

## Bildirim izni

İzin **tek bir yerde** isteniyor: cihaz kaydı başarıyla yapıldıktan hemen sonra
(`_bildirimIzniniDogrula`). Android sistem diyaloğunu kullanıcıya ömründe bir kez
gösterdiği için, hatırlatma kurulumundaki istekle art arda iki diyalog çıkmıyor.

Reddedilirse kullanıcıya ne olduğu açıkça söyleniyor: uyarılar telefonda
görünmez, uygulamayı açıp Uyarı Geçmişi'nden bakmak gerekir. Bunu sessizce
geçmek, kullanıcıya gelmeyecek bildirimleri bekletirdi — sunucu bildirimi yine
gönderir, FCM yine kabul eder, ama telefon hiçbir şey göstermez.

#125'te Firebase'in kendi `requestPermission()`'ı çağrılmamıştı ve hâlâ
çağrılmıyor: Android'de `getToken()` izin olmadan da token döndürür, izin
yalnızca bildirimin *gösterilmesini* etkiler.

## Doğrulama

**Yapılanlar**

- `flutter analyze` temiz.
- `flutter test`: 285 geçti / 2 atlandı (+20 yeni test).
- Üç durum sahte mesaj kaynağıyla ayrı ayrı denendi (`test/alert_push_bridge_test.dart`):
  ön planda bildirim gösteriliyor; arka plan dokunuşunda **ikinci bildirim
  gösterilmiyor**; kapalı uygulamada açılış mesajı okunuyor.
- Dokunuşta Yakınım sekmesine geçilip uyarı ekranının açılması ve izin reddinin
  açıklanması arayüz testiyle sabitlendi (`test/home_shell_alert_push_test.dart`).
- `flutter build apk --debug` **hem `google-services.json` varken hem yokken**
  başarılı. Yeni `firebase_messaging` yüzeyi (`onMessage`, `onMessageOpenedApp`,
  `getInitialMessage`) eklendiği için koşullu eklenti (#125) iki yönde de
  yeniden sınandı; CI'daki `build-apk` dosyasız ortamda çalışıyor.

**Canlı deneme (10 Aralık 2026, Android emülatörü)**

Android Studio emülatörü (API 37, Google Play imajı) ve `v0.6.0` Release APK'sı (Firebase'li) ile, sunucudan
gelen gerçek FCM mesajlarıyla denendi (gönderim tarafı: docs/37 §6). Ekran görüntüleri:
`docs/ekran_goruntuleri/sprint7_fcm/`.

| Kontrol | Sonuç |
|---|---|
| Girişte cihaz kaydı | Geçti: yakın hesabıyla girişten sonra `device_tokens`'ta bir satır oluştu. |
| Ön planda | Geçti: bildirim göründü (`01_…`). |
| Arka planda | Geçti: bildirim göründü, dokununca Uyarı Geçmişi açıldı (`02_…`, `03_…`). |
| Kapalıyken | Geçti: bildirim göründü, dokununca uygulama açılıp Uyarı Geçmişi'ne gitti (`04_…`, `05_…`). |
| Bildirim metni | İlaç ve hasta adı yok: "Yakın uyarısı (DEMO) · Takip ettiğiniz kişinin bir doz onayı kaydedilmedi." |
| İzin ayarlardan kapatılınca | Uygulama açılışta izni yeniden istedi (`06_…`). Reddedilince gösterilen açıklama canlı denenmedi; arayüz testinde sabit (`home_shell_alert_push_test.dart`). |
| Çıkışta cihaz kaydının silinmesi | Geçti: Çıkış Yap'tan sonra yakının `device_tokens` satır sayısı 0. |
| Token yenilenmesi | Canlı denenmedi; birim testlerinde sabit (`device_token_service_test.dart`). |

**Yapılmayanlar**

- Gerçek telefonda deneme: emülatördeki deneme yukarıda; iki gerçek telefonla
  uçtan uca deneme #77'de.
- iOS denenmedi. APNs sertifikası ve ücretli Apple Developer hesabı gerekiyor;
  proje fiilen Android hedefli (#125).

## Sonraki adım

Sunucu tarafı `ilac-dev`'e uygulandığında (docs/37 §1–§7) tek bir gerçek uyarı
üretip üç durumu sırayla denemek yeterli. Beklenen:

1. **Ön planda** — uygulama açıkken bildirim düşer, metin DEMO ile başlar, ilaç adı yoktur.
2. **Arka planda** — bildirim Android tarafından gösterilir; dokununca uygulama
   Yakınım sekmesinde Uyarı Geçmişi ekranıyla açılır.
3. **Kapalıyken** — aynı davranış; uygulama bildirimden açılır.

Aynı uyarı ikinci kez gelirse telefonda tek bildirim kalmalıdır (`tag` = `alert_id`).
