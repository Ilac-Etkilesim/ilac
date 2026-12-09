# Supabase SQL testleri CI'da (Issue #57)

`supabase/tests/` altındaki SQL testleri artık yalnızca SQL Editor'de elle değil,
`supabase/` klasörüne dokunan her PR'da GitHub Actions üzerinde otomatik çalışıyor.
Bir migration RLS'i veya erişim yetkilerini bozarsa PR'daki **`sql-tests`** kontrolü kırmızı olur.

## Nasıl çalışıyor?

Workflow: `.github/workflows/supabase-sql-tests.yml`

1. İş süresince yanında **boş bir PostgreSQL** konteyneri açılır (`postgres:17`).
2. `supabase/ci/supabase_taklit.sql` çalıştırılır (aşağıya bakın).
3. `supabase/migrations/*.sql` dosyaları **ada göre sırayla** uygulanır (001, 002, 003, 004...).
4. `supabase/ci/test_katalog.sql` (kurgusal küçük katalog) ve `supabase/seed/*.sql` dosyaları
   ada göre sırayla yüklenir (aşağıya bakın).
5. `supabase/tests/*.sql` dosyalarının hepsi sırayla çalıştırılır.

Her adım `psql -v ON_ERROR_STOP=1` ile çalışır: Bir migration hata verirse veya bir testteki
`assert` başarısız olursa psql sıfırdan farklı bir kodla çıkar ve iş kırmızı olur.
Hangi kontrolün başarısız olduğu, log'da testin kendi hata mesajıyla görünür
(ör. `5.0b: authenticated rolünün products üzerinde yazma yetkisi olmamalı`).

**CI hiçbir gerçek Supabase projesine bağlanmaz ve hiçbir anahtar kullanmaz.**
Workflow'daki `postgres` parolası yalnızca iş bitince silinen geçici veritabanına aittir.

## Taklit katmanı (`supabase_taklit.sql`) neyi taklit ediyor?

Migration'lar ve testler, düz PostgreSQL'de olmayan bazı Supabase parçalarına ihtiyaç duyuyor:

