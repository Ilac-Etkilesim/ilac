# İlaç Kullanım ve Yakınlık Takip Sistemi
## Sprint 0 + Sprint 1 Durum Sunumu — Detaylı Rapor
**Bu haftanın (ve geçen haftanın) lideri:** Melike

---

## SLAYT 1 — Proje Nedir, Neden Var

**Problem:** Özellikle yaşlı bireyler ilaçlarını doğru zamanda, doğru şekilde kullanmakta zorlanıyor; yakınları da bu süreci takip edemiyor.

**Çözüm:** Türkçe, sade, büyük yazı tipli, yaşlı dostu bir mobil uygulama:
- İlaç kutusundaki karekodu (GS1 DataMatrix) okutarak ilacı tanımlama
- Günlük ilaç takvimi ve "içtim" onayı
- Zamanında hatırlatma bildirimi
- Hasta izniyle bir yakının durumu takip edebilmesi
- Ciddi bir ilaç etkileşimi veya gecikmiş doz olduğunda yakına otomatik uyarı

**⚠️ Kritik sınır (her slaytta hatırlatılmalı):** Şu an elimizdeki her şey bir **teknik prototip / DEMO**'dur. Gerçek hasta verisi yok, doğrulanmış klinik veri yok, "kesin güvenli" denmiyor. Amaç önce teknolojiyi ve mimariyi doğru kurmak.

---

## SLAYT 2 — Teknoloji Seçimi

| Katman | Teknoloji | Neden |
|---|---|---|
| Mobil uygulama | Flutter (Dart) | Tek kod tabanıyla Android + iOS, hızlı prototipleme |
| Barkod okuma | `mobile_scanner` paketi | GS1 DataMatrix dahil güncel/bakımlı kütüphane |
| Backend / veritabanı | Supabase (PostgreSQL + Auth + Row Level Security) | SQL ile hızlı modelleme, hazır kimlik doğrulama, güçlü erişim kontrolü |
| Bildirim | `flutter_local_notifications` | Cihazda yerel hatırlatma (şimdilik); ileride kritik uyarılar için Firebase Cloud Messaging (FCM) eklenecek |
| Veri hazırlama | Python | İlaç/etken madde verisinin temizlenip normalize edilmesi |

Bağımsız bir teknik inceleme yaptırdık: **bu yığınla devam edilmesi uygun bulundu**, büyük bir değişiklik gerekmiyor.

---

## SLAYT 3 — Şu An Projenin Neresindeyiz?

9-13 haftalık yol haritamızda:

| Sprint | Hafta | Lider | Hedef | Durum |
|---|---|---|---|---|
| **0** | **1** | **Melike** | Proje tanıtımı, ortam kurulumu | ✅ Tamamlandı |
| **1** | **2 (şimdi)** | **Melike** | Projenin "kemiğinin" oluşturulması | 🟡 Devam ediyor |
| 2 | 3 | Metehan | Auth + RLS kullanıcı testleri + mobil giriş | ⏳ Sırada |
| 3 | 4 | Gizem | DataMatrix → GTIN → demo katalog eşleştirme | ⏳ Sırada |

**Neden Melike iki sprint art arda yönetiyor?** Hafta 1'de yapılan iş (ortam kurulumu, repo, native proje iskeleti) gerçek bir "özellik geliştirme" sprinti değil, bir **tanıtım/altyapı** haftasıydı. Ekip kararıyla bu hafta da (Sprint 1, "kemik oluşturma") Melike'de kalmasına karar verildi; rotasyon Sprint 2'den (Metehan) itibaren normal sırasına devam edecek. Bu, 12 haftalık planı 13 haftaya çıkardı ama kimsenin sırası/hakkı kaybolmadı.

**Basit bir benzetme için:** Sprint 0 = "inşaata başlamadan önce arsayı temizlemek, izinleri almak". Sprint 1 = "temeli ve iskeleti dökmek". Sprint 2'den itibaren = "duvarları, odaları inşa etmek" (gerçek özellikler).

---

## SLAYT 4 — Sprint 0'da Somut Olarak Ne Yapıldı

