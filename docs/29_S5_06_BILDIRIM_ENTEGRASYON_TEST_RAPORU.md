# S5-06 – Yerel Bildirim Entegrasyonu ve Test Raporu

**Sorumlu:** Merve
**Teknik gözden geçiren:** Gizem
**Tarih:** 05.12.2026
**Sprint:** 5

## 1. Amaç

Yerel ilaç hatırlatmalarının hastanın sunucudaki ilaç listesine göre otomatik planlanması ve
bildirime dokunulduğunda ilgili doz kartının açılması amaçlanmıştır.

## 2. Gerçekleştirilen Geliştirmeler

- Sunucudaki aktif ilaçların hatırlatma sistemine bağlanması.
- İlaç ekleme ve pasife alma işlemlerinde yeniden planlama mekanizması.
- Pasife alınan ilaçların hatırlatmalarının iptal edilmesi.
- İlaç saatinin değişmesi durumunda hatırlatmanın güncellenmesi.
- Tekrarlanan bildirimlerin önlenmesi.
- Kullanıcıya özel hatırlatma kayıtlarının saklanması.
- Kararlı bildirim kimliklerinin oluşturulması.
- Bildirime dokunulduğunda ilgili doz kartına yönlendirme.
- İlgili doz kartının mavi çerçeveyle vurgulanması.
- Bildirim içeriğinde ilaç adının gizlenmesi ve hatırlatma saatinin gösterilmesi.
- Oturum kapatma sırasında kullanıcıya ait hatırlatmaların temizlenmesi.
- Yeniden girişte hatırlatma planlamasının etkinleştirilmesi.
- Eş zamanlı bildirim işlemleri için işlem kuyruğunun oluşturulması.

## 3. Eklenen Birim Testleri

| Test dosyası               | Başarılı test |
|----------------------------|--------------:|
| reminder_planner_test.dart |             8 |
| reminder_storage_test.dart |             6 |
| notification_id_test.dart  |             8 |
| Toplam                     |            22 |

## 4. Genel Proje Test Sonuçları

| Kontrol         | Sonuç           |
|-----------------|-----------------|
| Flutter Analyze | No issues found |
| Başarılı test   | 136             |
| Başarısız test  | 0               |
| Atlanan test    | 2               |
| Test süresi     | 17 saniye       |

Test sırasında bağlantı hatası kaydedilmiş ancak bu durum test başarısızlığına neden olmamıştır.

## 5. Emülatör Testleri

| Test senaryosu                                        | Sonuç    |
|-------------------------------------------------------|----------|
| DEMO ilaçların otomatik planlanması                   | Başarılı |
| Tekrarlanan planlama isteği                           | Başarılı |
| Pasif ilacın bekleyen hatırlatmasının kaldırılması    | Başarılı |
| Hatırlatma saatinin değiştirilmesi                    | Başarılı |
| Planlanan bildirimin alınması                         | Başarılı |
| Bildirime dokunulduğunda ilgili doz kartının açılması | Başarılı |
| Doz kartının görsel olarak vurgulanması               | Başarılı |
| Bildirimde saat gösterilmesi                          | Başarılı |
| Kilit ekranında ilaç adının gizlenmesi                | Başarılı |

Bu testler DEMO verileri kullanılarak gerçekleştirilmiştir.

## 6. Kabul Kriterleri

| Kabul kriteri                             | Durum                            |
|-------------------------------------------|----------------------------------|
| Uygulama açılışında otomatik planlama     | Kod hazır, sunucu testi bekliyor |
| İlaç eklenince yeniden planlama           | Kod hazır, sunucu testi bekliyor |
| Pasif ilaç bildiriminin iptali            | DEMO planlama kontrolü başarılı  |
| Bildirime dokununca doz kartının açılması | DEMO testi başarılı              |
| Bildirim gizliliği                        | DEMO testi başarılı              |
| Planlama birim testleri                   | Başarılı                         |
| FCM hazırlık notları                      | Hazırlandı                       |

## 7. Kalan Doğrulamalar ve Riskler

- Gerçek Supabase hesabıyla ilaç ekleme ve pasife alma testi.
- Pasife alınan ilacın planlanan saatinde bildirim gelmediğinin doğrulanması.
- Gerçek sunucu verisiyle bildirime dokunma ve doz kartına yönlendirme testi.
- Uygulama tamamen kapalıyken bildirime dokunma testi.
- Oturum kapatma ve yeniden giriş senaryolarının cihazda doğrulanması.
- Arka plan erteleme işlemlerindeki eş zamanlılık risklerinin kontrolü.
- Bildirim kimliği çakışması riskinin teknik incelemesi.
- Cihaz testlerine ait ekran görüntülerinin teslim kanıtlarına eklenmesi.

## 8. FCM Hazırlığı

FCM entegrasyonu Sprint 7 kapsamına bırakılmıştır. Kurulum ve güvenlik adımları
`28_SPRINT7_FCM_HAZIRLIK_NOTLARI.md` dosyasında belgelenmiştir.

## 9. Sonuç

Yerel bildirim entegrasyonunun temel geliştirmeleri gerçekleştirilmiştir. Statik kod analizi ve
çalıştırılan tüm birim testleri başarılıdır.

DEMO verileriyle bildirim planlama, bildirim gizliliği ve doz kartına yönlendirme doğrulanmıştır.

Görevin bütün kabul kriterlerinin tamamlandığının onaylanabilmesi için gerçek sunucu ve cihaz
testlerinin tamamlanması gerekmektedir.