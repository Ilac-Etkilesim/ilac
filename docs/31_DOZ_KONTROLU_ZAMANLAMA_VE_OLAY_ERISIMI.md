# Sprint 7 — Onaylanmayan doz kontrolünün zamanlanması ve olay erişimi (Metehan)

**İlgili Issue:** #72 ([S7-03] Onaylanmayan doz kontrolünün zamanlanması ve alerts erişim yetkileri)
**Teknik gözden geçiren:** Eray
**Dayandığı iş:** #71 / docs/27 (Ali — olay kaydı ve kontrol fonksiyonu)
**Dosyalar:**
- `supabase/migrations/20261208_009_unconfirmed_dose_schedule.sql` — migration
- `supabase/tests/unconfirmed_dose_schedule.sql` — senaryo testleri (kendi kurgusal verisiyle çalışır, sonda rollback)
- `supabase/ci/supabase_taklit.sql`, `supabase/ci/README.md` — CI için en küçük `pg_cron` taklidi

> **Durum: 8 Aralık 2026'da `ilac-dev`'e uygulandı; görev çalışıyor.** `pg_cron` açıldı, 009
> uygulandı ve takip tablosuna kaydedildi. Ayrıntı aşağıdaki "Sonuç tablosu"nda.
>
> Numara notu: 008, açık bir dalda (`feature/melike-fcm-cihaz-kaydi`, `20261206_008_device_tokens.sql`)
> kullanıldığı için bu migration 009 oldu. Belge numaraları 28–30 da açık dallarda kullanıldığı için 31.

## Ne değişti?

| Konu | Değişiklik |
|---|---|
| Zamanlama | `public.record_unconfirmed_dose_alerts()` (007) pg_cron ile **15 dakikada bir** çalışacak şekilde zamanlandı. Görev adı `onaylanmayan-doz-kontrolu`. |
| Tekrar çalıştırma | Migration aynı adlı görevi önce kaldırıp sonra yeniden kurar; iki kez uygulansa da tek görev kalır. |
| pg_cron yoksa | Migration `pg_cron_bulunamadi` hatasıyla durur. Zamanlama sessizce atlanmaz. Uzantıyı migration açmaz (aşağıya bakın). |
| `alerts` erişimi | **Değişmedi.** Mevcut `alerts_read` politikası ve grant'ler kabul kriterini zaten karşılıyor; yeni test bunu kanıtlıyor (aşağıda inceleme). |
| CI | `supabase_taklit.sql`'e `cron` şeması taklidi eklendi (`cron.job`, `cron.schedule`, `cron.unschedule`). Görev CI'da çalıştırılmaz; yalnız kaydı doğrulanır. |

## Zamanlama ayrıntısı

```sql
select cron.schedule('onaylanmayan-doz-kontrolu', '*/15 * * * *',
  'select public.record_unconfirmed_dose_alerts()');
```

- **Aralık:** 15 dakika (`*/15 * * * *`; dakika alanı olduğu için saat dilimi etkilemez).
- **Bekleme süresi:** 007'deki varsayılan, 60 dakika. Görev parametre vermez.
- **Olay ne zaman yazılır?** Planlanan saatten 60 dakika sonra bekleme süresi dolar; görev en geç
  15 dakika sonra çalıştığı için olay **planlanan saatten 60–75 dakika sonra** yazılır
  (ör. 09:00 dozu için 10:00–10:15 arası). Görevin kendi çalışma süresi buna eklenir.
- **Kaçırılan çalıştırma:** Bir çalıştırma atlanırsa (ör. görev geçici olarak durdu), sonraki çalıştırma
  son tarihi **bugüne** düşen bütün dozları yakalar. Son tarihi önceki güne düşen dozlar geri yazılmaz (007 kararı, docs/27).
