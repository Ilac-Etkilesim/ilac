# S6-07 — Hatırlatma Ayarları ve Erteleme Test Raporu

## 1. Görev Bilgileri

| Bilgi | Açıklama |
|---|---|
| Sprint | Sprint 6 |
| Görev kodu | S6-07 |
| Issue | #104 |
| Görev adı | Hatırlatma ayarları: saat değiştirme ve erteleme |
| Sorumlu | Merve Bayraktar |
| İnceleyen | Gizem |
| Tarih | 07.12.2026 |
| Branch | merve/s6-07-hatirlatma-ayarlari |
| Geliştirme commit'i | 760ce9a |
| Düzeltme commit'i | 69c0270 |
| Bağımlılık | S5-06 bildirim entegrasyonu |

## 2. Görevin Amacı

Hastanın ilaç hatırlatmalarını kişisel ihtiyaçlarına göre düzenleyebilmesini sağlamak, bildirim üzerinden 10 dakika erteleme özelliğini sunmak ve mevcut bildirim güvenilirliği ile gizlilik kurallarını korumak amaçlanmıştır.

## 3. Gerçekleştirilen Geliştirmeler

- İlaç kartı üzerinden hatırlatma saatinin değiştirilmesi sağlandı.
- Hatırlatma saatinin sunucu kaydına aktarılması için servis metodu geliştirildi.
- Bildirimlere “10 dk sonra hatırlat” eylemi eklendi.
- Erteleme işleminin doz alım onayı oluşturmaması sağlandı.
- İlaç bazında hatırlatma kapatma ve yeniden açma özelliği geliştirildi.
- Hatırlatma tercihleri kullanıcı bazında yerel depolamada saklandı.
- Bildirim işlemlerinin sıralı yürütülmesi sağlandı.
- Aynı doza ait tekrarlanan erteleme bildirimlerinin çoğalmasını önleyen kontroller geliştirildi.
- Günlük hatırlatma saati değiştirildiğinde önceki ertelenmiş bildirimin iptal edilmesi sağlandı.
- Kilit ekranında ilaç adının gösterilmemesi kuralı korundu.
- Servis, depolama, bildirim ve kullanıcı arayüzü testleri güncellendi.
- Tespit edilen erteleme hatasına yönelik otomatik regresyon testi eklendi.

## 4. Değiştirilen Dosyalar

| Dosya | Yapılan işlem |
|---|---|
| lib/services/medication_service.dart | Hatırlatma saatinin sunucuda güncellenmesi |
| lib/services/notification_service.dart | Erteleme, bildirim planlama ve iptal kontrolleri |
| lib/services/reminder_storage.dart | Kullanıcı bazında hatırlatma tercihlerinin saklanması |
| lib/ui/patient_page.dart | Hatırlatma ayarları ve eski ertelenmiş bildirimin iptali |
| test/medication_service_test.dart | Saat güncelleme ve hata senaryoları |
| test/notification_service_test.dart | Erteleme, gizlilik ve mükerrer bildirim testleri |
| test/reminder_storage_test.dart | Hatırlatma tercihlerinin kalıcılık testleri |
| test/patient_page_test.dart | Hasta ekranı, doz onayı ve erteleme regresyon testi |
| test/add_medication_sheet_test.dart | Servis arayüzü uyumluluğu |
| test/support/mock_pending_notifications.dart | Bekleyen bildirimlerin test ortamında modellenmesi |

## 5. Kabul Kriterleri

| Kabul kriteri | Sonuç |
|---|---|
| İlaç kartından hatırlatma saatinin değiştirilmesi | Başarılı |
| Yeni saatin sunucu kaydına aktarılması | Otomatik test başarılı; canlı doğrulama yapılmadı |
| Bildirim üzerinden 10 dakika erteleme | DEMO testi başarılı |
| Ertelemenin doz onayı oluşturmaması | Başarılı |
| İlaç bazında hatırlatmanın kapatılması | Başarılı |
| Hatırlatmanın yeniden etkinleştirilmesi | Başarılı |
| Aynı doz için mükerrer bildirim kontrolü | Test edilen senaryolarda başarılı |
| Saat değişikliğinde eski ertelenmiş bildirimin iptali | Otomatik test ve DEMO testi başarılı |
| Kilit ekranında ilaç adının gizlenmesi | DEMO testi başarılı |

## 6. Otomatik Test Sonuçları

Test komutları:

- `flutter analyze`
- `flutter test test/patient_page_test.dart`
- `flutter test`

| Kontrol | Sonuç |
|---|---|
| Flutter statik analizi | Sorun bulunmadı |
| İlk geliştirme sonrası başarılı otomatik test | 221 |
| Düzeltme sonrası başarılı otomatik test | 222 |
| Başarısız otomatik test | 0 |
| Atlanan test | 2 |
| Hasta ekranı testleri | 13/13 başarılı |
| Görevle ilişkili dört test dosyasındaki güncel test sayısı | 66 |
| Yeni regresyon testi | Başarılı |
| Tüm testlerin çalışma süresi | Yaklaşık 12 saniye |

Atlanan iki test başarılı test sayısına dahil edilmemiştir.

