# Cihaz kaydı sözleşmesi — S7-05 ile S7-04 arasında

**Yazan:** Melike · **Issue:** #74 (S7-05) · **Karşı taraf:** Eray, #73 (S7-04)
**Durum:** TASLAK — Eray ve Metehan onaylamadan uygulanmaz.

Issue #74 "cihaz kaydı sözleşmesi S7-04 ile koordine edilir" diyor, #73 ise
"S7-05 cihaz kaydı"na bağımlı görünüyor. İki görev birbirini beklememesi için
sözleşmeyi burada yazıya döküyorum.

## Neden gerekli

FCM bir cihaza bildirim gönderirken o cihazın token'ını ister. Sunucu tarafı
(Eray'ın Edge Function'ı) "şu yakına bildirim gönder" dediğinde, o yakının hangi
cihazlarda oturum açtığını bilmek zorunda. Bu bilgiyi tutan bir yer yok.

Bugünkü durum: `device_tokens` diye bir tablo **yok**. Veritabanında dokuz tablo
var ve hiçbiri cihaz token'ı tutmuyor.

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

Uygulama yalnızca kendi kaydına dokunur. Gönderimi yapan Edge Function
`service_role` ile çalıştığı için RLS'i aşar, ek bir politika gerekmez.

```sql
alter table public.device_tokens enable row level security;

create policy device_tokens_select_own on public.device_tokens
  for select to authenticated using (user_id = auth.uid());

create policy device_tokens_insert_own on public.device_tokens
  for insert to authenticated with check (user_id = auth.uid());

create policy device_tokens_update_own on public.device_tokens
  for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy device_tokens_delete_own on public.device_tokens
  for delete to authenticated using (user_id = auth.uid());

grant select, insert, update, delete on public.device_tokens to authenticated;
```

`update` yetkisi gerekiyor çünkü uygulama `upsert` kullanıyor: aynı token ikinci
kez geldiğinde yeni satır açmak yerine sahibini ve zamanını günceller.

## Uygulamanın yaptığı çağrılar

`lib/services/device_token_service.dart` bu sözleşmeye göre yazıldı:

| Ne zaman | Çağrı |
|---|---|
| Giriş sonrası ve token yenilendiğinde | `upsert` — `user_id`, `token`, `platform`, `updated_at`; çakışma alanı `token` |
| Çıkışta | `delete` — `token` eşleşmesiyle |

Servis FCM'e bağımlı değil; token'ı metin olarak dışarıdan alıyor. Firebase
katmanı eklendiğinde yalnızca token'ı üreten taraf değişecek, bu sözleşme aynı
kalacak.

## Gizlilik notu

Çıkışta kaydın silinmesi önemli. Silinmezse kullanıcı çıkış yaptıktan sonra bile
o cihaza bildirim gitmeye devam eder. Ortak kullanılan bir telefonda bu, bir
kişinin ilaç bilgisinin başkasına görünmesi demektir.

## Açık sorular

1. **Tabloyu kim yazacak?** Migration'lar şu ana kadar Metehan'da. Bu tablo
   S7-05 için gerekli ama S7-04 de okuyacak. Karar ekibin.
2. **Ölü token temizliği.** FCM geçersiz token döndürdüğünde kaydı kim silecek?
   Gönderim tarafı (S7-04) bunu yapabilecek konumda.
3. **Bir hesap kaç cihaz?** Şu anki tasarım sınır koymuyor. Hasta ve yakın aynı
   hesapta birden çok telefon kullanabilir.

## Henüz yapılamayanlar

Issue #74'ün FCM tarafı bu PR'da **yok**, çünkü üç ön koşul eksik:

- Firebase projesi oluşturulmadı.
- `android/app/google-services.json` yok.
- `pubspec.yaml` içinde `firebase_core` / `firebase_messaging` yok.

Bu paketleri `google-services.json` olmadan eklemek Android derlemesini kırar.
Bu yüzden önce sözleşme ve sunucuya yazan katman yazıldı; Firebase katmanı
proje açıldıktan sonra eklenecek.
