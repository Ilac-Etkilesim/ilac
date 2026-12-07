# Sprint 7 — Sunucu olay kaydı: ciddi etkileşim ve onaylanmayan doz (Ali)

**İlgili Issue:** #71 ([S7-02] Ciddi etkileşim ve onaylanmayan doz için sunucu olay kaydı)
**Teknik gözden geçiren:** Metehan
**Bu kaydı kullanacaklar:** Metehan (#72 zamanlama ve erişim), Eray (#73 FCM gönderimi), Afra (#75 uyarı geçmişi ekranı)
**Dosyalar:**
- `supabase/migrations/20261206_007_alert_events.sql` — migration
- `supabase/tests/alert_events.sql` — senaryo testleri (kendi kurgusal verisiyle çalışır, sonda rollback)

> **Durum: Henüz uygulanmadı — ekip onayı bekleniyor.** 007 `ilac-dev`'e uygulanmadı.
> confirm_dose migration'ından (005; #93 birleşince 006) sonra uygulanır.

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
- `major_interaction:<küçük ilaç satırı id>:<büyük ilaç satırı id>` — iki `patient_medications.id`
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
- Aynı ilaç çifti için olay bir kez yazılır. İlaç pasif yapılıp yeniden etkinleştirilince tekrar yazılmaz. Aynı ilaç listeye yeni bir satır olarak yeniden eklenirse yeni olay yazılır.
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

## ilac-dev'e uygulama (ekip onayından sonra)

1. confirm_dose migration'ının uygulandığını kontrol et.
2. SQL Editor'de `20261206_007_alert_events.sql` dosyasının tamamını çalıştır.
3. `supabase/tests/alert_events.sql` dosyasını çalıştır; sonda `OLAY KAYDI SENARYOLARI GEÇTİ` görünmeli (rollback, veri bırakmaz).

**Geri alma:**
```sql
drop trigger if exists trg_major_interaction_alerts on public.patient_medications;
drop function if exists public.record_major_interaction_alerts();
drop function if exists public.record_unconfirmed_dose_alerts(interval, timestamptz);
drop index if exists public.alerts_caregiver_event_unique;
alter table public.alerts drop column if exists event_key;
```

## Testler

`supabase/tests/alert_events.sql` (CI'daki SQL testleriyle birlikte çalışır):

| Bölüm | Kontrol |
|---|---|
| 1a–1g | Tek ilaçta olay yok · A–B (major) için iki aktif yakına birer satır · iptal/bekleyen bağlantıya yok · metin · moderate, doğrulanmamış, demo kural ve demo ürün olay üretmiyor · yeniden etkinleştirme tekrar yazmıyor · yakını olmayan hastada satır yok |
| 2a–2h | Bekleme süresi dolmadan olay yok, eski günlere dönülmüyor · onay yok ve `skipped` için olay, `taken` için yok · sonradan eklenen ve pasif ilaç sayılmıyor · ikinci çalıştırma tekrar yazmıyor · metin · gece yarısı · bekleme süresi parametresi · negatif süre reddediliyor |
| 3a–3c | İstemci kontrol fonksiyonunu çağıramıyor ve `alerts`'e yazamıyor · yakın yalnız kendine yazılanları görüyor, iptal edilmiş ve ilgisiz kullanıcı hiçbirini görmüyor |