- **Tekillik:** Aynı doz aynı yakına bir kez yazılır (`unique (caregiver_id, event_key)`), sık çalışma çoğaltma yapmaz.
- **Kim adına çalışır?** Görev, migration'ı çalıştıran kullanıcı adına kaydedilir (SQL Editor'de `postgres`) ve
  onun yetkisiyle çalışır. `postgres` fonksiyonun sahibi olduğu için çağırabilir. İstemci (`anon`, `authenticated`)
  fonksiyonu çağıramaz (007'deki revoke'lar değişmedi). Görevde gizli değer, anahtar ya da parola yok.

### Neden migration uzantıyı kendisi açmıyor?

- `pg_cron`'u açmak proje düzeyinde bir ayardır; CLAUDE.md gereği ekip onayıyla, bilerek yapılmalı.
- Supabase'in önerdiği yol Dashboard'dur; SQL ile açmanın şema/yetki ayrıntılarından emin değiliz (aşağıda "doğrulanacak").
- Migration uzantıyı bulamazsa açık bir hata verir; böylece "uygulandı ama görev yok" durumu oluşmaz.

### CI'daki taklit neden?

CI düz `postgres:17` imajı kullanıyor, içinde `pg_cron` yok. Seçenekler:

| Seçenek | Sonuç |
|---|---|
| Migration'da `cron` yoksa atla | CI yeşil kalır ama gerçek ortamda da sessizce atlanabilir; kriter 1 test edilemez. **Seçilmedi.** |
| CI imajını `pg_cron`'lu bir imajla değiştirmek | Workflow ve imaj değişikliği; `shared_preload_libraries` ayarı gerekir; kapsam dışı. **Seçilmedi.** |
| Taklit katmanına en küçük `cron` şeması | Migration CI'da gerçekten çalışır; test görev kaydının varlığını, tekilliğini ve istemcinin erişemediğini doğrular. Taklit gerçek Supabase'e hiç uygulanmaz. **Seçildi.** |

Taklit görevi çalıştırmaz; görevin gerçekten 15 dakikada bir çalıştığı yalnızca `ilac-dev`'de `cron.job_run_details` ile görülebilir.

## Erişim (kabul kriteri 2) — inceleme sonucu

001'deki politika (sonradan hiçbir migration değiştirmedi):

```sql
create policy alerts_read on public.alerts
  for select to authenticated using (
    patient_id = auth.uid()
    or (caregiver_id = auth.uid() and public.can_view_patient(patient_id))
  );
```

`can_view_patient()` yakın için **yalnızca `status = 'active'`** bağlantıyı kabul eder ve her sorguda yeniden
değerlendirilir. Bu yüzden izin geri alınınca eski satırlar silinmese de görünmez olur. Grant'ler: `anon`'a hiçbir
yetki yok, `authenticated`'a yalnız `select`. Sıkılaştırma gerekmedi; yetki genişletilmedi.

| Kim | Ne görür? |
|---|---|
| Hasta | Kendi hakkındaki bütün olay satırlarını (yakın sayısı kadar satır; `event_key` aynı) |
| Aktif yakın | Yalnız **kendisine** yazılan ve hastasıyla bağlantısı **hâlâ aktif** olan olayları |
| Aynı hastanın başka aktif yakını | Yalnız kendi satırlarını; diğer yakının satırını görmez |
| İzni geri alınmış yakın (`revoked`) | Hiçbirini — izin geri alınmadan önce yazılmış olanlar dahil |
| Bağlantı satırı silinmiş yakın | Hiçbirini |
| Bekleyen yakın (`pending`) | Hiçbirini (adına satır olsa bile) |
| Başka bir hastanın yakını | Yalnız kendi hastasının olaylarını |
| Bağlantısız kullanıcı, oturum kimliği olmayan istek | Hiçbirini |
| `anon` | Tabloyu okuyamaz (yetki hatası) |
| Hasta veya yakın (yazma) | `insert`, `update`, `delete` yapamaz (yetki hatası); olayları yalnız sunucu yazar |
| İstemci (`anon`, `authenticated`) | `cron` şemasını kullanamaz, görev kuramaz, kontrol fonksiyonunu çağıramaz |