| Supabase'te | Taklit | Neden gerekli? |
|---|---|---|
| `anon`, `authenticated`, `service_role` rolleri | Aynı adlı `nologin` roller | Migration'lar bu rollere `grant`/`revoke` yapıyor, testler `set local role` ile bu rollere geçiyor |
| `auth.users` tablosu | Yalnızca `id`, `email`, `raw_user_meta_data`, `created_at` sütunları | `profiles` tablosu buna bağlı; testler buraya test kullanıcısı ekliyor; 003 migration'ının trigger'ı `email` ve `raw_user_meta_data` okuyor |
| `auth.uid()` | `request.jwt.claims` ayarındaki `sub` alanını döndüren fonksiyon | RLS politikaları "giriş yapan kullanıcı kim?" sorusunu bununla soruyor; testler bu ayarı `set_config` ile kendileri veriyor |
| `public` şemasındaki varsayılan yetkiler | Yeni tablo/fonksiyon/sequence'lara `anon`, `authenticated`, `service_role` için otomatik yetki | Supabase'te yeni bir tablo bu rollere **açık** başlar; migration'lar bu yüzden `revoke` yazıyor. Taklit etmezsek, unutulmuş bir `revoke` CI'da fark edilmez |
| `pg_cron` uzantısı (`cron` şeması) | `cron.job` tablosu ve `cron.schedule` / `cron.unschedule` fonksiyonları; aynı adla yeniden zamanlama kaydı günceller, `anon`/`authenticated`'a şema yetkisi yok | 009 migration'ı (#72) onaylanmayan doz kontrolünü pg_cron ile zamanlıyor; uzantı yoksa hata verir. Test görev kaydının varlığını, tekilliğini ve istemcinin erişemediğini doğruluyor. **Taklit görevi çalıştırmaz** (arka plan işçisi ve `cron.job_run_details` yok) |

Son satır önemli: Taklit katmanında varsayılan yetkiler olmadan denendiğinde, 002'den
`revoke all on public.product_ingredients ...` satırı silinse bile bütün testler **yeşil** kalıyordu.
Varsayılan yetkiler taklit edildiğinde aynı hata `catalog_rls.sql` 5.0b'de yakalanıyor.

### Taklit neyi kapsamıyor? (sınırlar)

- Supabase Auth'un kendisi (kayıt, giriş, JWT imzası), Storage, Realtime ve Supabase'in
  kurduğu diğer şemalar/uzantılar yok.
- `pgcrypto` gibi uzantılar burada `public` şemasına kurulur; Supabase'te `extensions` şemasındadır.
- PostgreSQL sürümü workflow'daki imajdan gelir; dev Supabase projesinin ana sürümüyle
  aynı tutulmalıdır (SQL Editor'de `select version();`).

Bu yüzden **yeşil CI, canlı doğrulamanın yerini tutmaz**. Yetki veya RLS değiştiren migration'lar
dev Supabase projesinde de denenmeye devam etmeli (bkz. `docs/14`).

> ⚠️ `supabase_taklit.sql` dosyasını **gerçek bir Supabase projesinde çalıştırmayın**.
> Supabase'in kendi `auth` şemasıyla çakışır.

## Test kataloğu (`test_katalog.sql`)

Gerçek TİTCK kataloğu lisans nedeniyle repoya girmiyor (docs/12). Etkileşim kuralı seed'leri
(`supabase/seed/interaction_rules_kaynakli*.sql`) ise etken maddeleri katalogdan bulduğu için
boş veritabanında hiçbir kural üretmez. CI bu yüzden seed'lerden önce küçük bir test kataloğu yükler:

- Ürünler **kurgusal**: barkodlar `99981` ile başlar, adlar "TEST ... (kurgusal)".
- Etken madde kayıtları, tek biçim (#63) sonrası gerçek katalogdaki adları, ATC kodlarını ve id'leri
  taşır; seed'ler ve testler gerçek katalogdaki gibi eşleşir.
- `etken_madde_tek_bicim` testi denenen gerçek kutuları barkoduyla arar; barkod katalogda yoksa
  (CI) test kataloğundaki kurgusal karşılığını kullanır. Karşılıklar `test_katalog.sql`'de not edildi.
- Yeni bir kural seti ya da katalog isteyen bir test eklenirse ihtiyaç duyduğu maddeler buraya eklenmeli.

Gerçek katalogla kontrol yine ilac-dev'de, seed'ler uygulandıktan sonra aynı test dosyalarıyla yapılır.

## Yeni migration veya test eklerken

- **Migration:** `supabase/migrations/` altına, mevcut adlandırmaya uygun
  (`YYYYMMDD_NNN_aciklama.sql`) bir dosya ekleyin. Dosyalar ada göre sıralandığı için tarih ve numara,
  uygulanma sırasını belirler.
- **Test:** `supabase/tests/` altına `.sql` dosyası ekleyin. Mevcut testlerdeki düzeni izleyin:
  her şey tek `begin; ... rollback;` içinde olsun, kontroller `assert` veya `raise exception`
  ile yapılsın. Testler aynı veritabanında art arda çalıştığı için kendi verisini geride bırakmamalı.
- Yeni bir Supabase parçasına ihtiyaç duyulursa (ör. `auth.users`'ta yeni bir sütun),
  önce bu dosyaya eklenip tabloya not düşülmeli.

## Yerelde çalıştırmak (isteğe bağlı)

Docker ve `psql` istemcisi kuruluysa, repo kök klasöründe (Git Bash veya Linux/macOS terminali):

```bash
docker run -d --name sqltest -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:17
export PGHOST=localhost PGUSER=postgres PGPASSWORD=postgres PGDATABASE=postgres
psql -v ON_ERROR_STOP=1 -X -q -f supabase/ci/supabase_taklit.sql
for f in $(ls supabase/migrations/*.sql | LC_ALL=C sort); do psql -v ON_ERROR_STOP=1 -X -q -f "$f"; done
psql -v ON_ERROR_STOP=1 -X -q -f supabase/ci/test_katalog.sql
for f in $(ls supabase/seed/*.sql | LC_ALL=C sort); do psql -v ON_ERROR_STOP=1 -X -q -f "$f"; done
for f in $(ls supabase/tests/*.sql | LC_ALL=C sort); do psql -v ON_ERROR_STOP=1 -X -q -f "$f"; done
docker rm -f sqltest
```

## Not: `sql-tests` neden zorunlu kontrol (required check) değil?

Workflow yalnızca `supabase/` klasörüne dokunan PR'larda çalışıyor. `dev-ve-main` ruleset'inde
zorunlu kontrol yapılırsa, `supabase/`'e dokunmayan PR'larda bu kontrol hiç çalışmayacağı için
GitHub onu sonsuza kadar bekler ve merge kilitlenir. Bu yüzden şimdilik zorunlu değil;
kırmızıysa PR'ı inceleyen kişi görür. Zorunlu yapılmak istenirse workflow'daki `paths`
filtresi kaldırılıp her PR'da çalıştırılmalı (iş kısa sürüyor).

## Migration sürüm numarası denetimi

Supabase, bir migration'ın **sürümünü** dosya adındaki ilk alt çizgiye kadar olan rakamlardan
alır: `20261207_008_device_tokens.sql` → `20261207` (docs/19 §9). Uygulanan migration'lar
`supabase_migrations.schema_migrations` tablosuna bu sürümle kaydedilir ve sürüm orada tekil
olmak zorundadır. Aynı tarih önekiyle iki dosya olursa ikincisi kaydedilemez; Supabase'in GitHub
entegrasyonu ileride bağlanırsa da ikincisini "zaten uygulanmış" sayabilir.

Workflow'un ilk adımı ("Migration sürüm numaraları tekil mi?") bunu veritabanını kurmadan önce
denetler; aynı öneki taşıyan iki dosya varsa iş hangi dosyalar olduğunu yazarak kırmızı olur.

Yeni migration eklerken önek, `supabase/migrations/` altındaki **en büyük önekten büyük** ve
**daha önce kullanılmamış** olmalı. Açık başka bir PR aynı öneki almışsa, hangisi sonra
birleşirse onun dosyası yeniden adlandırılır (henüz ilac-dev'e uygulanmadıysa).

> Bu denetim, `20261206_008_device_tokens.sql` ile `20261206_007_alert_events.sql` aynı
> `20261206` sürümünü taşıdığı için eklendi; 008, 007 ilac-dev'e kaydedildikten sonra
> `20261207_008_device_tokens.sql` olarak yeniden adlandırıldı.

## Edge Function testleri (`edge-function-tests`, Issue #73)

`supabase/functions/<ad>/` altındaki Edge Function'lar TypeScript'tir ve Supabase'te Deno ile çalışır.
Aynı workflow'daki ikinci iş, her fonksiyon klasöründe sırayla şunları çalıştırır:

| Komut | Ne denetler? |
|---|---|
| `deno fmt --check` | Biçim (klasördeki `deno.json`: satır genişliği 100) |
| `deno lint` | Deno'nun önerilen kuralları |
| `deno check index.ts` | Tür denetimi |
| `deno test --permit-no-files` | Birim testleri (`*_test.ts`) |

Testler sahte `fetch` kullanır: **Google'a, Firebase'e ya da Supabase'e bağlanılmaz, hiçbir anahtar kullanılmaz.**
Testlerde imzalama için gereken RSA anahtarı her çalıştırmada bellekte yeniden üretilir ve hiçbir yere yazılmaz.
Yeşil iş, fonksiyonun canlı ortamda çalıştığını kanıtlamaz; canlı doğrulama `docs/37`'deki adımlarla yapılır.

Yerelde (Deno 2 kuruluysa):

```bash
cd supabase/functions/send-alert-push
deno fmt --check && deno lint && deno check index.ts && deno test
```