Test sırasında görülen SocketException ve PGRST202 mesajları, bilinçli olarak oluşturulan ağ ve sunucu hata senaryolarına aittir. Bu senaryolarda uygulamanın hatalı doz onayı oluşturmaması doğrulanmıştır.

### 6.1. Regresyon Testi

Eklenen test:

`DEMO hatirlatma saati degisince eski erteleme iptal edilir`

Test kapsamında:

- Günlük hatırlatma oluşturuldu.
- Bildirim ertelendi.
- Günlük ve ertelenmiş bildirimlerin planlandığı doğrulandı.
- Günlük hatırlatma saati değiştirildi.
- Yeni günlük bildirimin korunduğu doğrulandı.
- Eski ertelenmiş bildirimin iptal edildiği doğrulandı.
- Günlük doz onay sayacının 0/4 olarak kaldığı doğrulandı.

Sonuç: Başarılı.

## 7. Emülatör Test Ortamı

- Platform: Android
- Android sürümü: Android 15
- API seviyesi: 35
- Cihaz: emulator-5554
- Çalışma modu: DEMO
- Test tarihi: 07.12.2026

Emülatörün sistem saati ile Türkiye saati arasında üç saatlik fark gözlemlenmiştir. Aşağıdaki senaryolarda uygulamada gösterilen hatırlatma saatleri esas alınmıştır.

## 8. Manuel Test Senaryoları

### T01 — Hatırlatma saatinin değiştirilmesi

Örnek İlaç A için hatırlatma saati 14.37 olarak ayarlandı. Yeni saat ilaç kartında görüntülendi ve bildirim alındı.

Sonuç: Başarılı.

### T02 — Bildirimin 10 dakika ertelenmesi

14.37 için gelen bildirimde “10 dk sonra hatırlat” seçeneğine basıldı. Ertelenen bildirimde 14.47 saati görüntülendi.

Sonuç: Başarılı.

### T03 — Erteleme sonrası doz durumunun korunması

Erteleme işleminden sonra günlük ilaç alım sayacı 0/4 olarak kaldı. İlaç alımı onaylanmadı.

Sonuç: Başarılı.

### T04 — Hatırlatmanın kapatılması

Örnek İlaç A için hatırlatma iptal edildi. İlaç kartı listede kalmaya devam etti. Diğer ilacın hatırlatma ayarı değişmedi.

Sonuç: Başarılı.

### T05 — Hatırlatmanın yeniden açılması

Örnek İlaç A için hatırlatma saati 14.50 olarak yeniden ayarlandı ve bildirim alındı.

Sonuç: Başarılı.

### T06 — Mükerrer bildirim kontrolü

Hatırlatma saati önce 14.55, ardından 14.57 olarak değiştirildi. Kullanıcı gözlemine göre eski saat için bildirim gelmedi ve yeni saat için bildirim alındı.

Sonuç: Test edilen saat değiştirme senaryosunda başarılı.

### T07 — Kilit ekranı gizlilik kontrolü

14.59 için oluşturulan bildirim kilit ekranında incelendi. Bildirimin görünen içeriğinde ilaç adı bulunmadığı gözlemlendi.

Sonuç: DEMO modunda başarılı.

### T08 — Ertelenmiş bildirim beklerken hatırlatma saatinin değiştirilmesi

**İlk test:**

- Örnek İlaç A için 15.15 saatinde bildirim alındı.
- Bildirim 10 dakika ertelendi.
- Günlük hatırlatma saati 15.20 olarak değiştirildi.
- Yeni saatte bildirim alındı.
- Önceki ertelenmiş bildirim 15.25 saatinde tekrar geldi.

İlk sonuç: Başarısız.

**Tespit edilen hata:**

DEMO modunda günlük hatırlatma saati değiştirildiğinde önceki ertelenmiş bildirimin iptal edilmediği tespit edildi.

**Uygulanan çözüm:**

`lib/ui/patient_page.dart` dosyasında, günlük hatırlatma başarıyla yeniden planlandığında ve saat değişikliği gerçekleştiğinde `cancelSnooze()` metodunun çağrılması sağlandı.

Bu değişiklik ile yeni günlük hatırlatma korunurken önceki ertelenmiş bildirimin iptal edilmesi hedeflendi.

**Düzeltme sonrası tekrar testi:**

- Günlük hatırlatma saati değiştirildi.
- Yeni günlük bildirimin geldiği gözlemlendi.
- Bildirim ertelendi ve günlük hatırlatma saati tekrar değiştirildi.
- Önceki ertelenmiş bildirimin planlanan zamanda gelmediği kullanıcı tarafından doğrulandı.
- Aynı senaryo otomatik regresyon testiyle de doğrulandı.

Nihai sonuç: Başarılı.

### T09 — Eski günlük bildirimin iptalinin tekrar doğrulanması

Düzeltme sonrasında Örnek İlaç A için hatırlatma saati 15.38'den 15.42'ye değiştirildi.

Kullanıcı gözlemine göre eski günlük bildirim gelmedi. Yeni bildirim 15.42'de alındı. Ekran görüntüsünde yeni hatırlatma saati ve 0/4 doz onay durumu görüntülendi.

