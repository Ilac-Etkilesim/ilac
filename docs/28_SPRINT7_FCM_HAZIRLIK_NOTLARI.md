# Sprint 7 – Firebase Cloud Messaging (FCM) Hazırlık Notları

**İlgili görev:** S5-06
**Sorumlu:** Merve
**Teknik gözden geçiren:** Gizem
**Tarih:** 05.12.2026

## 1. Amaç

Hastanın ilaç kullanım durumuna ilişkin gerekli bildirimlerin, Sprint 7 kapsamında Firebase Cloud
Messaging (FCM) kullanılarak yakınına iletilmesi planlanmaktadır.

Sprint 5 kapsamında yalnızca yerel ilaç hatırlatmaları geliştirilmiştir. FCM entegrasyonu bu görevin
kapsamı dışındadır.

## 2. Sprint 7 Kurulum Adımları

- Firebase projesinin oluşturulması.
- Flutter uygulamasının Android paket kimliğiyle Firebase'e kaydedilmesi.
- FlutterFire CLI ile Firebase yapılandırmasının gerçekleştirilmesi.
- `firebase_core` ve `firebase_messaging` paketlerinin eklenmesi.
- Firebase servisinin uygulama başlangıcında başlatılması.
- Bildirim izinlerinin kontrol edilmesi.
- Cihaza ait FCM token bilgisinin alınması.
- Token bilgilerinin Supabase üzerinde kullanıcı ve cihaz ile ilişkilendirilmesi.
- Token yenileme ve oturum kapatma işlemlerinin yönetilmesi.
- Güvenilir sunucu ortamından FCM HTTP v1 API kullanılarak bildirim gönderilmesi.

## 3. Önerilen Bildirim Akışı

1. Hastanın ilaç kullanım durumu sunucuda değerlendirilir.
2. Bildirim gerektiren durum tespit edilir.
3. Hastanın yetkilendirilmiş yakını belirlenir.
4. Yakının cihazına ait geçerli FCM token bilgisi alınır.
5. Sunucu üzerinden FCM bildirimi gönderilir.
6. Yakının cihazında bildirim görüntülenir.

## 4. Güvenlik ve Gizlilik

- Firebase sunucu kimlik bilgileri mobil uygulama içerisinde saklanmamalıdır.
- Token kayıtları Supabase RLS politikalarıyla korunmalıdır.
- Yalnızca yetkilendirilmiş hasta-yakın ilişkileri üzerinden bildirim gönderilmelidir.
- Kilit ekranında ilaç adı ve hassas sağlık bilgileri gösterilmemelidir.
- Oturum kapatıldığında ilgili cihazın kullanıcıyla olan token ilişkisi kaldırılmalıdır.
- Tekrarlanan bildirimlerin önlenmesi için sunucu tarafında kontrol mekanizması oluşturulmalıdır.

## 5. Sprint 7 Test Planı

- Bildirim izni verildiğinde ve reddedildiğinde uygulama davranışı.
- FCM token oluşturma ve yenileme.
- Uygulama ön plandayken bildirim alma.
- Uygulama arka plandayken bildirim alma.
- Uygulama kapalıyken bildirim alma.
- Bildirime dokunulduğunda ilgili ekranın açılması.
- Yetkisiz kullanıcılara bildirim gönderilmemesi.
- Oturum kapatıldıktan sonra eski hesaba ait bildirimlerin engellenmesi.
- Kilit ekranında hassas bilgilerin gizlenmesi.
- Yerel bildirimlerle FCM bildirimlerinin çakışmaması.

## 6. Mevcut Durum

FCM entegrasyonu gerçekleştirilmemiştir. Bu doküman Sprint 7 geliştirmeleri için hazırlık
niteliğindedir.

Sprint 5 kapsamında geliştirilen yerel bildirim planlama sistemi korunacaktır. Firebase
yapılandırması, sunucu tarafı bildirim mekanizması ve token yönetimi Sprint 7 kapsamında
gerçekleştirilecektir.