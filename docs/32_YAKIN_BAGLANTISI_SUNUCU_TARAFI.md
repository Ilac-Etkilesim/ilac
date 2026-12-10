# Sprint 6 — Hasta–yakın bağlantısının sunucu tarafı (Metehan)

**İlgili Issue:** #99 ([S6-02] Hasta–yakın bağlantısının sunucu tarafı)
**Bu fonksiyonları kullanacaklar:** Afra (#100, PR #108 yakın yönetimi ekranı), yakın tarafında kod girme ekranı
**Teknik gözden geçiren:** Eray
**Dosyalar:**
- `supabase/migrations/20261210_011_caregiver_invites.sql` — migration (001'den sonra; 002–008'e bağımlı değil)
- `supabase/tests/caregiver_invites.sql` — senaryo testleri (kendi kendini geri alır; 001 + 002 + 011 ister)

> **Durum: `ilac-dev`'e uygulandı (8 Aralık 2026); `caregiver_invites.sql` testi geçti.**
> İki hesaplı canlı kontrol ve regresyon testleri henüz yapılmadı (aşağıdaki sonuç tablosu).
> Numara: 008 dev'de; 009 ve 010 açık PR'larda alındığı için 011. Tarih öneki `20261210`
> diğer migration'larla çakışmıyor.

## Ne değişti?

| Konu | Değişiklik |
|---|---|
| Davet kodları | Yeni `public.caregiver_invites` tablosu. Hastanın ürettiği kodun **yalnızca sha256 özeti** saklanır; son geçerlilik (`expires_at`), kullanılma zamanı (`used_at`) ve kullanan (`used_by`) tutulur. RLS açık, politika yok, `anon`/`authenticated` için hiçbir yetki yok: tabloya yalnızca fonksiyonlar erişir. |
| `caregiver_links` | `accepted_at` (son bağlanma) ve `revoked_at` (iptal) sütunları eklendi. Önceden var olan aktif satırlarda `accepted_at = created_at` yapıldı. İstemci yetkileri **değişmedi** (yalnızca select). |
| `create_caregiver_invite()` | Hasta tek kullanımlık, 24 saatlik kod üretir. Aynı anda en fazla 3 geçerli kod. |
| `accept_caregiver_invite(p_code)` | Yakın kodu girer; kod tek seferde tüketilir, bağlantı `active` olur. |
| `revoke_caregiver_link(p_link_id)` | Hasta bağlantıyı `revoked` yapar; yakın aynı anda hiçbir şey göremez. |
| `list_my_caregivers()` | Hasta **yalnızca kendi** bağlantılarını, yakının **yalnızca görünen adıyla** listeler (ekip kararı, PR #111 incelemesi). `profiles` politikası değişmedi. |
| `can_view_patient()` | **Değişmedi.** 001'deki hâli yalnızca `status = 'active'` bağlantıyı kabul ediyor; bu kabul kriterini zaten karşılıyor. Test 1m bunu ayrıca kontrol ediyor. |
| Okuma politikaları | **Dokunulmadı.** Yakın, bağlantı aktifken yalnızca mevcut RLS'in izin verdiklerini görür: hastanın profili, ilaçları, doz onayları ve kendisine yazılmış uyarılar. |

## Tasarım kararları

**Neden `security definer`?**
`caregiver_links` ve `caregiver_invites` tablolarına istemcinin yazma yetkisi yok ve olmamalı. Hastaya `caregiver_links` üzerinde update yetkisi verseydik iptal ettiği bağlantıyı yakının onayı olmadan yeniden `active` yapabilirdi; yakına insert yetkisi verseydik herhangi bir hastaya kendini bağlayabilirdi. Bu yüzden üç fonksiyon da sahibi adına çalışıyor. Önlemler: `search_path = public, pg_temp` sabit, her fonksiyon `auth.uid()` ile sahipliği açıkça kontrol ediyor, `public`/`anon`'dan `execute` alındı, yalnızca `authenticated`'a verildi. `confirm_dose()` (006) gibi `security invoker` yapılamadı, çünkü çağıranın gereken yazma yetkisi yok.

**Kod biçimi ve rastgelelik**
- 8 karakter, karışmayan harf ve rakamlardan (`I`, `L`, `O`, `0`, `1` yok): 31⁸ ≈ 8,5 × 10¹¹ olasılık.
- Ekranda okunması kolay olsun diye `ABCD-EFGH` biçiminde döner. Girişte büyük/küçük harf, boşluk ve tire fark etmez (`abcd efgh` da kabul edilir).
- Rastgelelik `gen_random_uuid()`'in güvenli rastgele baytlarından gelir; `random()` kullanılmadı. Her karakter eşit olasılıklı (248'in üstündeki baytlar atılıyor).
- **pgcrypto kullanılmadı:** Supabase'te pgcrypto `extensions` şemasında; sabit `search_path` ile görünmüyor. `gen_random_uuid()`, `uuid_send()` ve `sha256()` PostgreSQL çekirdeğinde var, hem Supabase'te hem CI taklidinde çalışıyor.

**Neden kodun özeti saklanıyor?**
Tablo Dashboard'da, yedeklerde veya bir sorgu çıktısında görünse bile geçerli kodlar okunamasın diye. Sınırı: Kod uzayı küçük olduğu için tuzsuz sha256 özeti, tabloyu ele geçiren birine karşı kaba kuvvetle çözülebilir. Bu yüzden asıl koruma kısa ömür (24 saat) ve tek kullanım. Gizli bir "pepper" eklemek repoya gizli değer koymayı gerektireceği için yapılmadı.

**Geçerlilik: 24 saat.** Kod genelde mesajla paylaşılacak; yakının hemen o anda uygulamayı açamayabileceği düşünüldü. PR #108'deki demo kod 15 dakika gösteriyor; o yalnızca temsili veri. Süre değişecekse migration'daki `v_gecerlilik` ve dönüşteki `valid_hours` birlikte değişmeli.

**En fazla 3 geçerli kod.** Hasta aynı anda birden fazla yakını davet edebilsin, ama sınırsız kod üretilerek tahmin edilebilecek kod sayısı büyümesin diye. Sayım, hastanın profil satırı kilitlenerek yapılıyor: aynı anda gelen iki istek sınırı aşamaz. Kodu iptal etme fonksiyonu yok; kod kullanılınca veya süresi dolunca yer açılır.

**Tek kullanım nasıl sağlanıyor?**
Kod tek bir update ifadesiyle kontrol edilip "kullanıldı" işaretleniyor (`where used_at is null and expires_at > now() and patient_id <> auth.uid()`). Aynı kodla aynı anda gelen iki istekten ikincisi satır kilidini bekliyor, sonra koşulu yeniden değerlendiriyor ve satır bulamıyor. Bağlantı satırı da tek ifadelik `insert ... on conflict (patient_id, caregiver_id) do update` ile açılıyor; aynı yakın aynı hastanın iki farklı koduyla aynı anda gelse bile ikinci satır açılmıyor. İkisi de yerelde iki ayrı oturumla denendi (aşağıda).

**Hata mesajları neyi açığa çıkarıyor?**
Hatalı, süresi dolmuş, kullanılmış ve hiç olmayan kod **aynı** `davet_kodu_gecersiz` hatasını veriyor: kodu tahmin etmeye çalışan biri hangi kodların var olduğunu öğrenemez. Tek istisna, hastanın kendi geçerli kodunu girmesi (`kendi_davet_kodun`); bu yalnızca kodun sahibine kendi kodunu söyler. İptal tarafında "olmayan", "başka hastanın" ve "yakının kendisinin denediği" bağlantı aynı `baglanti_bulunamadi` hatasını veriyor. Fonksiyonlar başka hasta veya bağlantı bilgisi döndürmüyor.

**Zaten bağlı yakın kod girerse** `zaten_bagli` döner ve kod yine tüketilir (tek kullanım kuralı istisnasız).

**İptal ve yeniden davet**
İptal satırı silmez: `status = 'revoked'`, `revoked_at = now()`. `can_view_patient()` aynı anda `false` döner; yakın hastanın profilini, ilaçlarını, doz onaylarını ve uyarılarını göremez. 007'deki olay fonksiyonları (`record_major_interaction_alerts`, `record_unconfirmed_dose_alerts`) yalnızca `status = 'active'` bağlantıya yazdığı için iptal edilen yakına yeni olay gitmez. `caregiver_links`'te `unique (patient_id, caregiver_id)` olduğu için yeniden davette yeni satır açılmaz; aynı satır tekrar `active` olur, `accepted_at` yenilenir, `revoked_at` boşalır, `created_at` ilk bağlantı zamanı olarak kalır. Eski usul `pending` satırlar da davetle `active` olur. Yeni akış `pending` durumunu kullanmıyor (hastanın kod üretmesi onun onayı, yakının kodu girmesi yakının onayı).

**Yalnızca hasta iptal eder.** Issue kapsamı bu. Yakının kendini bağlantıdan çıkarması istenirse ayrı bir fonksiyon gerekir (ekip kararıyla şimdilik ertelendi).

**Ekip kararları (PR #111 incelemesi):** 24 saatlik geçerlilik ve hasta başına 3 geçerli kod sınırı kalıyor. Kodu iptal etme fonksiyonu ve yakının kendini çıkarması şimdilik yapılmayacak (bilinen sınırlar). Yakının adı için `profiles` politikası genişletilmeyecek; yalnızca aşağıdaki dar fonksiyon eklendi.

**Yakının adı: neden ayrı bir fonksiyon?**
`profiles_read_own_or_linked` politikası hastanın yakınının profilini okumasına izin vermiyor (`can_view_patient(id)` yakını hasta saymaz). Politikayı genişletmek, hastaya yakının profil satırının tamamını (bugün ve ileride eklenecek her sütunu) açardı. Bunun yerine `list_my_caregivers()` eklendi:
- yalnızca `patient_id = auth.uid()` olan bağlantılar döner; bir yakın çağırırsa hastalarına dair hiçbir şey gelmez, yalnızca kendisinin hasta olduğu bağlantılar gelir (çoğu yakın için boş liste);
- yakının profilinden yalnızca `display_name` döner, başka sütun yok;
- `security definer` (yakının adını okumak için gerekli), `stable`, `search_path` sabit; yalnızca `authenticated` çalıştırır.
Test 13e, hastanın yakınının profilini doğrudan `select` ile hâlâ göremediğini kontrol ediyor.

**Listede hangi durumlar var?** Hepsi: `active`, `pending` ve `revoked`. Hasta geçmişte kime erişim verdiğini ve kimin erişimini kaldırdığını görebilsin diye. Aktif satırlar başta, sonra son bağlanma (yoksa oluşturma) zamanına göre yeniden eskiye. PR #108'deki ekran şu an yalnızca **aktif** yakınları listeliyor (sorguda `status = 'active'` filtresi var, iptalden sonra satırı listeden çıkarıyor). Bu yüzden ekran bu fonksiyona geçerken **`status == 'active'` ile süzmeli**; süzmezse iptal edilmiş yakın "bağlı" gibi görünür. İptal edilenler istenirse ayrı bir "Erişimi kaldırılanlar" bölümünde gösterilebilir.

## Flutter tarafı için fonksiyon sözleşmesi

```dart
// Hasta: davet kodu üret
final davet = await supabase.rpc('create_caregiver_invite');
// davet['code'] -> 'ABCD-EFGH', davet['expires_at'] -> '2026-12-11T10:00:00+00:00'

// Yakın: kodu gir
final sonuc = await supabase.rpc('accept_caregiver_invite',
    params: {'p_code': girilenKod});
// sonuc['result'] -> 'baglandi' | 'zaten_bagli'

// Hasta: bağlantıyı iptal et
final iptal = await supabase.rpc('revoke_caregiver_link',
    params: {'p_link_id': link.id}); // caregiver_links.id
// iptal['result'] -> 'iptal_edildi' | 'zaten_iptal'
```

### `create_caregiver_invite()` — parametre yok

| Alan | Örnek | Açıklama |
|---|---|---|
| `invite_id` | uuid | Davet satırının kimliği |
| `code` | `ABCD-EFGH` | Yakına gösterilecek kod. **Yalnızca bu yanıtta döner, sunucuda saklanmaz**; ekran kapatılırsa yeniden gösterilemez, yeni kod üretilir. |
| `expires_at` | timestamptz | Son geçerlilik (üretimden 24 saat sonra) |
| `valid_hours` | `24` | Geçerlilik süresi (saat) |
| `message` | `Davet kodunuz oluşturuldu. ...` | Ekranda gösterilebilecek Türkçe metin |

### `accept_caregiver_invite(p_code text)`

| Parametre | Tip | Açıklama |
|---|---|---|
| `p_code` | text | Yakının girdiği kod. Büyük/küçük harf, boşluk ve tire fark etmez. |

| Alan | Örnek | Açıklama |
|---|---|---|
| `result` | `baglandi` / `zaten_bagli` | Yeni bağlantı (veya iptal/bekleyen bağlantı yeniden etkinleşti) / zaten bağlıydı |
| `link_id` | uuid | `caregiver_links.id` |
| `patient_id` | uuid | Bağlanılan hasta |
| `patient_display_name` | `Ayşe` | Hastanın görünen adı (bağlantı aktif olduğu için yakın bunu RLS ile zaten görebiliyor) |
| `status` | `active` | Bağlantı durumu |
| `accepted_at` | timestamptz | Son bağlanma zamanı |
| `message` | `Bağlantı kuruldu. ...` | Türkçe metin |

### `revoke_caregiver_link(p_link_id uuid)`

| Parametre | Tip | Açıklama |
|---|---|---|
| `p_link_id` | uuid | İptal edilecek `caregiver_links.id` (hastanın kendi bağlantısı) |

| Alan | Örnek | Açıklama |
|---|---|---|
| `result` | `iptal_edildi` / `zaten_iptal` | İptal edildi / daha önce iptal edilmişti (ikisi de başarı; yeniden deneme güvenli) |
| `link_id` | uuid | Bağlantı kimliği |
| `caregiver_id` | uuid | İptal edilen yakın |
| `status` | `revoked` | Her başarılı çağrıdan sonra `revoked` |
| `revoked_at` | timestamptz | İptal zamanı |
| `message` | `Yakınınızın erişimi kaldırıldı; ...` | Türkçe metin |

### `list_my_caregivers()` — parametre yok

Tablo döndürür (PostgREST'te satır listesi; boş olabilir). Yalnızca çağıranın hasta olduğu bağlantılar.

| Alan | Örnek | Açıklama |
|---|---|---|
| `link_id` | uuid | `caregiver_links.id` — `revoke_caregiver_link(p_link_id)`'e bu verilir |
| `caregiver_id` | uuid | Yakının kullanıcı kimliği |
| `caregiver_display_name` | `Mehmet` | Yakının görünen adı (profilinden dönen tek alan; boş metin olabilir) |
| `status` | `active` / `pending` / `revoked` | Bağlantı durumu |
| `created_at` | timestamptz | İlk bağlantı satırının oluşturulma zamanı |
| `accepted_at` | timestamptz / null | Son bağlanma zamanı (yeniden davette yenilenir) |
| `revoked_at` | timestamptz / null | İptal zamanı; aktif satırda boş |

Sıralama: aktifler önce, sonra `accepted_at` (yoksa `created_at`) yeniden eskiye.

### Hata durumları

`PostgrestException`: `code` = SQLSTATE, `message` = anahtar, `details` = Türkçe açıklama. Arayüz `message` anahtarına göre karar vermeli; `details` metni değişebilir.

| Fonksiyon | `code` | `message` | Ne zaman | Arayüz önerisi |
|---|---|---|---|---|
| dördü de | `28000` | `oturum_yok` | Oturum yok / JWT'de kullanıcı yok | Giriş ekranına yönlendir |
| dördü de | `42501` | (PostgREST'in yetki mesajı) | anon (giriş yapmamış) çağrı | Giriş ekranına yönlendir |
| create | `P0001` | `davet_siniri` | Zaten 3 geçerli kod var | "En fazla 3 geçerli kod olabilir; biri kullanılınca veya süresi dolunca yenisini oluşturabilirsiniz" |
| create | `42501` | `profil_bulunamadi` | Hesabın `profiles` satırı yok (003 sonrası beklenmez) | Genel hata |
| accept | `22004` | `davet_kodu_bos` | Kod boş / yalnızca boşluk ve tire | "Davet kodunu giriniz" |
| accept | `P0001` | `davet_kodu_gecersiz` | Kod hatalı, süresi dolmuş, kullanılmış **veya** hiç yok | "Kod geçersiz; hastadan yeni kod isteyin" |
| accept | `P0001` | `kendi_davet_kodun` | Hasta kendi kodunu girdi | "Bu kodu siz oluşturdunuz; yakınınız girmeli" |
| revoke | `22004` | `baglanti_id_bos` | `p_link_id` boş | Programlama hatası |
| revoke | `42501` | `baglanti_bulunamadi` | Bağlantı yok, başka hastanın **veya** çağıran yakının kendisi | "Bağlantı bulunamadı" + listeyi yenile |

**İfade kuralı:** İptal başarısız olursa arayüz "erişim kaldırıldı" dememeli (PR #108 bunu zaten uyguluyor). `zaten_iptal` de başarıdır.

### Bağlı yakın listesi

Liste `list_my_caregivers()` ile alınır (yukarıda). Doğrudan `caregiver_links` okumak da hâlâ mümkün (`caregiver_links_read`), ama o yolla yakının adı gelmez.

### Flutter (#108) için

- `caregiver_links` + `profiles` gömülü sorgusu yerine `await supabase.rpc('list_my_caregivers')` çağrılmalı; gömülü `profiles` alanı RLS yüzünden `null` gelir.
- Yanıttaki satırlarda kimlik alanı `id` değil **`link_id`**, ad alanı **`caregiver_display_name`**. `CaregiverLink.tryFromJson` buna göre okumalı (şu an `id` ve `caregiver.display_name` / `caregiver_name` / `display_name` arıyor).
- "Bağlı yakınlar" listesi için `status == 'active'` olan satırlar alınmalı; fonksiyon iptal edilenleri de döndürür.
- Bağlantı tarihi olarak **`accepted_at`** okunmalı (`created_at` yeniden davette ilk bağlantı tarihi olarak kalır). Model zaten `connected_at ?? accepted_at ?? created_at` sırasıyla okuyor.
- İptal için `revoke_caregiver_link` çağrısına `link_id` değeri verilir.

## PR #108 ile uyum

| Konu | PR #108 | Bu migration | Durum |
|---|---|---|---|
| Kod üretme RPC adı | `create_caregiver_invite`, parametresiz | Aynı | Uyumlu |
| Kod üretme dönüşü | `code` (veya `invite_code`), `expires_at` (veya `valid_until`) | `code`, `expires_at` | Uyumlu |
| İptal RPC adı ve parametre | `revoke_caregiver_link`, `{'p_link_id': link.id}` | Aynı | Uyumlu |
| Liste sorgusu | `caregiver_links` select, `patient_id` + `status = 'active'` filtresi | Tablo ve politika aynı | Uyumlu |
| Bağlanma tarihi | `connected_at ?? accepted_at ?? created_at`, ama select'te yalnızca `created_at` var | `accepted_at` eklendi | **Öneri:** select'e `accepted_at` eklenmeli; yoksa yeniden davette ilk bağlantı tarihi görünür |
| Yakının adı | `caregiver:profiles!caregiver_links_caregiver_id_fkey(display_name)` | `profiles` politikası **değişmedi**; ad `list_my_caregivers()` ile gelir | **PR #108'de değişiklik gerekiyor:** gömülü alan `null` gelir. Ekran `rpc('list_my_caregivers')`'e geçmeli, `link_id` / `caregiver_display_name` okumalı, `status == 'active'` süzmeli (yukarıdaki "Flutter (#108) için"). |
| Hata eşleme | `42501` ve `28000` → oturum/yetki mesajı | `baglanti_bulunamadi` de `42501` | Küçük fark: "bulunamadı" durumunda ekran yetki hatası metni gösterir; ekranda yine "izin değiştirilmedi" denir, yanlış bilgi verilmez |
| Yakın tarafı kod girme | PR'da yok | `accept_caregiver_invite(p_code)` | Ayrı ekran gerekiyor |

## Testleri çalıştırma

### Yerelde / CI'da

CI (`.github/workflows/supabase-sql-tests.yml`) düz PostgreSQL 17 üzerinde sırasıyla taklit katmanını, `supabase/migrations/*.sql` dosyalarının hepsini ad sırasıyla, test kataloğunu ve seed'leri, sonra `supabase/tests/*.sql` dosyalarını çalıştırıyor. `caregiver_invites.sql` bu sıraya kendiliğinden giriyor.

### Yerel ön doğrulama (8 Aralık 2026)

Bilgisayarımda Docker/psql olmadığı için docs/20'deki gibi PyPI `pgserver` paketinin içindeki gömülü PostgreSQL 16.2 (Windows) kullanıldı; CI'daki adımlar aynı sırayla, repodaki taklit katmanıyla çalıştırıldı. Repoya bir şey eklenmedi.

| Adım | Sonuç |
|---|---|
| taklit → 001 … 008 → 011 → test kataloğu → seed'ler | Hatasız |
| 10 test dosyasının hepsi | Hepsi GEÇTİ (`YAKIN DAVETİ SENARYOLARI GEÇTİ` dahil; `rls_scenarios`, `alert_events`, `confirm_dose` regresyon yok) |
| 011 ikinci kez uygulandı, testler yeniden | Hatasız, hepsi GEÇTİ (tekrar çalıştırılabilir) |
| Yalnızca taklit → 001 → 002 → 011 | `caregiver_invites` ve `rls_scenarios` GEÇTİ |
| Eş zamanlılık (iki ayrı oturum, ilk oturum transaction'ı 3 sn açık tuttu) | Aynı kod iki kişi: ilki `baglandi`, ikincisi bekledi ve `davet_kodu_gecersiz` aldı. Aynı yakın, aynı hastanın iki kodu: `baglandi` + `zaten_bagli`, tek bağlantı satırı. |
| Negatif kontroller (migration bilerek bozuldu, her seferinde tüm zincir yeniden) | `used_at is null` silinince 5a, `expires_at > now()` silinince 6a, iptaldeki `patient_id = v_uid` silinince 8a, tablo `revoke`'u silinince 1h, kendi kodu koşulu silinince 2d, sınır 1000 yapılınca 7b, anon `revoke`'u silinince 1e **başarısız** oldu |
| `list_my_caregivers()` eklendikten sonra (aynı gün, ekip kararı) | Tüm zincir yeniden: 10 test dosyasının hepsi GEÇTİ; 011 ikinci kez uygulanınca da hepsi GEÇTİ |
| `list_my_caregivers()` negatif kontrolleri | `patient_id = v_uid` filtresi silinince 13d, filtre "hasta veya yakın" yapılınca 13f, dönüşe fazladan bir profil sütunu eklenince 13b, anon `revoke`'u silinince 13c **başarısız** oldu |

CI PostgreSQL 17 kullanıyor, yerel deneme 16.2; bu deneme canlı doğrulamanın yerini tutmaz.

### `caregiver_invites.sql` neyi kontrol ediyor?

| Grup | Kontroller |
|---|---|
| 1 — Yapı | üç fonksiyon tek sürüm, imzalar, definer + sabit `search_path`, authenticated çalıştırır / anon çalıştıramaz; `caregiver_invites` RLS açık, politika yok, istemci yetkisi yok, düz kod sütunu yok; `caregiver_links` istemciye hâlâ salt okunur; `can_view_patient` yalnızca `active` |
| 2 — Hasta A | kod biçimi ve 24 saat; tabloyu okuyamaz; `caregiver_links`'e yazamaz; kendi kodunu kullanamaz |
| 3 — Saklama | yalnızca sha256 özeti; düz kod hiçbir sütunda yok; kendi kodunu deneme kodu tüketmedi |
| 4 — Yakın Y | bağlanmadan önce hiçbir şey görmez; küçük harf/boşluklu kodla bağlanır; sonra ilaç, doz onayı, profil ve uyarıyı görür; bağlı olmadığı hastayı görmez |
| 5 — Kişi Z | kullanılmış, olmayan, bozuk, fazla uzun kod → aynı hata; boş/null kod; başka bağlantıları göremez |
| 6 — Süre | süresi dolmuş ve tam şimdi dolan kod reddedilir |
| 7 — Sınır | 3 geçerli koddan sonra `davet_siniri`; zaten bağlı yakın → `zaten_bagli`, kod tüketilir; ikinci yakın bağlanır |
| 8 — İptal | yakın ve başka hasta iptal edemez, doğrudan update yok; hasta iptal eder, ikinci çağrı `zaten_iptal`; iptalden sonra yakın hiçbir şeyi görmez; diğer yakın etkilenmez |
| 9 — Yeniden davet | aynı satır yeniden `active`, `revoked_at` boş |
| 10 — Pending | eski `pending` satır davetle `active` olur |
| 11 — Oturumsuz / anon | `oturum_yok` / yetki hatası |
| 12 — Son durum | A'nın iki aktif bağlantısı, `accepted_at` dolu |
| 13 — `list_my_caregivers()` | tek sürüm, parametresiz, definer + stable + sabit `search_path`; dönüş tam olarak yedi sütun (profilden yalnızca ad); A üç yakınını adıyla görür (iptal edilen dahil, aktifler önce); A yakınının profilini doğrudan select ile hâlâ göremez; başka hasta B yalnızca kendi yakınını görür; yakın Y hastasının diğer yakınlarını görmez (boş liste); oturumsuz `oturum_yok`; anon çalıştıramaz |

## ilac-dev'e uygulama

**8 Aralık 2026'da uygulandı.** Adımlar kayıt olarak duruyor; sonuçlar aşağıdaki tabloda.

1. **Ekipten açık onay al** (CLAUDE.md) — Issue #99'a "011 uygulanıyor" yorumu yaz. Onay yoksa durma noktası burası.
2. SQL Editor'de `select version();` ile sürümü not et. Takip tablosunu kontrol et:
   `select version, name from supabase_migrations.schema_migrations order by version;`
   011 yalnızca 001'e bağımlı. 009 ve 010 (açık PR'lar) uygulanmamışsa 011 yine çalışır; ancak takip tablosunda `20261210`, `20261208`/`20261209`'dan önce kaydedilirse Supabase CLI onları "sırası bozuk" sayar. Mümkünse önce onlar uygulanmalı; yapılamıyorsa sonuç tablosuna not et.
3. Nesnelerin daha önce oluşturulmadığını kontrol et (satır gelmemeli):
   ```sql
   select proname from pg_proc where proname in
     ('create_caregiver_invite', 'accept_caregiver_invite', 'revoke_caregiver_link',
      'list_my_caregivers');
   select to_regclass('public.caregiver_invites');
   ```
4. `supabase/migrations/20261210_011_caregiver_invites.sql` dosyasının **tamamını** SQL Editor'e yapıştırıp çalıştır. Hata olursa dur, çıktıyı Issue #99'a yaz.
5. Takip tablosuna kaydet:
   `insert into supabase_migrations.schema_migrations (version, name) values ('20261210', '011_caregiver_invites');`
6. `supabase/tests/caregiver_invites.sql` dosyasının tamamını çalıştır. Sonda **`YAKIN DAVETİ SENARYOLARI GEÇTİ`** görülmeli (betik `rollback` ile biter).
7. Regresyon: `rls_scenarios.sql`, `confirm_dose.sql`, `alert_events.sql` (007 uygulanmışsa), `catalog_rls.sql`.
8. Supabase Dashboard → Advisors → Security'de yeni bir uyarı çıkmadığına bak (`caregiver_invites` için "RLS enabled, no policy" bilgi notu beklenir; bilinçli).
9. İki hesapla canlı kontrol (aşağıda), sonuç tablosunu doldur, Issue #99'a yaz.
10. Uygulamada yalnızca **publishable key** kullanılır. `service_role` anahtarı hiçbir dosyaya, PR'a veya mesaja yazılmaz.

**Geri alma (gerekirse, yine onayla):**
```sql
drop function if exists public.list_my_caregivers();
drop function if exists public.revoke_caregiver_link(uuid);
drop function if exists public.accept_caregiver_invite(text);
drop function if exists public.create_caregiver_invite();
drop table if exists public.caregiver_invites;
alter table public.caregiver_links
  drop column if exists accepted_at,
  drop column if exists revoked_at;
delete from supabase_migrations.schema_migrations where version = '20261210';
```
Geri almada `caregiver_links` satırları silinmez; davetle açılmış bağlantılar `active`, iptal edilenler `revoked` olarak kalır.

### İki hesaplı canlı kontrol (uygulamadan sonra)

docs/15'teki kalıcı test hesabı = hasta A, ikinci bir test hesabı = yakın Y (parolalar hiçbir yere yazılmaz). Ekranlar hazır değilse SQL Editor'de, transaction içinde ve sonda `rollback` ile:

```sql
begin;
set local role authenticated;
-- Hasta A
select set_config('request.jwt.claims', '{"sub":"<A_KULLANICI_ID>","role":"authenticated"}', true);
select public.create_caregiver_invite();          -- code ve expires_at'i not et: <KOD>
-- Yakın Y
select set_config('request.jwt.claims', '{"sub":"<Y_KULLANICI_ID>","role":"authenticated"}', true);
select public.accept_caregiver_invite('<KOD>');   -- result = baglandi, link_id'yi not et
select public.can_view_patient('<A_KULLANICI_ID>');  -- true
select public.accept_caregiver_invite('<KOD>');   -- HATA: davet_kodu_gecersiz (kullanılmış)
-- Hasta A
select set_config('request.jwt.claims', '{"sub":"<A_KULLANICI_ID>","role":"authenticated"}', true);
select public.revoke_caregiver_link('<LINK_ID>'); -- result = iptal_edildi
-- Yakın Y
select set_config('request.jwt.claims', '{"sub":"<Y_KULLANICI_ID>","role":"authenticated"}', true);
select public.can_view_patient('<A_KULLANICI_ID>');  -- false
select count(*) from public.patient_medications where patient_id = '<A_KULLANICI_ID>';  -- 0
rollback;
```

### Sonuç tablosu

**Uygulama durumu:** Uygulandı; test geçti. İki hesaplı kontrol ve regresyon bekliyor.
**Onay veren / tarih:** Ali (lider) — 8 Aralık 2026: "Eray onaylayınca uygulanabilir"; PR #111 aynı gün birleşti.
**Uygulama tarihi:** 8 Aralık 2026
**Uygulayan:** Metehan kontrol ettiğinde 011 takip tablosunda zaten kayıtlıydı (ilk uygulayan teyit edilmedi). Metehan aynı gün migration'ı yeniden çalıştırdı ve testi koştu.
**PostgreSQL sürümü (`select version();`):** Bu oturumda bakılmadı (6 Aralık'ta 17.12 idi, docs/20).

| Adım | Beklenen | Sonuç | Not |
|---|---|---|---|
| Uygulama öncesi takip tablosu ve nesne kontrolü | 011 nesneleri yok | Beklenenden farklı | Takip tablosunda 001–007, 009, 010 ve 011 (`20261210`) kayıtlıydı; 011 daha önce uygulanmış. 008 kayıtlı değil. Nesne sorgusu çalıştırılmadı |
| 011 hatasız uygulandı | Geçer | Geçti | Yeniden çalıştırıldı: `Success. No rows returned` (tekrar çalıştırılabilir olduğu canlıda da görüldü) |
| Takip tablosuna kaydedildi (`20261210`, `011_caregiver_invites`) | Evet | Evet | Kayıt zaten vardı; ikinci insert `23505 duplicate key` ile reddedildi, tablo değişmedi |
| `caregiver_invites.sql` | `YAKIN DAVETİ SENARYOLARI GEÇTİ` | Geçti | |
| `rls_scenarios.sql` | `TÜM SENARYOLAR GEÇTİ` | Bakılmadı | |
| `confirm_dose.sql` | `CONFIRM_DOSE SENARYOLARI GEÇTİ` | Bakılmadı | |
| `alert_events.sql` (007 uygulanmışsa) | `OLAY KAYDI SENARYOLARI GEÇTİ` | Bakılmadı | |
| İki hesaplı kontrol: bağlan → gör → iptal → göremez | Geçer | Bakılmadı | Ekranlar (PR #108) birleşince uygulama üzerinden yapılacak |
| Test verisi geri alındı (rollback) | Evet | Evet | Test betiği `rollback` ile bitiyor |
| `service_role` hiçbir yerde paylaşılmadı | Evet | Evet | |

## Bilinen sınırlar ve açık konular

- **Yakının adı yalnızca `list_my_caregivers()` ile görünür.** Ekip kararıyla `profiles` politikası genişletilmedi; doğrudan sorgu ve PR #108'deki gömülü sorgu adı `null` döndürür. İptal edilmiş bağlantılarda da yakının adı hastaya görünmeye devam eder (hastanın kendi geçmişi).
- **Deneme sınırı yok.** Yanlış kod denemeleri sayılmıyor (hata transaction'ı geri aldığı için sayaç tutmak ayrı bir yapı ister). Kod uzayı (≈ 8,5 × 10¹¹), hasta başına en fazla 3 geçerli kod ve 24 saat ömür tahmini pratikte zorlaştırıyor; Supabase'in API hız sınırları da devrede. Hasta sayısı büyürse yeniden bakılmalı.
- **Özetin sınırı:** tuzsuz sha256, tabloyu ele geçiren birine karşı kaba kuvvetle çözülebilir (yukarıda). Kısa ömür bu riski sınırlıyor.
- **Kodu iptal etme yok (ekip kararıyla ertelendi).** Hasta paylaştığı bir kodu geri çekemiyor; süresinin (24 saat) dolmasını beklemesi gerekiyor. Gerekirse `cancel_caregiver_invite()` eklenebilir.
- **Eski davet satırları silinmiyor.** Kullanılmış / süresi dolmuş satırlar birikir (satır başına birkaç yüz bayt). İleride zamanlanmış bir temizlik (ör. 30 günden eski satırlar) eklenebilir.
- **Yakın kendini çıkaramıyor (ekip kararıyla ertelendi).** Yalnızca hasta iptal edebiliyor.
- **Eski uyarılar:** İptal sonrası yakına daha önce yazılmış `alerts` satırları silinmiyor, yalnızca görünmez oluyor; aynı yakın yeniden bağlanırsa o eski satırları tekrar görür (iptal süresince yeni olay yazılmadığı için arada bir şey birikmez).
- Eş zamanlı iki `create_caregiver_invite()` çağrısının sınırı aşamaması profil satırı kilidine dayanıyor; bu senaryo yerelde ayrıca denenmedi.
