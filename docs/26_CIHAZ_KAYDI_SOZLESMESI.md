# Cihaz kaydı sözleşmesi — S7-05 ile S7-04 arasında

**Yazan:** Melike · **Issue:** #74 (S7-05) · **Karşı taraf:** Eray, #73 (S7-04)
**Durum:** Eray'ın PR #92 incelemesi (5 Aralık) işlendi; migration `008` ve SQL testi bu PR'da.
ilac-dev'e uygulanmadı; Metehan'ın onayı bekleniyor.

Issue #74 "cihaz kaydı sözleşmesi S7-04 ile koordine edilir" diyor, #73 ise
"S7-05 cihaz kaydı"na bağımlı görünüyor. İki görev birbirini beklememesi için
sözleşmeyi burada yazıya döküyorum.

## Neden gerekli

FCM bir cihaza bildirim gönderirken o cihazın token'ını ister. Sunucu tarafı
(Eray'ın Edge Function'ı) "şu yakına bildirim gönder" dediğinde, o yakının hangi
cihazlarda oturum açtığını bilmek zorunda. Bu bilgiyi tutan bir yer yok.

Bugünkü durum: `device_tokens` tablosu `dev`'de **yok**; bu PR'daki
`supabase/migrations/20261207_008_device_tokens.sql` ekliyor. Numara 008, çünkü
005 (#85), 006 (#93) ve 007 (#94) açık PR'larda alınmış durumda. Dosya ilk olarak
`20261206` önekiyle eklenmişti; bu, ilac-dev'de 007'ye ait sürüm olduğu için önek
`20261207` yapıldı (docs/19 §9, `supabase/ci/README.md`).

## Önerilen tablo

```sql
create table public.device_tokens (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  token      text not null unique,
  platform   text not null check (platform in ('android', 'ios', 'diger')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index device_tokens_user_id_idx on public.device_tokens (user_id);
```

Alan gerekçeleri:

| Alan | Neden |
|---|---|
| `token` **unique** | Aynı cihaz başka bir hesapla giriş yaparsa kayıt o hesaba taşınır. Tekil olmazsa iki hesaba birden bildirim gider. |
| `on delete cascade` | Hesap silinince cihaz kayıtları da gider. |
| `platform` | Gönderim tarafı yük biçimini platforma göre kurabilsin. |
| `updated_at` | Uzun süre güncellenmeyen token'lar ölü sayılabilsin. |

## Erişim kuralları

Uygulama tabloya **doğrudan yazmaz**. Tek yazma yolu `security definer` bir
fonksiyondur; `authenticated` rolünün tabloda yalnızca `select` ve `delete`
yetkisi var, ikisi de RLS ile kendi satırına sınırlı.

```sql
alter table public.device_tokens enable row level security;
revoke all on public.device_tokens from public, anon, authenticated;
grant select, delete on public.device_tokens to authenticated;

create policy device_tokens_select_own on public.device_tokens
  for select to authenticated using (user_id = auth.uid());
create policy device_tokens_delete_own on public.device_tokens
  for delete to authenticated using (user_id = auth.uid());
-- insert / update politikası bilerek yok
```

### Neden upsert değil fonksiyon (Eray'ın #92 bulgusu)

İlk taslakta uygulama `upsert` yapıyordu. Token başka hesaba aitken B aynı
telefonda giriş yapınca upsert A'nın satırını güncellemek zorunda; `update`
politikasındaki `using (user_id = auth.uid())` bunu reddediyor:
`new row violates row-level security policy (USING expression)`. Satır A'da
kalıyor ve A'nın bildirimleri B'nin elindeki telefona gitmeye devam ediyor.
Bu, çıkışta silmenin çalışmadığı her durumda yaşanır: oturum kendiliğinden
düştü, çıkış internet yokken yapıldı, uygulama verisi temizlendi.

Token'ı yalnızca o cihaz bildiği için "token'ı gösteren hesap sahibidir" kuralı
güvenlidir. Fonksiyon bu kuralı RLS'i aşarak uygular:

```sql
register_device_token(p_token text, p_platform text) returns jsonb
-- security definer, search_path sabit, yalnızca authenticated çağırabilir
```

| Durum | Davranış | Dönüş |
|---|---|---|
| Token yok | Satır açılır | `{"result": "kaydedildi"}` |
| Token aynı hesapta | `platform` ve `updated_at` tazelenir | `{"result": "kaydedildi"}` |
| Token başka hesapta | Sahibi çağıran hesap yapılır | `{"result": "tasindi"}` |
| Oturum yok | hata `42501 / oturum_gerekli` | — |
| Boş token | hata `22023 / token_bos` | — |
| Platform `android`/`ios`/`diger` değil | hata `22023 / platform_gecersiz` | — |

Hangi hesaptan taşındığı istemciye söylenmez; başka bir hesabın varlığı sızmaz.
Var olan satır `for update` ile kilitlenir, yeni satır `on conflict (token)` ile
açılır; aynı token için eş zamanlı iki çağrı ikinci satır açmaz.

Gönderimi yapan Edge Function (#73) `service_role` ile çalıştığı için RLS'i
aşar; FCM "token geçersiz" dediğinde o satırı silebilir.

### Test

`supabase/tests/device_tokens.sql` (CI'da otomatik): yetki ve RLS yapısı,
A'nın kaydı ve tazelemesi, doğrulama hataları, doğrudan insert/update engeli,
**aynı telefonun B'ye geçmesi** (satır taşınıyor, A'da kalmıyor), B'nin A'nın
diğer cihazını silememesi, anon'un fonksiyonu çağıramaması.

## Uygulamanın yaptığı çağrılar

`lib/services/device_token_service.dart` bu sözleşmeye göre yazıldı:

| Ne zaman | Çağrı |
|---|---|
| Giriş sonrası ve token yenilendiğinde | `rpc('register_device_token', {p_token, p_platform})` |
| Çıkışta | `delete` — `token` eşleşmesiyle (RLS kendi satırına sınırlar) |

Hesap kimliği istemciden gönderilmez; sunucu `auth.uid()` ile belirler.
Fonksiyon sunucuda henüz yoksa (`PGRST202`) servis `sunucuHazirDegil` döner,
"kaydedildi" demez.

Servis FCM'e bağımlı değil; token'ı metin olarak dışarıdan alıyor. Firebase
katmanı eklendiğinde yalnızca token'ı üreten taraf değişecek, bu sözleşme aynı
kalacak.

## Gizlilik notu

Çıkışta kaydın silinmesi önemli. Silinmezse kullanıcı çıkış yaptıktan sonra bile
o cihaza bildirim gitmeye devam eder. Ortak kullanılan bir telefonda bu, bir
kişinin ilaç bilgisinin başkasına görünmesi demektir.

## Kararlar (Eray ile, PR #92, 5 Aralık)

1. **Tabloyu kim yazdı:** Melike, bu PR'daki migration 008. Metehan'ın
   incelemesi ve ilac-dev'e uygulaması bekleniyor.
2. **Ölü token temizliği:** Gönderim tarafı (#73). FCM'in "token geçersiz"
   cevabını gören tek yer orası; Edge Function `service_role` ile satırı siler.
3. **Bir hesap kaç cihaz:** Sınır yok. Ölü token'lar gönderimde temizleneceği
   için tablo şişmez.

## Henüz yapılamayanlar

Issue #74'ün FCM tarafı bu PR'da **yok**, çünkü üç ön koşul eksik:

- Firebase projesi oluşturulmadı.
- `android/app/google-services.json` yok.
- `pubspec.yaml` içinde `firebase_core` / `firebase_messaging` yok.

Bu paketleri `google-services.json` olmadan eklemek Android derlemesini kırar.
Bu yüzden önce sözleşme ve sunucuya yazan katman yazıldı; Firebase katmanı
proje açıldıktan sonra eklenecek.
