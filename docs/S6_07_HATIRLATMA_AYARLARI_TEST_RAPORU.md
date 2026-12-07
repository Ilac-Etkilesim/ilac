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
| Commit | 760ce9a |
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
- Kilit ekranında ilaç adının gösterilmemesi kuralı korundu.
- Servis, depolama, bildirim ve kullanıcı arayüzü testleri güncellendi.

## 4. Değiştirilen Dosyalar

| Dosya | Yapılan işlem |
|---|---|
| lib/services/medication_service.dart | Hatırlatma saatinin sunucuda güncellenmesi |
| lib/services/notification_service.dart | Erteleme, bildirim planlama ve iptal kontrolleri |
| lib/services/reminder_storage.dart | Kullanıcı bazında hatırlatma tercihlerinin saklanması |
| lib/ui/patient_page.dart | Hatırlatma ayarlarının hasta ekranına eklenmesi |
| test/medication_service_test.dart | Saat güncelleme ve hata senaryoları |
| test/notification_service_test.dart | Erteleme, gizlilik ve mükerrer bildirim testleri |
| test/reminder_storage_test.dart | Hatırlatma tercihlerinin kalıcılık testleri |
| test/patient_page_test.dart | Hasta ekranı ve doz onayı testleri |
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
| Kilit ekranında ilaç adının gizlenmesi | DEMO testi başarılı |

## 6. Otomatik Test Sonuçları

Test komutları:

- `flutter analyze`
- `flutter test`

| Kontrol | Sonuç |
|---|---|
| Flutter statik analizi | Sorun bulunmadı |
| Başarılı otomatik test | 221 |
| Başarısız otomatik test | 0 |
| Atlanan test | 2 |
| Görevle ilişkili dört test dosyasındaki test sayısı | 65 |
| Git diff kontrolü | Boşluk hatası bulunmadı |

Atlanan iki test başarılı test sayısına dahil edilmemiştir.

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

## 9. Güvenlik ve Gizlilik

- Bildirim içeriğinde ilaç adı yerine genel hatırlatma mesajı kullanıldı.
- Erteleme işlemi ilaç alım onayı olarak değerlendirilmedi.
- Hatırlatmanın kapatılması ilacın hasta listesinden kaldırılmasına neden olmadı.
- Hatırlatma tercihleri kullanıcı bazında ayrıştırıldı.
- Mevcut #59 bildirim güvenilirliği kurallarının korunması hedeflendi.
- Uygulama tıbbi doz değişikliği veya tedavi önerisi sunmamaktadır.

## 10. Git ve Sürüm Kontrolü

Commit: `760ce9a`

Commit mesajı:

`feat(reminders): add reminder settings and snooze support (#104)`

| Ölçüm | Değer |
|---|---:|
| Değiştirilen dosya | 10 |
| Eklenen satır | 1037 |
| Silinen satır | 353 |

Satır değişikliklerine Dart biçimlendirme işlemleri de dahildir.

Yerel çalışma ortamına ait `analysis_options.yaml` ve `android/gradle.properties` değişiklikleri görev commit'ine dahil edilmemiştir.

## 11. Sınırlılıklar ve Kalan Doğrulamalar

- Canlı Supabase bağlantısıyla hatırlatma saati güncellemesi henüz doğrulanmamıştır.
- Hatırlatma açma ve kapatma tercihleri yerel olarak saklanmaktadır. Cihazlar arası senkronizasyon doğrulanmamıştır.
- Manuel bildirim testleri Android emülatöründe ve DEMO modunda gerçekleştirilmiştir.
- Fiziksel cihaz testi henüz yapılmamıştır.
- Ertelenmiş bir bildirim beklerken günlük hatırlatma saatinin tekrar değiştirilmesi ayrıca doğrulanmalıdır.
- Atlanan iki otomatik testin nedenleri ayrıca incelenmelidir.
- Önceki sprintin bağımlı geliştirmeleri dev branch'ine birleşmeden doğrudan dev hedefli PR açılmamıştır.
- GitHub push, Pull Request ve ekip incelemesi henüz tamamlanmamıştır.

## 12. Genel Sonuç

S6-07 kapsamında hatırlatma saatini değiştirme, 10 dakika erteleme, ilaç bazında hatırlatmayı kapatma ve yeniden açma özellikleri geliştirilmiştir.

Otomatik testlerde 221 başarılı sonuç elde edilmiş ve Flutter statik analizinde sorun bulunmamıştır. DEMO emülatör testlerinde temel kullanıcı senaryoları başarılı sonuçlanmıştır.

Canlı sunucu doğrulaması, kalan test senaryoları ve ekip incelemesi tamamlandıktan sonra görevin nihai kabul değerlendirmesi yapılacaktır.

**Hazırlayan:** Merve Bayraktar

**Tarih:** 07.12.2026