Not: Bağlantı yeniden `active` yapılırsa yakın, eski olayları yeniden görür (politika anlık bağlantı durumuna bakar).
Bu ekipçe istenmeyen bir davranışsa ayrı bir iş olarak ele alınmalı.

## ilac-dev'e uygulama

1. 006 ve 007'nin uygulandığını kontrol et (sıra 006 → 007 → 009).
2. **pg_cron'u aç:** Dashboard → Database → Extensions → `pg_cron` → Enable.
   *ilac-dev'de doğrulanacak:* uzantının hangi şemaya kurulduğu ve `postgres`'in `cron.job` tablosunu okuyup
   `cron.schedule` çağırabildiği. SQL ile açmak (`create extension if not exists pg_cron;`) da mümkün olabilir;
   Supabase'teki tam davranışını denemeden yazmıyoruz.
3. SQL Editor'de `20261208_009_unconfirmed_dose_schedule.sql` dosyasının tamamını çalıştır.
   Çıktıda `onaylanmayan-doz-kontrolu zamanlandı` notu görünmeli.
   Ardından takip tablosuna kaydet (docs/19 §9):
   `insert into supabase_migrations.schema_migrations (version, name) values ('20261208', '009_unconfirmed_dose_schedule');`
   Dosyanın öneki `20261208`, çünkü `20261207` sürümü 008'e (`device_tokens`) ait.
4. `supabase/tests/unconfirmed_dose_schedule.sql` dosyasını çalıştır; sonda
   `DOZ KONTROLÜ ZAMANLAMA VE ERİŞİM SENARYOLARI GEÇTİ` görünmeli (rollback, veri bırakmaz).
   *ilac-dev'de doğrulanacak:* 6a (istemcinin `cron` şemasına yetkisi yok) Supabase'in kendi yetkileriyle de geçmeli;
   geçmezse durum ekibe bildirilir, migration'a sessizce yetki değişikliği eklenmez.
5. Görev kaydı ve çıktısı:

```sql
-- Görev kaydı (tek satır olmalı)
select jobid, jobname, schedule, command, username, active
from cron.job
where jobname = 'onaylanmayan-doz-kontrolu';

-- Son çalıştırmalar (15 dakikada bir satır beklenir; status 'succeeded')
select runid, status, return_message, start_time, end_time
from cron.job_run_details
where jobid = (select jobid from cron.job where jobname = 'onaylanmayan-doz-kontrolu')
order by start_time desc
limit 10;

-- Yazılan olaylar
select kind, count(*), max(created_at)
from public.alerts
where kind = 'unconfirmed_dose'
group by kind;
```

### Sonuç tablosu

**Uygulama durumu:** Uygulandı; görev çalışıyor
**Onay veren / tarih:** Ali (grup mesajı) / 8 Aralık 2026
**Uygulama tarihi:** 8 Aralık 2026
**Uygulayan:** Metehan (Dashboard + SQL Editor)

| Adım | Beklenen | Sonuç | Not |
|---|---|---|---|
| `pg_cron` açıldı | Açık | Evet | Dashboard → Database → Extensions; sürüm 1.6.4, şema `pg_catalog` |
| Ön kontrol: 007'nin kontrol fonksiyonu var | `true` | `true` | |
| 009 çalıştırıldı | Hatasız | Geçti | `Success. No rows returned` |
| Takip tablosu | `('20261208', '009_unconfirmed_dose_schedule')` | Eklendi | |
| `unconfirmed_dose_schedule.sql` | Hatasız, sonda GEÇTİ | Hatasız bitti | Uygulandığı sırada sonuç yalnızca not (`raise notice`) olarak veriliyordu; SQL Editor notu göstermedi, hata da vermedi. 6a–6c (istemcinin `cron` şemasına erişememesi) Supabase'in kendi yetkileriyle de geçti. Test sonradan sonucu tablo olarak da döndürecek şekilde güncellendi. |
| Görev kaydı (`cron.job`) | Tek satır, `*/15 * * * *`, etkin | Geçti | `jobid` 1, kullanıcı `postgres`, komut `select public.record_unconfirmed_dose_alerts()`, `active = true` |
| İlk çalıştırma (`cron.job_run_details`) | `succeeded` | Geçti | 8 Aralık 2026 05:00 UTC, `succeeded`. `return_message` "1 row": sorgunun döndürdüğü satır sayısı, yazılan olay sayısı değil. |

