# Sprint 7 — Yakın uyarılarının FCM ile telefona gönderilmesi (Eray)

**İlgili Issue:** #73 ([S7-04] Yakınlara FCM gönderen sunucu fonksiyonu)
**Teknik gözden geçiren:** Ali
**Dayandığı işler:** #71 / docs/27 (olay kaydı, `alerts`), #72 / docs/31 (zamanlanmış doz kontrolü),
#74 / docs/26 (cihaz kaydı, `device_tokens`), #125 (uygulama tarafı: Firebase ve token)
**Dosyalar:**
- `supabase/migrations/20261213_014_alert_push_deliveries.sql`: gönderim kaydı tablosu ve iki fonksiyon
- `supabase/tests/alert_push_deliveries.sql`: SQL senaryo testleri (kendi kurgusal verisiyle, sonda rollback)
- `supabase/functions/send-alert-push/index.ts`: Edge Function giriş noktası
- `supabase/functions/send-alert-push/gonderim.ts`: iş mantığı (bilet, FCM, sonuç)
- `supabase/functions/send-alert-push/gonderim_test.ts`: Deno birim testleri (ağa çıkmaz)
- `.github/workflows/supabase-sql-tests.yml`: Edge Function testleri için yeni `edge-function-tests` işi
- `.gitignore`: Firebase servis hesabı JSON'u için kural

> **Durum: Yalnızca §2 (migration 014) `ilac-dev`'e uygulandı (10 Aralık 2026). Fonksiyon yayımlanmadı, zamanlayıcı açılmadı; gerçek bildirim gönderilmedi.**
> Aşağıdaki adımların her biri ekip onayı gerektirir (CLAUDE.md: migration, uzak veri değişikliği ve dış
> sisteme bildirim gönderimi). Zamanlayıcı (§7) açıldığı an gerçek bildirimler gitmeye başlar.
>
> Numara notu: dev'deki son migration 013; açık PR'lar 012/013 kullanıyor, bu yüzden 014 (`20261213`).
> Belge numarası 35 açık bir PR'da (#120), 36 dev'de kullanıldığı için 37.

## Ne yapıyor?

Hasta tarafında bir olay oluştuğunda (ciddi etkileşim kaydı, onaylanmamış doz) 007 her aktif yakın için
`public.alerts` tablosuna bir satır yazar. Bu iş, o satırı yakının telefonuna bildirim olarak ulaştırır:

```
alerts satırı ──► zamanlayıcı (dakikada bir) ──► send-alert-push (Edge Function)
                                                   1. Google'dan erişim bileti al
                                                   2. claim_alert_pushes(): izin + tekillik
                                                   3. FCM HTTP v1'e gönder
                                                   4. finish_alert_push(): sonucu yaz
                                                          │
                                       FCM (Google) ──► yakının telefonu
```

- **Neden sunucu?** Olay veritabanında oluşur; yakının uygulaması kapalıyken bunu kendisi fark edemez.
  FCM'e gönderme yetkisi veren anahtar uygulamaya konursa APK'yı açan herkes onu çıkarıp herkese
  bildirim gönderebilir (docs/28 §4). Anahtar yalnızca Supabase secret'ında durur.
- **Neden dakikada bir tarama, olay anında tetikleme değil?** Anında tetiklemede FCM o an hata verirse
  mesaj kaybolur. Dakikalık tarama kaçanı bir sonraki turda yakalar. Bedeli en fazla yaklaşık 1 dakika gecikme.

## Tasarım kararları