Sonuç: Başarılı.

## 9. Güvenlik ve Gizlilik

- Bildirim içeriğinde ilaç adı yerine genel hatırlatma mesajı kullanıldı.
- Erteleme işlemi ilaç alım onayı olarak değerlendirilmedi.
- Hatırlatmanın kapatılması ilacın hasta listesinden kaldırılmasına neden olmadı.
- Hatırlatma tercihleri kullanıcı bazında ayrıştırıldı.
- Hatırlatma saati değiştirildiğinde önceki ertelenmiş bildirimin iptal edilmesi sağlandı.
- Mevcut #59 bildirim güvenilirliği kurallarının korunması hedeflendi.
- Uygulama tıbbi doz değişikliği veya tedavi önerisi sunmamaktadır.

## 10. Git ve Sürüm Kontrolü

### 10.1. Geliştirme Commit'i

Commit: `760ce9a`

Commit mesajı:

`feat(reminders): add reminder settings and snooze support (#104)`

| Ölçüm | Değer |
|---|---:|
| Değiştirilen dosya | 10 |
| Eklenen satır | 1037 |
| Silinen satır | 353 |

### 10.2. Düzeltme Commit'i

Commit: `69c0270`

Commit mesajı:

`fix(reminders): cancel stale snooze when reminder time changes (#104)`

| Ölçüm | Değer |
|---|---:|
| Değiştirilen dosya | 2 |
| Eklenen satır | 75 |
| Silinen satır | 0 |

### 10.3. Test Raporu İlk Sürümü

Commit: `fa5ae1c`

Commit mesajı:

`docs: add S6-07 reminder settings test report (#104)`

### 10.4. Kod Geliştirme Commit'lerinin Toplamı

| Ölçüm | Değer |
|---|---:|
| Benzersiz değiştirilen kod ve test dosyası | 10 |
| Commit bazında toplam eklenen satır | 1112 |
| Commit bazında toplam silinen satır | 353 |
| Eklenen regresyon testi | 1 |

Satır değişikliklerine Dart biçimlendirme işlemleri de dahildir. Rapor dosyasının satırları kod geliştirme ölçümlerine dahil edilmemiştir.

Yerel çalışma ortamına ait `analysis_options.yaml` ve `android/gradle.properties` değişiklikleri görev commit'lerine dahil edilmemiştir.

## 11. Sınırlılıklar ve Kalan Doğrulamalar

- Canlı Supabase bağlantısıyla hatırlatma saati güncellemesi henüz doğrulanmamıştır.
- Hatırlatma açma ve kapatma tercihleri yerel olarak saklanmaktadır. Cihazlar arası senkronizasyon doğrulanmamıştır.
- Manuel bildirim testleri Android emülatöründe ve DEMO modunda gerçekleştirilmiştir.
- Fiziksel cihaz testi henüz yapılmamıştır.
- Atlanan iki otomatik testin nedenleri ayrıca incelenmelidir.
- Önceki sprintin bağımlı geliştirmeleri dev branch'ine birleşmeden doğrudan dev hedefli PR açılmamıştır.
- GitHub push, Pull Request ve ekip incelemesi henüz tamamlanmamıştır.

## 12. Genel Sonuç

S6-07 kapsamında hatırlatma saatini değiştirme, 10 dakika erteleme, ilaç bazında hatırlatmayı kapatma ve yeniden açma özellikleri geliştirilmiştir.

Manuel testler sırasında günlük hatırlatma saati değiştirildiğinde eski ertelenmiş bildirimin iptal edilmediği tespit edilmiştir. İlgili hata giderilmiş, otomatik regresyon testi eklenmiş ve Android emülatöründe başarılı tekrar testi gerçekleştirilmiştir.

Güncel otomatik test sonuçları:

- Başarılı: 222
- Başarısız: 0
- Atlanan: 2

Flutter statik analizinde sorun bulunmamıştır. DEMO emülatöründe test edilen hatırlatma senaryoları başarılı sonuçlanmıştır.

Canlı sunucu doğrulaması, bağımlı geliştirmelerin entegrasyonu ve ekip incelemesi tamamlandıktan sonra görevin nihai kabul değerlendirmesi yapılacaktır.
## 13. Teslim Branch'i Son Doğrulaması

- Tarih: 07.12.2026
- Teslim branch'i: merve/s6-07-teslim
- Flutter analyze: No issues found
- Başarılı test: 177
- Başarısız test: 0
- Atlanan test: 2
- Test süresi: 12 saniye
- Göreve ait değiştirilen dosya sayısı: 11
- Dört commit çakışmasız aktarıldı.
- Canlı Supabase testi henüz gerçekleştirilmedi.
- PR hedefi: feature/melike-hasta-ekrani-sunucu
- İnceleyen: Gizem

Önceki entegrasyon branch'inde 222, temiz teslim
branch'inde 177 test başarıyla tamamlanmıştır.
Her iki test çalıştırmasında da başarısız test yoktur.
**Hazırlayan:** Merve Bayraktar

**Tarih:** 07.12.2026