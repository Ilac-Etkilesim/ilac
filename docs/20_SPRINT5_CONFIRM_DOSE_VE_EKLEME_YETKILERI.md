# Sprint 5 — `confirm_dose()` ve hasta ilaç ekleme yetkileri (Metehan)

**İlgili Issue:** #64 ([S5-05] Hasta verisi için sunucu tarafı)
**Bu fonksiyonu kullanacaklar:** Melike (#61), Gizem (#62)
**Teknik gözden geçiren:** Eray
**Dosyalar:**
- `supabase/migrations/20261205_006_confirm_dose.sql` — migration (001 ve 002'den sonra; 003 ve 004'e bağımlı değil, olsalar da olmasalar da çalışır)
- `supabase/tests/confirm_dose.sql` — senaryo testleri (kendi kendini geri alır; 003 uygulanmış olsa da olmasa da çalışır)

> **Durum: 6 Aralık 2026'da `ilac-dev`'e uygulandı; iki kullanıcılı kontrol geçti.**
> 006 migration'ı ekip onayıyla `ilac-dev` projesine SQL Editor'den uygulandı, takip
> tablosuna kaydedildi ve `confirm_dose.sql` orada da geçti. Ayrıntı aşağıdaki
> "Sonuç tablosu"nda. `rls_scenarios.sql` ve iki kullanıcılı kontrol (SQL Editor, veritabanı
> düzeyinde) de geçti. `catalog_rls.sql` ve `catalog_lookup.sql` 006 sonrası henüz çalıştırılmadı.
>
> Uygulama öncesinde `ilac-dev`'de 001, 002, 003, 004 ve 005 takip tablosunda kayıtlıydı
> (004 `catalog_lookup` fonksiyonu da mevcuttu). Supabase GitHub entegrasyonu bağlı değil
> (docs/19 §7); migration'lar elle uygulanıyor.

## Ne değişti?

| Konu | Değişiklik |
|---|---|
| Doz onayı | Yeni `public.confirm_dose(p_patient_medication_id uuid, p_scheduled_date date default null)` fonksiyonu. Hasta yalnızca **kendi**, **aktif** ilacının **bugünkü** dozunu onaylar. Aynı doz iki kez gönderilirse ikinci satır açılmaz, hata da verilmez; mevcut kayıt döner. |
| `patient_medications` ekleme | Insert yetkisi tablo genelinden sütun bazına indirildi: `patient_id, product_gtin, dose_label, scheduled_time, active`. `id` ve `created_at` artık sunucu tarafından atanıyor (client `created_at`'i geriye tarihleyemez). Yalnızca daraltma; yeni erişim açılmadı. |
| Yakın tarafı | **Dokunulmadı.** `caregiver_links`, `alerts`, `can_view_patient()` ve yakın okuma politikaları aynen duruyor (Sprint 6). Test dosyası yakının okuma yetkisinin değişmediğini ayrıca kontrol ediyor. |

## Mevcut `patient_medications` yetkileri — inceleme sonucu

Kabul kriteri: "hasta yalnızca kendi satırını ekler / pasif yapar". 001 + 002 sonrası durum:

| Kural | Nerede | Yeterli mi? |
|---|---|---|
| Insert: `with check (patient_id = auth.uid())` | 001, `patient_medications_insert_own` | Evet — başka hasta adına ekleme RLS hatası verir |
| Update: `using / with check (patient_id = auth.uid())` | 001, `patient_medications_update_own` | Evet — başkasının satırı görünmez, 0 satır güncellenir |
| Update sütunları: `active, dose_label, scheduled_time` | 002 (#15) | Evet — `patient_id` / `product_gtin` değiştirilemez |
| Silme: politika da yetki de yok | 001 | Evet — sert silme yok, pasif yapma `active = false` ile |
| Insert sütunları | 001: tüm sütunlar | **Eksikti** — `created_at` ve `id` client'tan yazılabiliyordu. 006 ile düzeltildi. |

Pasif yapma için yeni bir şey gerekmedi: `update patient_medications set active = false where id = ...` zaten yalnızca kendi satırında çalışıyor.

## Tasarım kararları

**Neden `scheduled_at` değil `p_scheduled_date date`?**
Issue'da parametre `scheduled_at` olarak geçiyordu. Ancak `dose_events` tablosunda zaman damgası değil `scheduled_date` (date) sütunu var ve tekillik `unique (patient_medication_id, scheduled_date)` üzerinden. Her `patient_medications` satırının tek bir `scheduled_time`'ı olduğu için "bir doz" = (ilaç satırı, gün). Client'tan `timestamptz` alsaydık hangi saat dilimine göre güne çevrileceği belirsiz kalırdı; 002'deki politikalar Türkiye saatiyle "bugün"ü kullanıyor. Parametre verilmezse (null) Türkiye saatiyle bugün kabul edilir.

**Neden `security invoker`?**
Gereken her yetki çağıran hastada zaten var (`dose_events` için insert + `update (status)` + select, `patient_medications` için select; politikalar "kendi + bugün"). Invoker olduğu için fonksiyon RLS'i atlayamaz: fonksiyondaki sahiplik kontrolü bir gün yanlış yazılsa bile politikalar ve `validate_dose_owner()` trigger'ı başkası adına ya da geçmiş güne yazmayı yine engeller. `search_path` yine de sabitlendi. `security definer` gerekmedi.

**Idempotentlik nasıl sağlanıyor?**
`insert ... on conflict (patient_medication_id, scheduled_date) do update set status = 'taken' where status is distinct from 'taken'` tek bir SQL ifadesi. Aynı doz iki kez (hatta neredeyse aynı anda) gelirse mevcut unique kısıtı ikinci satırı engeller, `on conflict` da hatayı yutar. Satır zaten `taken` ise hiçbir şey yazılmaz (`updated_at` değişmez); `skipped` ise aynı satır `taken` yapılır (002'deki "aynı gün düzeltme" kararı, `updated_at` trigger'ı işaretler).

**Neden "yok" ve "başkasının" aynı hata?**
Aktif yakın RLS sayesinde hastanın ilacını görebiliyor; fonksiyon bu yüzden ayrıca `patient_id = auth.uid()` arıyor. Bulunamayan ve başkasına ait kayıt aynı `ilac_bulunamadi` hatasını veriyor, böylece başka kayıtların varlığı sızmıyor.

## Flutter tarafı için fonksiyon sözleşmesi (#61, #62)

```dart
final res = await supabase.rpc('confirm_dose', params: {
  'p_patient_medication_id': medicationId, // patient_medications.id (uuid)
  // 'p_scheduled_date': '2026-12-05',      // isteğe bağlı; verilmezse bugün (TR saati)
});
// res bir Map: res['result'], res['dose_event_id'], ...
```

**Parametreler**

| Ad | Tip | Zorunlu | Açıklama |
|---|---|---|---|
| `p_patient_medication_id` | uuid | Evet | Onaylanan ilacın `patient_medications.id` değeri |
| `p_scheduled_date` | date (`YYYY-MM-DD`) | Hayır | Dozun günü. Yalnızca bugün (Türkiye saati) kabul edilir. Boş bırakmak önerilir; cihaz saatine güvenmemek için sunucu bugünü kendisi hesaplar. |

**Başarılı dönüş (jsonb)**

| Alan | Örnek | Açıklama |
|---|---|---|
| `result` | `kaydedildi` / `zaten_kayitli` / `guncellendi` | İlk onay / aynı doz daha önce onaylanmış (hiçbir şey yazılmadı) / bugün `skipped` olan kayıt `taken` yapıldı |
| `dose_event_id` | uuid | `dose_events.id` — tekrar gönderimde aynı değer döner |
| `patient_medication_id` | uuid | Gönderilen ilaç kimliği |
| `scheduled_date` | `2026-12-05` | Dozun günü |
| `dose_status` | `taken` | Her başarılı çağrıdan sonra `taken` |
| `confirmed_at` | timestamptz | İlk onay zamanı (tekrar gönderimde değişmez) |
| `updated_at` | timestamptz / null | Kayıt sonradan değiştiyse dolu (yakın tarafı "sonradan değiştirildi" gösterebilir) |
| `message` | `Doz onayınız kaydedildi.` | Ekranda gösterilebilecek Türkçe metin |

Üç `result` değeri de başarıdır; arayüz üçünde de "onaylandı" göstermeli. Ağ kopup tekrar denendiğinde `zaten_kayitli` gelmesi normaldir — yeniden deneme güvenlidir.

**Hata durumları** (`PostgrestException`: `code` = SQLSTATE, `message` = anahtar, `details` = Türkçe açıklama)

| `code` | `message` | Ne zaman | Arayüz önerisi |
|---|---|---|---|
| `28000` | `oturum_yok` | Oturum yok / JWT'de kullanıcı yok | Giriş ekranına yönlendir |
| `22004` | `ilac_id_bos` | `p_patient_medication_id` boş | Programlama hatası; kayıt dışı |
| `42501` | `ilac_bulunamadi` | İlaç yok **veya** başka hastaya ait (yakın dahil) | "İlaç kaydı bulunamadı" + listeyi yenile |
| `P0001` | `ilac_pasif` | İlaç pasif (`active = false`) | "Bu ilaç listenizde pasif" + listeyi yenile |
| `P0001` | `tarih_bugun_degil` | Gün bugün değil (dün/yarın) | "Yalnızca bugünün dozu onaylanabilir" |
| `42501` | (PostgREST'in yetki mesajı) | anon (giriş yapmamış) çağrı | Giriş ekranına yönlendir |

Arayüz `message` anahtarına göre karar vermeli; `details` metni değişebilir. HTTP durum kodları PostgREST'in eşlemesine bağlıdır, canlıda ayrıca bakılacak.

**İfade kuralı (CLAUDE.md):** Bu fonksiyon yalnızca "İçtim" bilgisini kaydeder. `dose_events`'te bugün için satırı olmayan doz arayüzde **"alımı onaylanmadı"** olarak gösterilmeli, "alınmadı" denmemeli.

**Kapsam dışı:** `skipped` işaretlemek için ayrı fonksiyon yok; gerekirse bugünkü satırda `status` doğrudan güncellenebilir (002 politikası). İlaç ekleme/pasif yapma için RPC yok; doğrudan tablo insert/update kullanılır (yukarıdaki yetkilerle).

## Testleri çalıştırma

### Yerelde / CI'da
Testler, SQL CI'ındaki (`.github/workflows/supabase-sql-tests.yml`, `supabase/ci/supabase_taklit.sql`) gibi düz bir PostgreSQL üzerinde çalışır: önce taklit katmanı, sonra `supabase/migrations/*.sql` dosyalarının hepsi ad sırasıyla (001 → 002 → 003 → 004 → 006), sonra `supabase/tests/*.sql` dosyaları `psql -v ON_ERROR_STOP=1 -X -q -f <dosya>` ile.

**003 notu:** 003 (`profile_on_signup`) `auth.users`'a eklenen her kullanıcı için `profiles` satırını trigger ile açıyor. Bu yüzden test fixture'ı `profiles`'a `on conflict (id) do update set display_name = excluded.display_name` ile yazıyor (`rls_scenarios.sql` ile aynı yöntem); böylece test 003 uygulanmış olsa da olmasa da çalışıyor.

### Yerel ön doğrulama (4 Aralık 2026)

Bilgisayarımda Docker/psql olmadığı için PyPI'daki `pgserver` paketinin içindeki gömülü PostgreSQL 16.2 (Windows) kullanıldı; CI'daki taklit katmanı (roller, `auth.users`, `auth.uid()`, Supabase varsayılan yetkileri) aynen uygulandı. Paket `pgcrypto` ve saat dilimi verisi içermediği için yerelde boş bir `pgcrypto` eklentisi tanımlandı (`gen_random_uuid` çekirdekte var) ve saat dilimi verisi `tzdata` paketinden eklendi. Bunlar repoya girmedi.

| Adım | Sonuç |
|---|---|
| taklit → 001 → 002 → 004 → 006 | Hatasız uygulandı |
| `catalog_lookup.sql` | `KATALOG SORGUSU SENARYOLARI GEÇTİ` |
| `catalog_rls.sql` | `KATALOG SENARYOLARI GEÇTİ` |
| `confirm_dose.sql` | `CONFIRM_DOSE SENARYOLARI GEÇTİ` |
| `rls_scenarios.sql` | `TÜM SENARYOLAR GEÇTİ` (regresyon yok) |
| Negatif kontroller (migration bilerek bozuldu) | Sahiplik koşulu silinince 4d, `on conflict ... do update` yerine `do nothing` yazılınca 2c, sütun bazlı insert yetkisi kaldırılınca 1g, anon `revoke`'u kaldırılınca 1e **başarısız** oldu — testler gerçekten hata yakalıyor |

**Tekrar (dev'e 003 ve SQL CI girdikten sonra, aynı gün):** İlk sürümdeki fixture `profiles`'a düz insert yaptığı için 003'lü CI'da `profiles_pkey` çakışmasıyla düştü (yerelde de aynı hata tekrarlandı). Fixture düzeltildikten sonra repodaki taklit katmanıyla üç düzende çalıştırıldı:

| Düzen | Migration'lar | Testler | Sonuç |
|---|---|---|---|
| CI ile aynı | 001 → 002 → 003 → 004 → 006 | `catalog_lookup`, `catalog_rls`, `confirm_dose`, `rls_scenarios` | Dördü de GEÇTİ |
| 003'süz | 001 → 002 → 004 → 006 | aynı dört dosya | Dördü de GEÇTİ |
| 003 ve 004'süz | 001 → 002 → 006 | `catalog_rls`, `confirm_dose`, `rls_scenarios` (`catalog_lookup` 004 ister) | Üçü de GEÇTİ |

CI PostgreSQL 17 kullanıyor, yerel deneme 16.2 idi; bu yerel deneme canlı doğrulamanın yerini tutmaz.

### `confirm_dose.sql` neyi kontrol ediyor?

| Grup | Kontroller |
|---|---|
| 1 — Yapı | tek sürüm, imza, invoker + sabit `search_path`, authenticated çalıştırır / anon çalıştıramaz, `created_at` ve `id` insert edilemez, silme yetkisi yok |
| 2 — Hasta A | kendi dozunu onaylar; çift (ve üçlü) onay → tek satır, aynı `dose_event_id`; `skipped` → `taken` aynı satırda; başkasının / olmayan / pasif ilaç, dün / yarın, boş kimlik reddedilir ve satır bırakmaz; kendi ilacını ekler, başkası adına ekleyemez; kendi ilacını pasif yapar, başkasınınkini yapamaz; silemez; `patient_id` değiştiremez |
| 3 — Ara kontrol | hasta B adına hiçbir satır yazılmadı |
| 4 — Aktif yakın (regresyon) | hastanın ilaçlarını ve doz onaylarını görmeye devam ediyor; hasta adına `confirm_dose`, doğrudan doz insert'i, ilaç ekleme ve pasif yapma reddediliyor |
| 5 — Hasta B | A'nın onaylarını görmez, kendi dozunu onaylar |
| 6 — Oturumsuz / anon | `oturum_yok` / yetki hatası |
| 7 — Son durum | her (ilaç, gün) için en fazla bir satır |

Aynı anda gelen iki isteğin yarışı tek oturumdan test edilemiyor; bu durum tek ifadelik `on conflict` ile karşılanıyor.

## ilac-dev'e uygulama (ekip onayından SONRA)

1. **Ekipten açık onay al** (CLAUDE.md) — Issue #64'e "006 uygulanıyor" yorumu yaz. Onay yoksa durma noktası burası.
2. SQL Editor'de `select version();` ile sürümü not et. Hangi migration'ların uygulandığını takip tablosundan kontrol et (docs/19 §9):
   `select version, name from supabase_migrations.schema_migrations order by version;`
   Beklenen (docs/19'a göre): `20261021 001_initial_draft`, `20261102 002_sprint2_rls_and_catalog`, `20261123 003_profile_on_signup`.
   - 006 için 001 ve 002 yeterli; 003 zaten uygulanmış durumda ve 006 onunla çakışmıyor.
   - 004'ü de kontrol et: `select count(*) from pg_proc where proname = 'catalog_lookup';`. 004 uygulanmamışsa 006 yine çalışır. Ama takip tablosunda 20261205, 20261124'ten önce kaydedilirse Supabase CLI 004'ü "sırası bozuk" sayar. Bu yüzden önerilen yol, 004'ü (ayrı onayla) önce uygulamak. Yapılamıyorsa bu durumu sonuç tablosuna not et.
3. `confirm_dose` daha önce yanlışlıkla oluşturulmuş mu bak:
   `select pg_get_function_identity_arguments(oid) from pg_proc where proname = 'confirm_dose';` → satır gelmemeli.
4. `supabase/migrations/20261205_006_confirm_dose.sql` dosyasının **tamamını** SQL Editor'e yapıştırıp çalıştır. Hata olursa dur, çıktıyı Issue #64'e yaz.
5. Takip tablosuna kaydet (docs/19 §9'daki yöntemle aynı):
   `insert into supabase_migrations.schema_migrations (version, name) values ('20261205', '006_confirm_dose');`
6. Aynı ekranda `supabase/tests/confirm_dose.sql` dosyasının tamamını çalıştır. Sonda **`CONFIRM_DOSE SENARYOLARI GEÇTİ`** görülmeli. Betik test verisini kendisi oluşturup `rollback` ile geri alır. 003 uygulanmış olduğu için test kullanıcılarının profilleri trigger ile açılır; fixture bunu karşılıyor.
7. Regresyon için `rls_scenarios.sql` ve `catalog_rls.sql` dosyalarını, 004 uygulanmışsa `catalog_lookup.sql` dosyasını da çalıştır; her biri kendi "GEÇTİ" satırını vermeli.
8. Aşağıdaki "iki kullanıcılı canlı kontrol"ü yap.
9. Sonuç tablosunu doldur, Issue #64'e yaz; ekran görüntüsünü issue'ya ekle.
10. Uygulamada yalnızca **publishable key** kullanılır. `service_role` anahtarı hiçbir dosyaya, PR'a veya mesaja yazılmaz.

**Geri alma (gerekirse, yine onayla):**
```sql
drop function if exists public.confirm_dose(uuid, date);
revoke insert on public.patient_medications from authenticated;
grant insert on public.patient_medications to authenticated;
delete from supabase_migrations.schema_migrations where version = '20261205';
```

### İki kullanıcılı canlı kontrol (uygulamadan sonra)

Gerçek iki test hesabıyla (docs/15'teki kalıcı test hesabı = hasta A, ikinci bir test hesabı = hasta B; parolalar hiçbir yere yazılmaz). Kullanıcı kimliklerini Dashboard → Authentication'dan al. Her iki hesabın `profiles` satırı olmalı (003 sayesinde kayıt olurken otomatik açılır; docs/19 §3). Flutter ekranları (#61/#62) hazır değilse SQL Editor'de aşağıdaki gibi, transaction içinde ve sonda `rollback` ile yapılır:

```sql
begin;
-- Hasta A olarak
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"<A_KULLANICI_ID>","role":"authenticated"}', true);
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('<A_KULLANICI_ID>', '<DEMO_GTIN>', 'DEMO 1 tablet', '08:00')
returning id;                                   -- dönen id'yi not et: <ILAC_ID>
select public.confirm_dose('<ILAC_ID>');        -- result = kaydedildi
select public.confirm_dose('<ILAC_ID>');        -- result = zaten_kayitli, aynı dose_event_id
select count(*) from public.dose_events where patient_medication_id = '<ILAC_ID>';  -- 1

-- Hasta B olarak
select set_config('request.jwt.claims', '{"sub":"<B_KULLANICI_ID>","role":"authenticated"}', true);
select public.confirm_dose('<ILAC_ID>');        -- HATA: ilac_bulunamadi
rollback;
```

Flutter ekranı hazırsa aynı akış uygulamadan da denenir: A ilacı ekler, "İçtim"e iki kez basar → Table Editor'de `dose_events`'te tek satır; B hesabıyla A'nın ilacı listede görünmez.

### Sonuç tablosu

**Uygulama durumu:** Uygulandı; `confirm_dose.sql`, `rls_scenarios.sql` ve iki kullanıcılı kontrol geçti; katalog testleri bekliyor
**Onay veren / tarih:** Ali (007'nin uygulanabilmesi için ekip mesajıyla istedi) / 6 Aralık 2026
**Uygulama tarihi:** 6 Aralık 2026
**Uygulayan:** Metehan (Supabase SQL Editor)
**PostgreSQL sürümü (`select version();`):** not edilmedi

| Adım | Beklenen | Sonuç | Not |
|---|---|---|---|
| Uygulama öncesi takip tablosu (001, 002, 003; 004 var mı?) | docs/19 ile tutarlı | Geçti | Kayıtlı: `20261021`, `20261102`, `20261123`, `20261124`, `20261125` (001–005). `catalog_lookup` sayısı 1. `confirm_dose` yoktu (0 satır). |
| 006 hatasız uygulandı | Geçer | Geçti | `Success. No rows returned` |
| 006 takip tablosuna kaydedildi (`20261205`) | Evet | Evet | `('20261205', '006_confirm_dose')` eklendi |
| `confirm_dose.sql` | `CONFIRM_DOSE SENARYOLARI GEÇTİ` | Geçti | Çıktı: `CONFIRM_DOSE SENARYOLARI GEÇTİ` |
| `rls_scenarios.sql` | `TÜM SENARYOLAR GEÇTİ` | Geçti | Çıktı: `TÜM SENARYOLAR GEÇTİ` |
| `catalog_rls.sql` | `KATALOG SENARYOLARI GEÇTİ` | Bekliyor | Henüz çalıştırılmadı |
| `catalog_lookup.sql` (yalnızca 004 uygulanmışsa) | `KATALOG SORGUSU SENARYOLARI GEÇTİ` | Bekliyor | 004 uygulanmış; test henüz çalıştırılmadı |
| İki kullanıcılı kontrol: çift onay → 1 satır | Geçer | Geçti | SQL Editor'de, `ilac-dev`'deki iki hesabın kimliğiyle; ilk onay `kaydedildi`, ikinci `zaten_kayitli`, aynı `dose_event_id`, tek satır. Uygulama ekranından ayrıca denenmedi. |
| İki kullanıcılı kontrol: B, A'nın ilacına doz yazamıyor | Geçer | Geçti | `ilac_bulunamadi` hatası |
| Test verisi geri alındı (rollback) | Evet | Evet | Test betikleri ve iki kullanıcılı kontrol `rollback` ile bitiyor |
| `service_role` hiçbir yerde paylaşılmadı | Evet | Evet | Uygulama Dashboard SQL Editor'den yapıldı; anahtar kullanılmadı |

## Açık konular

- `dose_events.confirmed_at` `skipped` → `taken` düzeltmesinde güncellenmiyor (ilk kayıt zamanı kalıyor); değişiklik zamanı `updated_at`'te. Yakın ekranında hangisinin gösterileceği Sprint 6'da konuşulacak.
- Gece yarısı sınırı: "bugün" sunucuda Türkiye saatiyle hesaplanıyor. Cihaz başka saat diliminde ya da saati yanlışsa `p_scheduled_date` göndermemek gerekir (önerilen kullanım zaten bu).
- Yinelenen ilaç kontrolü (aynı ürünü iki kez aktif ekleme) bu kapsamda yok; `check_drug_risk()`'in `same_ingredient` uyarısı ekleme öncesinde kullanılmalı.