| Konu | Karar |
|---|---|
| İzin denetimi | `claim_alert_pushes()` her turda `caregiver_links.status = 'active'` ve token'ın hâlâ o yakına ait olduğunu arar. Uyarı yazıldıktan sonra bağlantı iptal edildiyse ya da telefon başka hesaba geçtiyse gönderim yapılmaz. Yeniden denemeler de aynı denetimden geçer. |
| Tekillik | "Uyarı + cihaz" başına bir gönderim: `unique (alert_id, token_hash)`. Cihaz, token'ın sha256 özetiyle tanınır: yakın çıkış yapıp aynı telefonda yeniden girerse (`device_tokens` satırı silinip yeniden açılır) aynı uyarı ikinci kez gitmez. Token'ın kendisi bu tabloda saklanmaz. |
| Eş zamanlı çalışma | İki tur üst üste binerse aynı satırı ikisi birden alamaz (yeni satırlar `on conflict do nothing`, yeniden denemeler `for update skip locked`). Yerelde iki oturumla denendi. |
| Zaman penceresi | Yalnızca son 60 dakikanın uyarıları gönderilir. Zamanlayıcı ilk açıldığında geçmişteki uyarılar telefonlara yağmaz. |
| Yeniden deneme | Geçici hatada (`failed`) en fazla 3 deneme. `sending`'de 5 dakikadan uzun kalan satır (fonksiyon yarıda kaldı) önce `failed` + `yarida_kaldi` yapılır; hakkı ve izni varsa yeniden denenir, yoksa `failed` kalır. İzlemede "gönderiliyor" diye asılı satır kalmaz. |
| Süre sınırı | Supabase ücretsiz planda Edge Function 150 saniyede kesilir. Tur başladıktan 100 saniye sonra yeni gönderim başlatılmaz; kalan satırlar `failed` + `sure_doldu` yazılır ve bir sonraki turda yeniden denenir (özette `sure_doldu: true`). |
| Ölü token | FCM `UNREGISTERED` ya da `SENDER_ID_MISMATCH` derse token `device_tokens`'tan silinir, kayıt `invalid_token` olur. `INVALID_ARGUMENT`'te token **silinmez**: bu hata bizim mesaj biçimimizden de gelebilir; silseydik bir yazım hatası bütün token'ları silerdi. |
| Kimlik hatası | FCM 401 ya da (eşleşme dışı) 403 verirse tur durur, kalan mesajlar gönderilmez ve `failed` yazılır. Google bileti alınamazsa hiçbir satır ayrılmaz (deneme hakkı harcanmaz). |
| Kim çağırabilir | Tablo ve iki fonksiyon yalnızca `service_role`'e açık; `anon` ve `authenticated` hiçbirine erişemez (test 1, 2). |
| Tetikleme | Fonksiyon "JWT doğrulaması kapalı" yayımlanır; zamanlayıcı `x-push-secret` başlığında `PUSH_CRON_SECRET` gönderir, fonksiyon bunu sabit sürede karşılaştırır. Bu sır yalnızca turu başlatır (bekleyen mesajları gönderir, yanıtta yalnızca sayılar döner); veri okuma ya da yazma yetkisi vermez. Bu yüzden zamanlayıcıya Supabase'in gizli API anahtarı değil, ayrı ve dar yetkili bu sır verilir. |

### Bildirim içeriği ve gizlilik

Kilit ekranında ilaç adı ve hassas sağlık bilgisi gösterilmez (docs/28 §4). `alerts.safe_message` ilaç adlarını
içerdiği için bildirimde **kullanılmaz**. Bildirimde genel bir metin vardır, ayrıntıyı yakın uygulamayı açıp
giriş yapınca görür:

| `kind` | Başlık | Metin |
|---|---|---|
| `major_interaction` | Yakın uyarısı (DEMO) | DEMO · Takip ettiğiniz kişi için yeni bir etkileşim kaydı var. Ayrıntı için uygulamayı açın. |
| `unconfirmed_dose` | Yakın uyarısı (DEMO) | DEMO · Takip ettiğiniz kişinin bir doz onayı kaydedilmedi. Ayrıntı için uygulamayı açın. |
| bilinmeyen tür | Yakın uyarısı (DEMO) | DEMO · Yeni bir yakın uyarınız var. Ayrıntı için uygulamayı açın. |

Günlüklere token, hasta kimliği ya da metin yazılmaz; yalnızca sayılar ve hata kodları yazılır.

### FCM mesajı ve uygulamadan beklenen (#125)

```json
{
  "message": {
    "token": "<cihaz token'ı>",
    "notification": { "title": "Yakın uyarısı (DEMO)", "body": "DEMO · …" },
    "data": {
      "tur": "yakin_uyarisi",
      "alert_id": "<uuid>",
      "patient_id": "<uuid>",
      "kind": "major_interaction | unconfirmed_dose"
    },
    "android": {
      "priority": "HIGH",
      "notification": { "channel_id": "yakin_uyarilari", "tag": "<alert_id>", "visibility": "PRIVATE" }
    }
  }
}
```