Bakılmadı: görevin yazdığı olay sayısı (`alerts`, `kind = 'unconfirmed_dose'`) ve sonraki çalıştırmalar.

**Geri alma** (yalnız zamanlamayı kaldırır; 007'deki fonksiyon ve olaylar kalır):
```sql
select cron.unschedule(jobid) from cron.job where jobname = 'onaylanmayan-doz-kontrolu';
```
`pg_cron` uzantısını kapatmak ayrı bir karardır; başka görev yoksa ekip onayıyla Dashboard'dan kapatılır.

## Bilinen sınırlar

- **Yeniden etkinleştirilen ilaç:** İlaç pasifken planlanan saat geçer ve hasta ilacı o gün planlanan saatten sonra
  yeniden etkin yaparsa, `created_at` eski kaldığı için o günün dozu için olay yazılır (PR #94 incelemesinde not edildi).
  Etkinleştirme anı şemada tutulmadığı için sütun eklemeden temiz bir çözüm yok; düzeltilmedi.
  Benzer şekilde doz saati, o gün geçmiş bir saate çekilirse o günün dozu için olay hemen yazılabilir.
  Çözüm ihtiyacı olursa `patient_medications`'a bir "etkinleştirme/değişiklik anı" sütunu ayrı bir işte önerilebilir.
- **Olay yazıldıktan sonra izin geri alınırsa** satır silinmez; yalnız yakın göremez. FCM gönderiminde (#73)
  bağlantının gönderim anında hâlâ `active` olduğu ayrıca kontrol edilmeli (docs/27).
- **Gecikme:** Olay planlanan saatten 60–75 dakika sonra yazılır; anlık değildir. Görev çalışmazsa olay yazılmaz;
  `cron.job_run_details` izlenmeli.
- **Taklit:** CI'daki `cron` taklidi görevi çalıştırmaz. Yeşil CI, `ilac-dev`'deki görev çıktısının yerini tutmaz.
- Olay metni yalnızca uygulamada doz onayı kaydedilmediğini gösterir; ilacın alınıp alınmadığına dair bir sonuç değildir.

## Testler

`supabase/tests/unconfirmed_dose_schedule.sql` (CI'daki SQL testleriyle birlikte çalışır):

| Bölüm | Kontrol |
|---|---|
| 1a–1c | `onaylanmayan-doz-kontrolu` adlı yalnızca bir görev var · zamanlama `*/15 * * * *`, komut kontrol fonksiyonu, etkin · görevin kullanıcısı fonksiyonu çağırabiliyor, komut geçerli SQL |
| 2 | Kurulum: olayları 007'deki kontrol fonksiyonu yazar; politikayı yazandan bağımsız sınamak için bekleyen, başka hastanın ve bağlantısız yakına elle satır eklenir |
| 3a–3g | Hasta kendi olaylarının hepsini görüyor · başka hasta görmüyor · aktif yakın yalnız kendi satırını görüyor · bekleyen yakın, başka hastanın yakını, bağlantısız kullanıcı ve kimliksiz istek görmüyor |
| 4a–4e | İzin geri alınınca yeni olay yazılmıyor · geri alınan ve bağlantısı silinen yakın **eski** olayları da görmüyor · aktif yakın ve hasta görmeye devam ediyor |
| 5a–5d | `anon`'un `alerts` üzerinde hiçbir yetkisi yok · `authenticated` yalnız `select` · RLS açık · hasta olayı değiştiremiyor/silemiyor |
| 6a–6c | `anon`/`authenticated` `cron` şemasını kullanamıyor, `cron.job`'u okuyamıyor, görev kuramıyor, kontrol fonksiyonunu çağıramıyor |

Yerelde ayrıca 009 iki kez art arda uygulandı; test tek görev kaldığını doğruladı.