1. **GitHub deposu kuruldu:** `Ilac-Etkilesim/ilac` — boş bir depoydu, şimdi düzenli bir dal yapısı var:
   - `main` → en kararlı/yayına hazır sürüm
   - `dev` → ekibin birleştiği ara sürüm
   - `feature/sprint0-bootstrap` → Sprint 0/1'in üzerinde çalışıldığı dal
2. **Geliştirme ortamı kuruldu:** Flutter 3.38.1, Android SDK, derleme araçları — sıfırdan kurulup test edildi.
3. **Çalışan bir DEMO uygulama** yazıldı ve depoya eklendi:
   - Ana ekran: "Hasta" ve "Yakınım" sekmeleri, DEMO etiketi
   - İlaç listesi: sabah/öğle/akşam dozları, "İçtim" / "Geri al" butonu
   - Karekod okuma ekranı: kamerayla GS1 DataMatrix okuma denemesi
   - GTIN ayrıştırma: okunan kodun 14 haneli ürün numarasını (GTIN) çıkarıp kontrol basamağını doğrulayan algoritma + 6 otomatik test
   - Yerel bildirim: "deneme bildirimi gönder" butonu
4. **Supabase için taslak veritabanı şeması** yazıldı (henüz hiçbir yere uygulanmadı — sadece tasarım):
   - Hasta profilleri, ilaçlar, doz kayıtları, yakın bağlantıları, etkileşim kuralları, uyarılar tabloları
   - Her tabloda Row Level Security (RLS): hasta sadece kendi verisini, yakın sadece izinli ve aktif bağlantıdaysa görebiliyor
5. **Android/iOS native projeleri** otomatik bir Python betiğiyle üretildi (kamera ve bildirim izinleri dahil).
6. **PR #1** açıldı: tüm bu iş `dev` dalına önerildi, inceleme bekliyor.

---

## SLAYT 5 — Sprint 1: Bağımsız Teknik İnceleme ve Giderilen Riskler

Sprint 1'e geçerken, kod ve altyapıyı "mühendislik + DevOps" gözüyle bağımsız olarak incelettik. Bulunan 8 sorunun **hepsi aynı gün içinde giderildi:**

| # | Sorun | Neden Önemli | Çözüm |
|---|---|---|---|
| 1 | `main` dalı korumasızdı | Herkes yanlışlıkla veya bilerek kararlı sürümü bozabilirdi | GitHub'da branch protection aktif edildi: artık `main`'e sadece onaylı PR ile değişiklik girebiliyor, doğrudan push/silme engellendi |
| 2 | Bildirim izni reddedilirse uygulama yine de "gönderildi" diyordu | Kullanıcı yanıltılıyor, aslında bildirim hiç gelmiyor | Artık gerçek sonuca göre doğru mesaj gösteriliyor |
| 3 | Karekod ayrıştırmada sınır hatası | Bozuk/kazınmış bir barkod yanlışlıkla geçerli ürün kodu gibi kabul edilebilirdi | Ayrıştırma mantığı sıkılaştırıldı, bunu test eden yeni bir otomatik test eklendi |
| 4 | Supabase bağlantı hatası uygulamayı çökertebilirdi | Yanlış ayar girilirse DEMO ekranı bile açılamazdı | Hata artık yakalanıyor, uygulama DEMO modunda güvenle açılıyor |
| 5 | Flutter sürümü sabitlenmemişti | Her geliştiricinin farklı sürümde farklı sonuç alma riski (özellikle Windows/Mac/Linux karışık ekipte) | `.fvmrc` dosyasıyla sürüm (3.38.1) projeye sabitlendi, kurulum talimatına eklendi |
| 6 | Bir ilaç silinirse geçmiş doz kayıtları da otomatik siliniyordu | Yakının gördüğü uyum geçmişi geri dönülmez şekilde kaybolabilirdi | Veritabanı kuralı değiştirildi: ilaç "pasif" yapılır, geçmiş kayıt hiç silinmez |
| 7 | Aynı iki ilacın etkileşim kaydı ters sırada tekrar girilebiliyordu | Veride çelişkili/mükerrer kayıt riski | Veritabanı seviyesinde bu tekrara artık izin verilmiyor |
| 8 | Uygulamanın paket kimliği hâlâ `com.example...` (örnek/yer tutucu) idi | Bu haliyle Play Store'a asla yüklenemezdi; yayınlandıktan sonra değiştirmek neredeyse imkânsız hale gelirdi | Kalıcı kimlik olarak `com.ilacetkilesim.yakinliktakip` belirlendi ve uygulandı |