- **`notification` + `data` birlikte:** Uygulama arka plandayken ya da kapalıyken bildirimi Android kendisi
  gösterir. Uygulama ön plandayken Android göstermez; uygulama `onMessage` ile `data`'yı alıp bildirimi
  kendisi gösterir.
- **Kanal:** Uygulama `yakin_uyarilari` kanalını oluşturmalı. Kanal yoksa Android bildirimi varsayılan
  kanala düşürür.
- **`tag`:** Aynı uyarı aynı telefona iki kez ulaşırsa ikincisi birincinin yerine geçer; alt alta iki bildirim çıkmaz.
- **Dokunma:** `data.alert_id` ile yakın uyarı ekranı açılabilir. Veri uygulamada RLS ile tekrar okunur;
  bildirimdeki `data` yalnızca yön gösterir.

## Üç ayrı gözlem

Issue'nun istediği gibi üçü ayrı tutulur. Biri diğerini kanıtlamaz:

| Gözlem | Nerede görülür | Ne kanıtlar |
|---|---|---|
| FCM kabul etti | `alert_deliveries.status = 'sent'`, `fcm_message_id` dolu | Google mesajı aldı. Telefonun gösterdiğini **kanıtlamaz** (telefon kapalı, bildirim izni kapalı, pil tasarrufu…). |
| Gönderim hatası | `status = 'failed'` ya da `'invalid_token'`, `last_error` | FCM'in neden reddettiği. |
| Telefonda göründü | Elle: yakın hesabıyla giriş yapılmış telefonda ekran görüntüsü (§6) | Uçtan uca zincirin çalıştığı. |

## ilac-dev'e uygulama

Sıra önemlidir. Her adımın sonucu aşağıdaki "Sonuç tablosu"na yazılır.

### 1. Firebase servis hesabı anahtarı (Firebase proje yetkilisi)

1. Firebase Console → proje (`vocal-booth-472811-f7`) → ⚙ Project settings → **Cloud Messaging**:
   "Firebase Cloud Messaging API (V1)" **Enabled** olmalı.
