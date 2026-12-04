# Yerel Bildirim Güvenilirliği ve Test Raporu

**Sorumlu:** Merve  
**Teknik gözden geçiren:** Eray  
**İlgili görev:** #36 kapsamında geliştirilen zamanlanmış yerel bildirimlerin güvenilirliği  
**Test tarihi:** 04.12.2026

## 1. Amaç

Zamanlanmış yerel ilaç hatırlatmalarının güvenilirliğini artırmak, Android bildirim izinlerini yönetmek, aynı doz için çift bildirim oluşmasını önlemek ve kullanıcı gizliliğini korumak.

## 2. Teknik Uygulama

### 2.1. Yeniden Başlatma Sonrası Bildirimler

AndroidManifest.xml dosyasında aşağıdaki izin ve bileşenlerin mevcut olduğu doğrulanmıştır:

- RECEIVE_BOOT_COMPLETED
- ScheduledNotificationReceiver
- ScheduledNotificationBootReceiver
- ActionBroadcastReceiver

BOOT_COMPLETED olayı üzerinden zamanlanmış bildirimlerin yeniden kurulması desteklenmektedir.

Emülatör yeniden başlatıldıktan sonra bildirim alınmıştır. Uygulamanın yeniden açılmadan bildirimin tetiklendiğine ilişkin son teyit beklenmektedir.

### 2.2. Bildirim İzni Yönetimi

Bildirim izni kontrol edilmekte ve kullanıcı izin vermediğinde hatırlatma oluşturma işlemi sonlandırılmaktadır.

Kullanıcıya aşağıdaki uyarı gösterilmektedir:

> Hatırlatma kurulamadı. Ayarlardan bildirimlere izin verin.

İzin reddedildiğinde başarılı kurulum mesajı gösterilmediği emülatör üzerinde doğrulanmıştır.

### 2.3. Android 12+ Kesin Alarm İzni

Kesin alarm izni mevcut olduğunda exactAllowWhileIdle kullanılmaktadır.

İzin verilmediğinde inexactAllowWhileIdle kullanılarak yaklaşık zamanlı hatırlatma planlanmaktadır.

Kullanıcıya bildirimin gecikebileceğini açıklayan uyarı gösterilmektedir.

Yaklaşık zamanlı planlama ve kullanıcı uyarısı emülatörde doğrulanmıştır. Bildirimin gerçek teslim zamanı Android işletim sisteminin güç ve alarm yönetimine bağlıdır.

### 2.4. Sabit Bildirim Kimlikleri

Her ilaç dozu için sabit bildirim kimliği kullanılmaktadır.

- Günlük bildirim kimliği: 1000 + doz ID
- Ertelenen bildirim kimliği: günlük bildirim ID + 10000

Aynı dozun hatırlatma saati değiştirildiğinde mevcut günlük bildirim aynı kimlik üzerinden güncellenmektedir.

Test sırasında ilk hatırlatma 01:31, ikinci hatırlatma 01:33 olarak ayarlanmıştır. İlk saatte bildirim gelmemiş, ikinci saatte bildirim alınmıştır.

### 2.5. Bildirim Gizliliği

Günlük ve ertelenen bildirimlerin metinlerinden ilaç adı kaldırılmıştır.

Yeni günlük bildirim metni:

> DEMO: İlaç hatırlatma saatiniz geldi. Gerçek ilaç planı değildir.

Yeni ertelenen bildirim metni:

> DEMO: Ertelenen hatırlatma saatiniz geldi. Gerçek ilaç planı değildir.

Bu değişiklik sayesinde ilaç adı hem kilit ekranında hem de normal bildirim ekranında gösterilmemektedir. Uygulama içerisindeki ilaç bilgileri korunmaktadır.

PIN ile kilitlenmiş emülatör ekranında günlük bildirimin ilaç adı içermediği doğrulanmıştır.

## 3. Test Ortamı

- İşletim sistemi: Android 15
- API seviyesi: 35
- Cihaz: Android Studio Medium Phone Emulator
- Emülatör kimliği: emulator-5554
- Saat dilimi: Europe/Istanbul
- Geliştirme ortamı: Flutter / Dart

## 4. Test Sonuçları

| Test | Sonuç |
|---|---|
| Yeniden başlatma sonrası bildirim | Bildirim alındı, son teyit bekleniyor |
| Bildirim izni reddetme | Başarılı |
| Kesin alarm izni reddetme ve alternatif planlama | Başarılı |
| Aynı doz için çift bildirim kontrolü | Başarılı |
| Kilit ekranı gizliliği | Başarılı |
| Flutter kod analizi | Başarılı |
| Otomatik testler | 37/37 başarılı |

## 5. Otomatik Test Çıktıları

flutter analyze

Sonuç: No issues found! (ran in 23.0s)

flutter test

Sonuç: 00:10 +37: All tests passed!

## 6. Test Kanıtları

Emülatör üzerinde aşağıdaki durumlara ilişkin ekran görüntüleri alınmıştır:

- Yeniden başlatma sonrası gelen bildirim
- Bildirim izni isteme ekranı
- Bildirim izni reddedildiğinde gösterilen uyarı
- Kesin alarm izin ekranı
- Yaklaşık zamanlı hatırlatma uyarısı
- Aynı dozun hatırlatma saatinin değiştirilmesi
- Güncellenen saatte gelen bildirim
- Kilit ekranında ilaç adı içermeyen bildirim

## 7. Bilinen Sınırlar

- Fiziksel Android cihaz testi henüz gerçekleştirilmemiştir.
- Üreticiye özel pil optimizasyonları bildirim davranışını etkileyebilir.
- Kesin alarm izni olmadığında bildirimin tam zamanında ulaşması garanti edilmemektedir.
- Yaklaşık zamanlı bildirimin gerçek teslimi ayrıca doğrulanmalıdır.
- Yeniden başlatma testinin son teyidi ve ekran kaydı tamamlanmalıdır.
- Fiziksel cihaz üzerinde kesin doğrulama S4-07 oturumunda gerçekleştirilecektir.
- Uygulama DEMO niteliğindedir ve gerçek ilaç planı değildir.

## 8. Sonuç

Yerel bildirim sisteminin izin yönetimi, alternatif alarm planlaması, sabit bildirim kimlikleri ve bildirim gizliliği incelenmiştir.

İlaç adının bildirim metinlerinden kaldırılmasıyla gizlilik artırılmıştır. Mevcut izin yönetimi ve çift bildirim önleme mekanizmaları emülatör üzerinde test edilmiştir.

Kod analizinde sorun bulunmamış ve mevcut 37 otomatik testin tamamı başarıyla tamamlanmıştır.