Her düzeltmeden sonra otomatik testler (`flutter analyze`, `flutter test`) çalıştırıldı — şu an **6/6 test başarılı**, kod temiz.

---

## SLAYT 6 — Sprint 1 Görev Dağılımı (Kişi Başı ~2,5 Saat)

### Eray — Issue #6: CI Otomasyonu + RLS İncelemesi (2 görev birleşti)
- **Ne yapacak:** Her Pull Request açıldığında `flutter analyze` ve `flutter test`'in otomatik çalışmasını sağlayan bir GitHub Actions dosyası ekleyecek. Ayrıca (Ahmet ile birlikte, çapraz kontrol için) Supabase RLS kurallarının masaüstü incelemesini yapacak.
- **Neden önemli:** Şu an kod kalitesi kontrolü elle yapılıyor; otomatikleşince her PR'da insan hatasından bağımsız bir güvence katmanı oluşur.
- **Durum:** Atandı (davet kabul edildi), iş başlayabilir.

### Ali — Issue #2: Demo İlaç/Etken Madde + Etkileşim Seti
- **Ne yapacak:** Veritabanı şemasına uygun, 8-10 kayıtlık **tamamen kurgusal** bir ilaç/etken madde listesi ve örnek etkileşim kuralları (büyük/orta/küçük önem derecesinde) hazırlayacak.
- **Neden önemli:** Şu an sistemde hiç veri yok; etkileşim kontrolünün nasıl çalışacağını göstermek için önce demo veri lazım. Gerçek ilaç verisi/lisans kararı hâlâ açık, bu görev ona bağlı değil.
- **Durum:** Davet GitHub'da bekliyor, henüz atanamadı.

### Gizem — Issue #7: Cihaz Testi veya Elle Giriş Yedeği
- **Ne yapacak:** Önce fiziksel telefonda gerçek bir ilaç kutusundan karekod okuma denemesi (bu yapılmadıysa). Yapıldıysa, kamera okuyamadığında kullanıcının 14 haneli kodu elle girebileceği bir yedek ekran ekleyecek.
- **Neden önemli:** Flutter'ın kamera/barkod yeteneğinin gerçek telefonda çalışıp çalışmadığı hâlâ doğrulanmadı — bu, teknoloji seçimini etkileyebilecek temel bir risk testi.
- **Durum:** Davet henüz gönderilmedi.

### Afra — Issue #8: Cihaz Testi veya Kalıcı Doz Onayı
- **Ne yapacak:** Önce gerçek telefonda uygulamanın düzgün açıldığını doğrulamak (bu yapılmadıysa). Yapıldıysa, şu an sadece bellekte tutulan "içtim" onaylarını cihazda kalıcı hale getirecek (uygulama kapanıp açılınca sıfırlanmasın).
- **Neden önemli:** Demo veri şu an uygulama kapanınca kayboluyor — gerçekçi bir kullanım deneyimi için en azından cihaz üzerinde kalıcılık gerekiyor.
- **Durum:** Atandı (davet kabul edildi), iş başlayabilir.

### Ahmet — Issue #3: RLS İncelemesi (Eray ile çapraz kontrol)
- **Ne yapacak:** Veritabanı erişim kurallarını (kim, hangi veriyi görebilir) kod üzerinde okuyarak inceleyecek — "hasta kendi verisini görür mü", "yakın sadece izinliyse görür mü" gibi senaryoları kontrol edecek.
- **Neden önemli:** Bu proje hassas sağlık verisi işleyecek; erişim kurallarının gerçekten doğru yazıldığından emin olmak kritik. İki kişinin bağımsız bakması hata bulma şansını artırıyor.
- **Durum:** Davet GitHub'da bekliyor.