2. ⚙ Project settings → **Service accounts** → **Generate new private key** → indirilen `.json` dosyası.
3. Bu dosya bildirim **gönderme** yetkisi verir:
   - Depoya girmez (`.gitignore`'da `*firebase-adminsdk*.json` kuralı var).
   - Grup sohbetine ya da e-postaya yapıştırılmaz.
   - Yalnızca §3'te secret'ı tanımlayacak kişiye ulaştırılır.
   - Secret tanımlandıktan sonra bilgisayardan silinir.
4. Anahtar sızarsa: Google Cloud Console → IAM → Service accounts → ilgili hesap → Keys → anahtarı sil, yenisini üret.

### 2. Migration 014 (Supabase SQL Editor, ekip onayıyla)

1. 007 ve 008'in uygulandığını kontrol et:
   ```sql
   select to_regclass('public.device_tokens') is not null as d008,
          exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'alerts' and column_name = 'event_key') as d007;
   ```
   İkisi de `true` olmalı.
2. `20261213_014_alert_push_deliveries.sql` dosyasının tamamını çalıştır, ardından takip tablosuna kaydet (docs/19 §9):
   ```sql
   insert into supabase_migrations.schema_migrations (version, name)
   values ('20261213', '014_alert_push_deliveries');
   ```
3. `supabase/tests/alert_push_deliveries.sql` dosyasını çalıştır. Sonda `GÖNDERİM KAYDI SENARYOLARI GEÇTİ`
   görünmeli (rollback, veri bırakmaz).

### 3. Secret'lar (Supabase proje yetkilisi)

Dashboard → **Edge Functions** → **Secrets**:

| Ad | Değer |
|---|---|
| `FCM_SERVICE_ACCOUNT` | §1'de indirilen JSON dosyasının **tamamı** (açıp içeriğini yapıştır) |
| `PUSH_CRON_SECRET` | En az 32 karakterlik rastgele değer (aşağıda). §7'de Vault'a da aynısı yazılır. |

`PUSH_CRON_SECRET` üretmek için:

```powershell
# Windows PowerShell
$b = New-Object byte[] 48; [Security.Cryptography.RNGCryptoServiceProvider]::Create().GetBytes($b); [Convert]::ToBase64String($b)
```

```bash
# macOS / Linux
openssl rand -base64 48
```

Dashboard önerilir: JSON çok satırlı olduğu için komut satırında tırnaklama kolayca bozulur. CLI ile (bash)
`npx supabase secrets set --project-ref yvahithxueacxdcztjjy FCM_SERVICE_ACCOUNT="$(cat anahtar.json)" PUSH_CRON_SECRET=...`
de tanımlanabilir.

`SUPABASE_URL` ve `SUPABASE_SECRET_KEYS` (yoksa `SUPABASE_SERVICE_ROLE_KEY`) Supabase tarafından kendiliğinden
verilir; elle tanımlanmaz.

### 4. Fonksiyonu yayımla (Supabase proje yetkilisi)

```bash
npx supabase login
npx supabase functions deploy send-alert-push --project-ref yvahithxueacxdcztjjy --no-verify-jwt
```

`--no-verify-jwt` gereklidir: zamanlayıcı kullanıcı JWT'si göndermez, kimliği `x-push-secret` ile kanıtlar.
Bayrak unutulursa platform çağrıyı fonksiyona ulaşmadan reddeder (401); hiçbir şey gönderilmez.
*Doğrulanacak:* Dashboard'da fonksiyonun ayarlarında JWT doğrulamasının kapalı göründüğü.

### 5. Elle tek tur (zamanlayıcıdan önce)

Bekleyen uyarı yokken çağrılırsa hiçbir şey gönderilmez ve şu döner:
`{"ayrilan":0,"gonderilen":0,"hatali":0,"gecersiz_token":0,"sonucu_yazilamayan":0,"durduruldu":false,"sure_doldu":false}`.

```powershell
Invoke-RestMethod -Method Post `
  -Uri "https://yvahithxueacxdcztjjy.supabase.co/functions/v1/send-alert-push" `
  -Headers @{ "x-push-secret" = "<PUSH_CRON_SECRET>" }
```

| Yanıt | Anlamı |
|---|---|
| `ayrilan: 0` ve hata yok | Kurulum doğru; bekleyen uyarı yok. |
| `{"hata":"yetkisiz"}` (401) | Başlıktaki değer `PUSH_CRON_SECRET` ile aynı değil. |
| Platformdan 401, gövde farklı | `--no-verify-jwt` ile yayımlanmamış (§4). |
| `{"hata":"yapilandirma_eksik"}` | `PUSH_CRON_SECRET` yok ya da 32 karakterden kısa. |
| `{"hata":"servis_hesabi_…"}` | `FCM_SERVICE_ACCOUNT` yok, bozuk ya da eksik alanlı. |
| `{"hata":"bilet_alinamadi"}` | Google anahtarı kabul etmedi (silinmiş anahtar vb.). Ayrıntı fonksiyon günlüğünde. |

### 6. Uçtan uca deneme (ekip onayıyla; gerçek bildirim gider)

Ön koşul: test yakın hesabı (`test-yakin@example.invalid`), #125'in uygulamasıyla bir telefonda giriş yapmış
olmalı, bildirim izni verilmiş olmalı ve `device_tokens`'ta satırı görünmeli. Ayrıca test hastasıyla bağlantısı `active` olmalı.

1. Bir **DEMO** deneme uyarısı yaz (gerçek bir olay değildir; uygulamada da görünür):
   ```sql
   insert into public.alerts (patient_id, caregiver_id, kind, safe_message, event_key)
   select cl.patient_id, cl.caregiver_id, 'unconfirmed_dose',
          'DEMO · FCM deneme uyarısı (#73). Gerçek bir doz olayı değildir.',
          'fcm-deneme:' || to_char(now(), 'YYYYMMDDHH24MISS')
     from public.caregiver_links cl
     join auth.users p on p.id = cl.patient_id
     join auth.users c on c.id = cl.caregiver_id
    where p.email = 'test-hasta@example.invalid'
      and c.email = 'test-yakin@example.invalid'
      and cl.status = 'active';
   ```
   `INSERT 0 1` beklenir. `0` ise bağlantı aktif değildir; dur.
2. §5'teki çağrıyı yap. `ayrilan` yakının cihaz sayısı kadar, `gonderilen` aynı sayıda olmalı.
3. Telefonu üç durumda dene: uygulama **kapalı**, **arka planda**, **ön planda**. Her durum için ekran görüntüsü al.
4. Sonucu tabloda gör:
   ```sql
   select d.status, d.attempts, d.fcm_message_id is not null as fcm_kabul, d.last_error, d.updated_at
     from public.alert_deliveries d
     join public.alerts a on a.id = d.alert_id
    where a.event_key like 'fcm-deneme:%'
    order by d.updated_at desc;
   ```
5. Ekran görüntülerini `docs/ekran_goruntuleri/` altına koy ve Sonuç tablosuna işle.

### 7. Zamanlayıcıyı aç (ekip onayıyla; açıldığı an gerçek bildirimler gider)

İlk açılış yalnızca test hesaplarının bağlı olduğu bir anda yapılır. Açmadan hemen önce, son 60 dakikada
test hesabı dışında bir yakına yazılmış uyarı olmadığını kontrol et (ilk turda bunlar da gönderilir):

```sql
select count(*) as test_disi_bekleyen
  from public.alerts a
  join auth.users u on u.id = a.caregiver_id
 where a.created_at >= now() - interval '60 minutes'
   and u.email not like 'test-%@example.invalid';
```

Sonuç `0` değilse açma; ekiple konuş.

1. Dashboard → Database → Extensions → **`pg_net`** → Enable. `pg_cron` 009 için zaten açık (docs/31).
2. SQL Editor'de adresi ve sırrı **Vault**'a yaz. Değerler bu dosyaya ya da Git'e yazılmaz:
   ```sql
   select vault.create_secret(
     'https://yvahithxueacxdcztjjy.supabase.co/functions/v1/send-alert-push', 'push_fonksiyon_url');
   select vault.create_secret('<PUSH_CRON_SECRET ile aynı değer>', 'push_cron_secret');
   ```
3. Görevi kur:
   ```sql
   select cron.schedule(
     'yakin-bildirim-gonderimi',
     '* * * * *',
     $$
     select net.http_post(
       url := (select decrypted_secret from vault.decrypted_secrets where name = 'push_fonksiyon_url'),
       headers := jsonb_build_object(
         'Content-Type', 'application/json',
         'x-push-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'push_cron_secret')
       ),
       body := '{}'::jsonb,
       timeout_milliseconds := 10000
     );
     $$
   );
   ```

**Güvenlik notu:** `pg_net` isteği gönderene kadar başlıkları kısa bir süre `net.http_request_queue` tablosunda
tutar. O sırada veritabanına giriş yapabilen roller sırrı okuyabilir (Supabase belgelerindeki uyarı). Bu yüzden
zamanlayıcıya Supabase'in gizli API anahtarı değil, yalnızca turu başlatabilen `PUSH_CRON_SECRET` verilir.

### 8. Doğrulama

```sql
-- Görev kaydı (tek satır, etkin)
select jobid, jobname, schedule, active from cron.job where jobname = 'yakin-bildirim-gonderimi';

-- Son çalıştırmalar (dakikada bir satır, 'succeeded'). Bu yalnızca isteğin kuyruğa yazıldığını gösterir.
select status, return_message, start_time from cron.job_run_details
 where jobid = (select jobid from cron.job where jobname = 'yakin-bildirim-gonderimi')
 order by start_time desc limit 5;

-- Fonksiyonun HTTP yanıtları (200 ve sayılar beklenir)
select status_code, content, created from net._http_response order by created desc limit 5;

-- Gönderim özeti
select status, count(*), max(updated_at) from public.alert_deliveries group by status;
```

Fonksiyon günlüğü: Dashboard → Edge Functions → `send-alert-push` → Logs. Her turda `tur_bitti {…}` satırı görünür.

### Sorun giderme

| Belirti | Olası neden | Ne yapılır |
|---|---|---|
| `durduruldu: true`, `last_error` `UNAUTHENTICATED` / `PERMISSION_DENIED` | FCM API (V1) kapalı ya da anahtar başka projenin | §1.1'i kontrol et; JSON'daki `project_id` `vocal-booth-472811-f7` olmalı. |
| `invalid_token` / `SENDER_ID_MISMATCH` | Uygulama başka bir Firebase projesinin `google-services.json`'uyla derlenmiş | Uygulamayı doğru dosyayla yeniden derle; token yeniden kaydolur. |
| `sent` ama telefonda bildirim yok | Uygulama tarafı: bildirim izni, `yakin_uyarilari` kanalı, pil tasarrufu, ön planda gösterim (#125) | Telefonda uygulama bildirim ayarlarını kontrol et; ön plan testini ayrıca yap. |
| `failed`, `attempts = 3`, sorun giderildi | Deneme hakkı bitti | Pencere (60 dk) içindeyse hakkı sıfırla: `update public.alert_deliveries set attempts = 1 where status = 'failed' and attempts = 3;` (ekip onayıyla). Daha eski uyarılar gönderilmez, uygulamada görünür. |
| `sure_doldu: true` ya da `last_error` `sure_doldu` | FCM yavaş yanıt veriyor; 100 saniyede bütün satırlar gönderilemedi | Kalanlar bir sonraki turda denenir. Sık oluyorsa fonksiyon günlüğünde FCM yanıt sürelerine bak. |
| `last_error` `yarida_kaldi` | Fonksiyon sonucu yazamadan kesildi (platform süresi, ağ) | Hakkı varsa kendiliğinden yeniden denenir. Sık oluyorsa fonksiyon günlüğüne bak. |
| Hiç satır yok | Bağlantı `active` değil, yakının `device_tokens` satırı yok ya da uyarı 60 dakikadan eski | Önce bunları kontrol et. |

### Geri alma

```sql
select cron.unschedule('yakin-bildirim-gonderimi');           -- gönderim durur
delete from vault.secrets where name in ('push_fonksiyon_url', 'push_cron_secret');
```

- Fonksiyon Dashboard'dan silinebilir.
- Secret'lar Edge Functions → Secrets'tan silinir.
- Servis hesabı anahtarı Google Cloud'dan iptal edilir (§1.4).
- `alert_deliveries` ve fonksiyonlar kalır; zararsızdır.
- `pg_net` kapatmak ayrı bir karardır.

### Sonuç tablosu

**Uygulama durumu:** Kısmen: §1–§6 uygulandı (10 Aralık 2026). §6 Android emülatörüyle yapıldı (tablonun altında); iki gerçek telefonla deneme #77'de. §7–§8 (zamanlayıcı) bekliyor.
**Onay veren / tarih:** Metehan / 10 Aralık 2026 (§2); ekip / 10 Aralık 2026 (§1, §3–§5); Ali (lider) / 10 Aralık 2026 (§6)
**Uygulayan:** Metehan (§2, SQL Editor); Ali (§1 Firebase Console, §3 Dashboard, §4 Supabase CLI 3.5.0, §5 PowerShell, §6 Android emülatörü)

| Adım | Beklenen | Sonuç | Not |
|---|---|---|---|
| §1 FCM API (V1) açık, anahtar üretildi | Evet | Geçti | V1 etkin. Anahtar Service accounts sayfasından üretildi; secret'a yazıldıktan sonra bilgisayardan silindi. |
| §2 014 çalıştırıldı, takip tablosu | Hatasız; `('20261213', '014_alert_push_deliveries')` | Geçti | Öncesinde 007 ve 008 kayıtlıydı, `alert_deliveries` tablosu yoktu. `Success. No rows returned`; satır eklendi. Tabloda 0 satır. |
| §2 `alert_push_deliveries.sql` | Sonda GEÇTİ | Geçti | `GÖNDERİM KAYDI SENARYOLARI GEÇTİ`; rollback. |
| §3 Secret'lar | `FCM_SERVICE_ACCOUNT`, `PUSH_CRON_SECRET` tanımlı | Geçti | Değerler yazılmaz. Dashboard'dan secret eklemek için Supabase'de Owner ya da Administrator rolü gerekir; Developer rolü ekleyemez. |
| §4 Yayım | `--no-verify-jwt` ile yayımlandı | Geçti | Docker kapalıyken CLI dosyaları doğrudan yükledi (`deno.json`, `index.ts`, `gonderim.ts`). CLI 3.5.0 `--project-ref` için "v4'te kaldırılacak, `--remote=<ref>` kullanın" uyarısı veriyor; yayımı etkilemedi. |
| §5 Elle tur (bekleyen yok) | `ayrilan: 0`, hata yok | Geçti | Tüm sayılar 0, `durduruldu` ve `sure_doldu` false. Başlıktaki değer yanlışken 401 döndü. Doğru değerle `Authorization` başlığı olmadan yanıt geldi; JWT doğrulaması kapalı (§4'teki "Doğrulanacak" maddesi). |
| §6 FCM kabul | `sent`, `fcm_kabul = true` | Geçti | Üç deneme (04:08, 04:10, 04:11): üçü de `sent`, `attempts = 1`, `fcm_kabul = true`, `last_error` boş. Her turda `ayrilan: 1`, `gonderilen: 1`. |
| §6 Telefonda: uygulama kapalı | Bildirim göründü | Geçti | Bildirim ana ekranın üstünde çıktı; dokununca uygulama açılıp Uyarı Geçmişi'ne gitti. `docs/ekran_goruntuleri/sprint7_fcm/04_…`, `docs/ekran_goruntuleri/sprint7_fcm/05_…` |
| §6 Telefonda: arka planda | Bildirim göründü | Geçti | Dokununca Uyarı Geçmişi açıldı, liste sunucudan okundu. `docs/ekran_goruntuleri/sprint7_fcm/02_…`, `docs/ekran_goruntuleri/sprint7_fcm/03_…` |
| §6 Telefonda: ön planda | Bildirim göründü (#125'in köprüsüyle) | Geçti | `docs/ekran_goruntuleri/sprint7_fcm/01_…` |
| §6 Kilit ekranında ilaç adı | Görünmüyor | Geçti (bildirim metni) | Başlık "Yakın uyarısı (DEMO)", metin "Takip ettiğiniz kişinin bir doz onayı kaydedilmedi. Ayrıntı için uygulamayı açın.": ilaç ve hasta adı yok. Kilit ekranı ayrıca denenmedi. |
| §7 Zamanlayıcı | `cron.job`'da tek satır, etkin | | |
| §8 `net._http_response` | 200 | | |

**§6 deneme ortamı:** Android Studio emülatörü (Medium Phone, API 37, Google Play imajı) ve `v0.6.0` Release
APK'sı (Firebase'li). Kalıcı test hesapları yerine iki yeni deneme hesabı kullanıldı; bağlantı uygulamadaki
davet akışıyla kuruldu (hasta: Yakınımı ekle → yakın: Daveti okut → Davet kodunu elle gir). Uyarılar §6.1'deki
DEMO uyarısıyla yazıldı, gönderim §5'teki elle turla yapıldı. Emülatör gerçek telefon yerine geçmez; iki
gerçek telefonla deneme #77'de.

## Bilinen sınırlar

- **Gecikme:** En fazla yaklaşık 1 dakika. Buna olayın kendisinin yazılma gecikmesi eklenir: onaylanmamış doz
  olayı planlanan saatten 60–75 dakika sonra yazılır (docs/31).
- **60 dakikalık pencere:** Gönderim 60 dakikadan uzun durursa (fonksiyon kapalı, anahtar bozuk) o aradaki
  uyarılar telefona gitmez. Uygulamada görünmeye devam ederler.
- **Çift bildirim olasılığı:** FCM mesajı kabul ettikten sonra sonuç veritabanına yazılamazsa satır `sending`
  kalır ve 5 dakika sonra yeniden gönderilir. `tag` aynı olduğu için telefonda ikinci bir bildirim satırı
  oluşmaz; mevcut bildirim yenilenir.
- **Yalnız Android:** iOS için APNs anahtarı tanımlı değil. iOS token'larına gönderim FCM'den hata alır ve
  `failed` olarak kaydedilir.
- **Kimlik hatasında deneme harcanır:** Bilet alındıktan sonra FCM kimlik hatası verirse o turda ayrılan satırlar
  birer deneme kaybeder (tur durdurulur, FCM'e tekrar tekrar gidilmez).
- **Kapasite:** Tur başına en fazla 50 gönderim (dakikada 50). Demo için yeterli.
- **Süre sınırında deneme harcanır:** 100 saniyede gönderilemeyen satırlar `failed` yazıldığı için birer deneme
  kaybeder. FCM uzun süre yavaş kalırsa bazı satırların 3 denemesi bitebilir; uygulamada görünmeye devam ederler.
- **CI ve canlı ortam:** CI'daki SQL testleri ve Deno testleri gerçek Supabase'e, Firebase'e ya da Google'a
  bağlanmaz. Yeşil CI, §5–§8'in yerini tutmaz.

## Testler

**SQL:** `supabase/tests/alert_push_deliveries.sql` (CI'daki `sql-tests` işinde çalışır)

| Bölüm | Kontrol |
|---|---|
| 1 | RLS açık; `anon`/`authenticated` tabloya ve fonksiyonlara erişemez; `service_role` erişir; fonksiyonlar security invoker, `search_path` sabit |
| 2 | Giriş yapmış kullanıcı ayırma yapamaz, kaydı okuyamaz |
| 3 | İlk tur yalnızca aktif yakınların telefonlarına; iptal edilmiş, bekleyen, ilgisiz kullanıcı ve 60 dakikadan eski uyarı hariç; tabloda token değil özet var; ikinci tur aynı çifti vermez |
| 4 | `sent` mesaj adı ister; bilinmeyen durum reddedilir; sonuçlanmış satır yeniden yazılmaz |
| 5 | Geçici hata: 2. ve 3. deneme, sonra durur; hata metni 500 karakterle sınırlı |
| 6 | Geçersiz token silinir, kayıt kalır, yeniden gönderim yok |
| 7 | `sending`'de 5 dakikadan uzun kalan satır yeniden alınır, daha kısa kalan alınmaz; hakkı bitmiş olan `failed` + `yarida_kaldi` olur, asılı kalmaz |
| 8 | Hata sonrası bağlantı iptal edilirse yeniden deneme yapılmaz; o sırada yarıda kalan satır da `failed` olur |
| 9 | Aynı telefonda çıkış + yeniden giriş: gönderilmiş uyarı tekrar gitmez, yarım kalan deneme yeni satırla sürer |
| 10 | Telefon başka hesaba geçtiyse eski hesabın uyarısı o telefona gitmez |
| 11 | Limit uygulanır; geçersiz limit ve pencere reddedilir |

**Deno:** `supabase/functions/send-alert-push/gonderim_test.ts` (CI'daki `edge-function-tests` işinde çalışır;
ağa çıkmaz, sahte `fetch` kullanır). Servis hesabı denetimi, JWT imzasının açık anahtarla doğrulanması, bilet
isteğinin biçimi, mesaj içeriği (ilaç adı yok, DEMO etiketi, "alınmadı" yerine "onay kaydedilmedi"), FCM hata
kodlarının sınıflandırılması, turun çağrı sırası, kimlik hatasında durma, süre sınırında durma, ağ hatası ve sonuç
yazılamama durumları.

**Yerelde ayrıca denenenler (CI'da yok):**
- İki eş zamanlı tur aynı satırı iki kez almadı.
- Gerçek PostgreSQL üzerinde sahte Google/FCM sunucusuyla uçtan uca iki tur çalıştırıldı: ilk turda 2 `sent`,
  1 `invalid_token` (token silindi), ikinci turda 0.
- `index.ts` için GET (405), sırsız ortam (500), yanlış ya da eksik sır (401) ve eksik servis hesabı denendi.
- Günlüklerde sır ve token görünmediği kontrol edildi.
