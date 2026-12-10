# Sprint 7 — Sunucu olay kaydı: ciddi etkileşim ve onaylanmayan doz (Ali)

**İlgili Issue:** #71 ([S7-02] Ciddi etkileşim ve onaylanmayan doz için sunucu olay kaydı)
**Teknik gözden geçiren:** Metehan
**Bu kaydı kullanacaklar:** Metehan (#72 zamanlama ve erişim), Eray (#73 FCM gönderimi), Afra (#75 uyarı geçmişi ekranı)
**Dosyalar:**
- `supabase/migrations/20261206_007_alert_events.sql` — migration
- `supabase/tests/alert_events.sql` — senaryo testleri (kendi kurgusal verisiyle çalışır, sonda rollback)

> **Durum: 6 Aralık 2026'da `ilac-dev`'e uygulandı; test geçti.**
> 007, ekip onayıyla SQL Editor'den, confirm_dose migration'ından (006) sonra uygulandı ve
> takip tablosuna kaydedildi. Ayrıntı aşağıdaki "Sonuç tablosu"nda. Zamanlama (009) #72'de.

## Ne değişti?

| Konu | Değişiklik |
|---|---|
| `alerts.event_key` | Yeni sütun. Olayın kimliği; aynı olay aynı yakına bir kez yazılır (`unique (caregiver_id, event_key)`). Anahtarsız yazılan satır (elle eklenen deneme olayı) kendine özgü bir `elle:…` anahtarı alır. |
| Ciddi etkileşim olayı | `patient_medications`'a ilaç eklenince ya da pasif ilaç yeniden etkin yapılınca tetikleyici (`trg_major_interaction_alerts`) çalışır. Listedeki başka bir aktif ilaçla **doğrulanmış, kaynaklı ve şiddeti `major`** bir kural varsa olay yazar. |
| Onaylanmayan doz olayı | Yeni `public.record_unconfirmed_dose_alerts(p_grace interval default '60 minutes')`. Zamanlanmış görevle çağrılacak (#72). Planlanan saatten `p_grace` kadar sonra o günün dozu için `taken` kaydı yoksa olay yazar. |
| Yetki | İstemci (`anon`, `authenticated`) `alerts`'e yazamaz ve kontrol fonksiyonunu çağıramaz. Tetikleyici olayı sunucu adına yazar. Okuma politikası (`alerts_read`) değişmedi. |

## Olay sözleşmesi (#72, #73, #75 için)

Her olay, hastanın **aktif** bağlantılı her yakını için ayrı bir satırdır (`alerts.caregiver_id` zorunlu olduğu için). Aktif yakını olmayan hasta için satır yazılmaz; `pending` ve `revoked` bağlantılara olay gitmez.

| Sütun | Açıklama |
|---|---|
| `id` | Satır kimliği (yakın başına ayrı) |
| `patient_id` | Hasta |
| `caregiver_id` | Olayın gittiği yakın |
| `kind` | `major_interaction` veya `unconfirmed_dose` |
| `safe_message` | Ekranda ve bildirimde gösterilecek Türkçe metin, `DEMO ·` ile başlar |
| `event_key` | Olayın kimliği (aynı olayın bütün yakınlardaki satırlarında aynı) |
| `created_at` | Olayın yazıldığı an |

`event_key` biçimi:
- `major_interaction:<küçük ilaç satırı id>:<büyük ilaç satırı id>` — iki `patient_medications.id` (007). **015 uygulanınca** `major_interaction:<hasta id>:<küçük GTIN>:<büyük GTIN>:<gün>` olur (gün `YYYY-MM-DD`, Türkiye saati); bkz. aşağıdaki "015" bölümü.
- `unconfirmed_dose:<ilaç satırı id>:<gün>` — gün `YYYY-MM-DD`, Türkiye saati

Örnek metinler:
- `DEMO · Ciddi etkileşim kaydı: KLAROLİD 250 MG FİLM KAPLI TABLET, 14 ADET listeye eklendi. Listedeki EZESIM 10/10 MG FILM KAPLI TABLET, 28 ADET ile birlikte kullanımı kaynakta ciddi etkileşim olarak geçiyor. Eczacınıza veya hekiminize danışın.`
- `DEMO · Doz onayı henüz kaydedilmedi: EZESIM 10/10 MG FILM KAPLI TABLET, 28 ADET (1x1), planlanan saat 09:00. Bu kayıt yalnızca uygulamada onay verilmediğini gösterir.`

Metinlerde tedavi talimatı, "güvenli" ya da "alınmadı" yok (CLAUDE.md).

**Afra (#75) için not:** Hasta `alerts_read` ile kendi olaylarını görür; iki yakını varsa aynı olay iki satır olarak gelir. Hasta ekranında `event_key`'e göre tekilleştirmek yeterli.

**Eray (#73) için not:** Gönderim satır başınadır (her satır tek yakın). Yeni satır `alerts` insert'inden yakalanabilir (Database Webhook ya da tetikleyici). Gönderim anında bağlantının hâlâ `active` olduğu ayrıca kontrol edilmeli; olay yazıldıktan sonra izin geri alınmış olabilir.

## Kurallar ve kararlar

Ekipçe onaylanması gerekenler **kalın**.

- **Yalnız `major` kurallar olay üretir.** Kural `is_verified = true` ve `is_demo = false` olmalı (check_drug_risk() ile aynı). Demo ürünler hariç. `moderate` ve `minor` olay üretmez.
- **Varsayılan bekleme süresi 60 dakika.** Zamanlanmış görev farklı bir değer verebilir: `record_unconfirmed_dose_alerts(interval '30 minutes')`.
- **`skipped` onay sayılmaz.** Hasta "İçtim" demediyse doz onaylanmamış kabul edilir; metin yine "alımı onaylanmadı" çizgisinde kalır.
- Aynı ilaç çifti için olay bir kez yazılır. İlaç pasif yapılıp yeniden etkinleştirilince tekrar yazılmaz. Aynı ilaç listeye yeni bir satır olarak yeniden eklenirse yeni olay yazılır (007; **015 ile olay ürün çifti için günde bir kez yazılır**, başka gün yeniden etkinleştirme de yeniden yazar; aşağıya bakın).
- İlaç, planlanan saatten sonra eklendiyse o günün dozu sayılmaz.
- Son tarihi gece yarısını geçen doz (ör. 23:30 dozu, 60 dk bekleme) ertesi gün yakalanır. Daha eski günlere geri dönülmez: kontrol bir gün hiç çalışmadıysa o günün olayları sonradan yazılmaz.
- Olay yazıldıktan sonra yakının izni geri alınırsa olay silinmez, ama `alerts_read` (`can_view_patient`) nedeniyle yakın artık göremez (docs/10).

## Zamanlama (#72, Metehan)

Bu migration yalnız fonksiyonu ekler, zamanlamaz. Örnek (pg_cron, **ekip onayıyla**):

```sql
select cron.schedule('onaylanmayan-doz-kontrolu', '*/15 * * * *',
  $$select public.record_unconfirmed_dose_alerts()$$);
```

Görev 15 dakikada bir çalışırsa olay, bekleme süresi dolduktan sonra en geç 15 dakika içinde yazılır. Aynı doz tekrar yazılmadığı için görevin sık çalışması sorun değil.

## ilac-dev'e uygulama

1. confirm_dose migration'ının (006) uygulandığını kontrol et:
   `select to_regprocedure('public.confirm_dose(uuid,date)') is not null;` → `true`
2. SQL Editor'de `20261206_007_alert_events.sql` dosyasının tamamını çalıştır.
3. Takip tablosuna kaydet (docs/19 §9'daki yöntemle aynı):
   `insert into supabase_migrations.schema_migrations (version, name) values ('20261206', '007_alert_events');`
4. `supabase/tests/alert_events.sql` dosyasını çalıştır; sonda `OLAY KAYDI SENARYOLARI GEÇTİ` görünmeli (rollback, veri bırakmaz).

> **008 için not:** `20261206_008_device_tokens.sql` de `20261206` önekli. Takip tablosunda bu
> sürüm 007'ye ait olduğu için 008 kaydedilirken farklı bir sürüm numarası gerekir.

### Sonuç tablosu

**Uygulama durumu:** Uygulandı; test geçti
**Onay veren / tarih:** Ekip (grup mesajı) / 6 Aralık 2026
**Uygulama tarihi:** 6 Aralık 2026
**Uygulayan:** Ali (SQL Editor)

| Adım | Beklenen | Sonuç | Not |
|---|---|---|---|
| Uygulama öncesi | 006 uygulanmış | Geçti | Takip tablosunda 001–006 kayıtlı; `confirm_dose` mevcut (Metehan, #64) |
| 007 çalıştırıldı | Hatasız | Geçti | `alerts.event_key`, `trg_major_interaction_alerts`, `record_unconfirmed_dose_alerts()` mevcut; `authenticated` fonksiyonu çağıramıyor |
| Takip tablosu | `('20261206', '007_alert_events')` | Eklendi | |
| `alert_events.sql` | `OLAY KAYDI SENARYOLARI GEÇTİ` | Geçti | Rollback; test verisi kalmadı (test kullanıcısı ve ürünü 0) |

**Geri alma:**
```sql
drop trigger if exists trg_major_interaction_alerts on public.patient_medications;
drop function if exists public.record_major_interaction_alerts();
drop function if exists public.record_unconfirmed_dose_alerts(interval, timestamptz);
drop index if exists public.alerts_caregiver_event_unique;
alter table public.alerts drop column if exists event_key;
delete from supabase_migrations.schema_migrations where version = '20261206' and name = '007_alert_events';
```

## Testler

`supabase/tests/alert_events.sql` (CI'daki SQL testleriyle birlikte çalışır):

| Bölüm | Kontrol |
|---|---|
| 1a–1g | Tek ilaçta olay yok · A–B (major) için iki aktif yakına birer satır · iptal/bekleyen bağlantıya yok · metin · moderate, doğrulanmamış, demo kural ve demo ürün olay üretmiyor · yeniden etkinleştirme tekrar yazmıyor · yakını olmayan hastada satır yok |
| 2a–2h | Bekleme süresi dolmadan olay yok, eski günlere dönülmüyor · onay yok ve `skipped` için olay, `taken` için yok · sonradan eklenen ve pasif ilaç sayılmıyor · ikinci çalıştırma tekrar yazmıyor · metin · gece yarısı · bekleme süresi parametresi · negatif süre reddediliyor |
| 3a–3c | İstemci kontrol fonksiyonunu çağıramıyor ve `alerts`'e yazamıyor · yakın yalnız kendine yazılanları görüyor, iptal edilmiş ve ilgisiz kullanıcı hiçbirini görmüyor |

## 015 — Ciddi etkileşim olayı: ürün çifti için günde tek kayıt (#62 çoklu doz, #112)

**Dosyalar:**
- `supabase/migrations/20261214_015_major_interaction_product_pair.sql` — yalnız `record_major_interaction_alerts()` fonksiyonunu yeniden tanımlar (`create or replace`, tekrar çalıştırılabilir); tetikleyici aynen kalır
- `supabase/tests/major_interaction_product_pair.sql` — senaryo testleri (kurgusal veri, sonda rollback)

> **Durum: ilac-dev'e uygulandı (10 Aralık 2026); `major_interaction_product_pair.sql` testi geçti.** Ayrıntı aşağıdaki sonuç tablosunda.

### Sorun

#112 ile aynı ürünün 1–3 doz saati ayrı `patient_medications` satırları olarak, tek bir çok satırlı INSERT ile eklenir. 007'deki anahtar ilaç **satırı** çifti başına olduğu için:

- Listede Y varken X üç doz saatiyle eklenince aynı ürün çifti için her yakına **3 olay** yazılıyordu (Y'nin de 3 satırı varsa 9). Her olay 014 ile ayrı bir FCM bildirimine dönüşür. Yerel denemede 015 öncesi iki aktif yakınlı hastada 6 satır (yakın başına 3) görüldü.
- Karşılaştırılan "diğer" satır aynı ürünün kardeş satırı olabiliyordu. İki etken maddesi arasında `major` kural olan bir ürün kendisiyle olay üretebilirdi.

### Yeni anahtar

`major_interaction:<hasta id>:<küçük GTIN>:<büyük GTIN>:<gün>`

- Gün, olayın yazıldığı anın Türkiye günüdür: `(now() at time zone 'Europe/Istanbul')::date`, `YYYY-MM-DD` biçiminde (`to_char` ile; DateStyle ayarından bağımsız). `record_unconfirmed_dose_alerts()` ve `confirm_dose()` ile aynı gün tanımı.

- Aynı ürünün satırları birbirine karşı denenmez (`diger.product_gtin <> new.product_gtin`).
- `distinct on (caregiver_id, diger.product_gtin)`: bir çalıştırmada hasta, yeni ürün ve gün sabit olduğundan anahtarı yalnız diğer ürün belirler; tek INSERT aynı anahtarı aynı yakına iki kez önermez.
- Eşleşme kuralları değişmedi: doğrulanmış, demo olmayan, şiddeti `major` kural; demo ürün hariç; yalnız aktif yakın bağlantıları; metin aynı (DEMO etiketli).
- `unconfirmed_dose` anahtarı değişmedi.
- Anahtarı ayrıştıran yer yok: uygulama (`AlertService.dedupeEvents`) yalnız hasta + `event_key` eşitliğine bakar; 014 (`alert_deliveries`) ve `send-alert-push` anahtarı kullanmaz.

### Davranış (ekip kararı, #128 incelemesi)

Yakına aynı hasta için aynı ürün çifti **günde (Türkiye günü) bir kez** bildirilir. "Ürün çifti için ömür boyu bir kez" seçeneği incelemede reddedildi: ürün başka bir gün yeniden eklenirse yakın yeniden bilgilendirilmeli.

| Durum | 007 | 015 |
|---|---|---|
| Ürün çok dozlu eklenir (tek INSERT, hep aynı gün) | Doz satırı başına olay | Tek olay |
| Aynı gün sil/pasif yap + yeni satırla yeniden ekle | Yeni olay | Yeni olay yok (tek olayda birleşir) |
| Başka bir gün yeni satırla yeniden ekle | Yeni olay | Yeni olay |
| Aynı gün pasif → aktif | Yeni olay yok | Yeni olay yok |
| **Başka bir gün pasif → aktif** | Yeni olay yok (satır çifti anahtarı aynı) | **Yeni olay** |

Son satır kararın bilinen sonucudur: 007'de pasif satırın yeniden etkin yapılması hiç tekrar yazmıyordu; 015'te daha sonraki bir günde yapılırsa yakın yeniden bilgilendirilir.

### Bilinen sınır: eski satırlar

015'ten önce yazılmış olaylar eski satır çifti anahtarlarını korur, yeniden yazılmaz. Bu yüzden 015'ten önce olay yazılmış bir çift için, sonradan bir satır eklenir ya da pasif satır yeniden etkin yapılırsa, eski olayla **aynı gün içinde bile** yeni anahtarla bir kez daha olay (ve bildirim) yazılabilir. Aynı gün içindeki sonraki eklemelerde tekrar yazılmaz.

### ilac-dev'e uygulama (ekip onayıyla)

1. 007'nin uygulandığını ve 015'in henüz kaydedilmediğini kontrol et:
   ```sql
   select version, name from supabase_migrations.schema_migrations
   where version in ('20261206', '20261214') order by version;
   ```
   Yalnız `('20261206', '007_alert_events')` görünmeli.
2. SQL Editor'de `20261214_015_major_interaction_product_pair.sql` dosyasının tamamını çalıştır.
3. Takip tablosuna kaydet:
   `insert into supabase_migrations.schema_migrations (version, name) values ('20261214', '015_major_interaction_product_pair');`
4. `supabase/tests/major_interaction_product_pair.sql` dosyasını çalıştır; sonda `ÜRÜN ÇİFTİ OLAY SENARYOLARI GEÇTİ` satırı görünmeli (rollback, veri bırakmaz). `supabase/tests/alert_events.sql` de yeni anahtarla güncellendi; o da `OLAY KAYDI SENARYOLARI GEÇTİ` vermeli.

**Geri alma:** `20261206_007_alert_events.sql` dosyasındaki `create or replace function public.record_major_interaction_alerts() … $$;` tanımını ve ardından gelen `revoke` satırını SQL Editor'de yeniden çalıştır (tetikleyici aynı kaldığı için başka adım gerekmez), sonra:
```sql
delete from supabase_migrations.schema_migrations where version = '20261214' and name = '015_major_interaction_product_pair';
```
015 süresince yeni anahtarla yazılmış olaylar silinmez; geri alındıktan sonra aynı çift eski anahtarla bir kez daha yazılabilir.

### Testler

`supabase/tests/major_interaction_product_pair.sql`:

| Bölüm | Kontrol |
|---|---|
| a, d | Listede Y varken X üç doz saatiyle tek INSERT'te eklenince yakın başına 1 olay · iki aktif yakına birer, iptal/bekleyen bağlantıya yok · metin |
| b | X'in sonradan eklenen 4. doz saati yeni olay yazmıyor |
| c | Y 2 satır + X 3 satır (ayrı INSERT'lerde ve tek INSERT'te) için 1 olay |
| e | Kendi iki etken maddesi arasında `major` kural olan ürün kendisiyle olay üretmiyor |
| f | X ile etkileşen üçüncü ürün Z ayrı anahtarla ayrı olay üretiyor |
| g | Demo ürün, doğrulanmamış, `moderate` ve demo kural olay üretmiyor |
| h | Aynı gün: pasif → aktif ve ürünü yeni satırla yeniden ekleme yeni olay yazmıyor · başka gün (var olan olayın gün eki düne çekilerek): yeniden ekleme ve yeniden etkinleştirme aktif yakın başına birer yeni olay yazıyor, dünkü olay yerinde kalıyor |
| Erişim | İstemci fonksiyonu çağıramıyor; fonksiyon security definer; tetikleyici yerinde |

### Sonuç tablosu

**Uygulama durumu:** Uygulandı; ürün çifti testi geçti
**Onay veren / tarih:** Ali (#128 incelemesi ve onayı) / 9 Aralık 2026
**Uygulama tarihi:** 10 Aralık 2026 (aşağıdaki nota bakın)
**Uygulayan:** Metehan (SQL Editor)

| Adım | Beklenen | Sonuç | Not |
|---|---|---|---|
| Uygulama öncesi | 007 kayıtlı, 015 kayıtlı değil | Beklenenden farklı | `20261214` satırı takip tablosunda zaten vardı. İlk kimin ve ne zaman uyguladığı doğrulanmadı. |
| 015 çalıştırıldı | Hatasız | Geçti | `Success. No rows returned`. Dosya `create or replace` olduğu için ikinci kez çalıştırmak zararsız. |
| Takip tablosu | `('20261214', '015_major_interaction_product_pair')` | Kayıtlı | Yeniden ekleme `23505 duplicate key` verdi; satır önceden vardı, ek kayıt yapılmadı. |
| `major_interaction_product_pair.sql` | `ÜRÜN ÇİFTİ OLAY SENARYOLARI GEÇTİ` | Geçti | 10 Aralık 2026 |
| `alert_events.sql` | `OLAY KAYDI SENARYOLARI GEÇTİ` | Geçti | 10 Aralık 2026'da, 016 uygulandıktan sonra ilac-dev'de çalıştırıldı. Rollback. |

**Bakılmayanlar:** Gerçek gün değişimi ve gece yarısı sınırı (testte gün, kayıtlı anahtarın tarihi düne çekilerek taklit ediliyor). Gerçek hesapla çok dozlu ilaç ekleyip yakına tek bildirim gittiğinin canlı denemesi; 014'ün zamanlayıcısı açılınca yapılabilir.