### Merve — Issue #9: Cihaz Testi veya Zamanlanmış Bildirim
- **Ne yapacak:** Önce gerçek telefonda bildirim izninin ve anlık bildirimin çalıştığını doğrulamak (bu yapılmadıysa). Yapıldıysa, şu anki "anlık test butonu"nu bir adım ileri taşıyıp belirli bir saate **zamanlanmış** bir bildirim denemesi ekleyecek.
- **Neden önemli:** Asıl hedef "ilacını saatinde hatırlat" — bunun için anlık değil, zamanlanmış bildirim altyapısının çalıştığının kanıtlanması gerekiyor.
- **Durum:** Davet GitHub'da bekliyor.

### Metehan — Issue #4 (bu sprint) ve Issue #5 (Sprint 2)
- **Bu sprintte (#4):** Lider olarak kod yazmıyor; açık görevleri takip ediyor, PR'ları süreç açısından onaylıyor, Sprint 2'de yapacağı gerçek Supabase kurulumunun planını hazırlıyor.
- **Sprint 2'de (#5):** Gerçek bir (sadece geliştirme amaçlı) Supabase projesi açıp taslak veritabanını kuracak, iki test kullanıcısıyla erişim kurallarının gerçekten çalıştığını kanıtlayacak.
- **Durum:** Davet GitHub'da bekliyor.

### Melike (ben) — Issue #10: Sprint 0 Kapanış Raporu
- **Ne yapıyorum:** Sprint 0'ın resmi sonuç raporunu yazıyorum (hangi komutlar çalıştırıldı, hangi testler geçti, hangi engeller var) ve bunu bu sunumun temeli olarak kullanıyorum.
- **Durum:** Devam ediyor.

---

## SLAYT 7 — Tek Ortak Engel: Fiziksel Telefon

Gizem, Afra ve Merve'nin görevlerinin **ilk önceliği aynı şeye bağlı:** gerçek bir Android telefona USB ile erişim.

- Bu üç testin **hiçbiri birbirinden bağımsız planlanmamalı** — tek bir telefonla, tek bir oturumda art arda yapılması en verimlisi.
- Telefon bulunamazsa **Android Emülatörü** (bilgisayarda donanım hızlandırmalı olarak kurulabilir) kısmi bir alternatif:
  - ✅ Afra'nın UI testi ve Merve'nin bildirim testi için **geçerli**
  - ❌ Gizem'in kamera/DataMatrix testi için **geçerli değil** (emülatörün kamerası gerçek değil) — bu, gerçek telefon bulunana kadar "doğrulanamadı" olarak kalmalı.

---

## SLAYT 8 — Açık Riskler / Takip Listesi

1. **GitHub erişimi:** 8 kişiden sadece 3'ü (Melike, Eray, Afra) davet kabul etti. Ali, Metehan, Merve, Ahmet'in daveti bekliyor; Gizem'e henüz davet gönderilmedi. Kabul edilmeden kimse görevine atanamıyor veya kod gönderemiyor.
2. **PR #1 henüz bir teknik reviewer tarafından incelenmedi** — `dev`'e birleştirilmeden önce bu yapılmalı.
3. **CI otomasyonu (Eray'ın görevi) henüz devrede değil** — şu an kalite kontrolü hâlâ elle yapılıyor.
4. **Gerçek ilaç verisi / lisans kaynağı** hâlâ belirsiz — şimdilik tüm veri kurgusal (DEMO) kalacak.
5. **Fiziksel cihaz testi** (yukarıda detaylandırıldı) hâlâ tamamlanmadı.

---

## SLAYT 9 — Sonraki Adımlar

1. Bekleyen GitHub davetlerinin kabul edilmesi ve Gizem'in eklenmesi.
2. Sprint 1 görevlerinin paralel yürütülmesi (cihaz grubu hariç — onlar tek oturumda).
3. PR #1'in teknik incelemesi ve `dev` dalına birleştirilmesi.
4. Sprint 0 sonuç raporunun tamamlanması.
5. **Sprint 2'ye geçiş:** Liderlik Metehan'a devredilecek, odak Auth (güvenli giriş) ve RLS'in gerçek bir ortamda çalıştığının kanıtlanmasına kayacak.
