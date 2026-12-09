-- 014 — Yakın uyarılarının telefona gönderim kaydı (Issue #73, S7-04)
--
-- 007'nin yazdığı public.alerts satırlarını, yakının kayıtlı cihazlarına (008,
-- public.device_tokens) FCM ile göndermek için sunucu tarafı. Gönderimi Edge Function
-- yapar (supabase/functions/send-alert-push); bu dosya yalnızca veritabanı kısmıdır:
--   1) alert_deliveries: hangi uyarı hangi cihaza gönderildi, sonucu ne oldu
--   2) claim_alert_pushes(): gönderilecekleri ayırır; izin bu anda yeniden denetlenir
--   3) finish_alert_push(): gönderim sonucunu yazar; ölü token'ı siler
-- Yalnızca service_role çağırabilir (Edge Function). İstemciye hiçbir yetki yok.
--
-- Bu dosya bildirim GÖNDERMEZ ve zamanlayıcı kurmaz. Zamanlayıcıyı açmak gerçek
-- bildirim göndermeye başlamak demektir; ekip onayıyla, docs/37'deki adımlarla
-- elle yapılır (adres ve gizli değer ortama özgü olduğu için Git'e girmez).
--
-- Önkoşul: 007 (alerts.event_key) ve 008 (device_tokens) uygulanmış olmalı.
-- Numara: dev'deki son migration 013; açık PR'lar 012/013 kullanıyor, 014 boş.
-- Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır. Ayrıntı: docs/37.
--
-- ---------------------------------------------------------------------------
-- Tasarım kararları
-- ---------------------------------------------------------------------------
-- * İzin gönderim anında yeniden denetlenir: uyarı yazıldıktan sonra hasta yakın
--   bağlantısını iptal etmiş olabilir. claim_alert_pushes() her seferinde
--   caregiver_links.status = 'active' ve token'ın hâlâ o yakına ait olduğunu arar.
--   Yeniden denemeler de aynı denetimden geçer.
-- * Tekillik "uyarı + cihaz" başınadır. Cihaz, device_tokens satırının id'siyle değil
--   token'ın özetiyle (sha256) tanınır: yakın çıkış yapıp aynı telefonda yeniden
--   girince satır silinip yeniden açılır (id değişir) ama telefon aynıdır; özet
--   aynı kaldığı için aynı uyarı ikinci kez gitmez. Token'ın kendisi bu tabloda
--   saklanmaz.
-- * Yalnızca son 60 dakikanın uyarıları gönderilir (varsayılan). Zamanlayıcı ilk
--   açıldığında geçmişteki bütün uyarılar telefonlara yağmaz.
-- * Eş zamanlı iki çalıştırma aynı satırı iki kez alamaz: yeni satırlar
--   "on conflict do nothing" ile, yeniden denemeler "for update skip locked" ile ayrılır.
-- * En fazla 3 deneme. 'sending' durumunda 5 dakikadan uzun kalan satır (fonksiyon
--   yarıda kaldı) 'failed' yapılır ('yarida_kaldi') ve deneme hakkı varsa yeniden
--   alınır; hakkı yoksa 'failed' kalır, 'sending'de asılı kalmaz.
-- * "FCM kabul etti" ile "telefonda göründü" aynı şey değildir. Bu tablo yalnızca
--   FCM'in yanıtını tutar (sent + fcm_message_id ya da hata). Telefonda görünme
--   ayrıca, elle doğrulanır (docs/37 §6).
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- 1) Tablo
-- ---------------------------------------------------------------------------
create table if not exists public.alert_deliveries (
  id              uuid primary key default gen_random_uuid(),
  alert_id        uuid not null references public.alerts(id) on delete cascade,
  -- Token silinirse (çıkış, ölü token) geçmiş kayıt kalır, bağlantı boşalır.
  device_token_id uuid references public.device_tokens(id) on delete set null,
  token_hash      text not null,
  status          text not null default 'sending'
                  check (status in ('sending', 'sent', 'failed', 'invalid_token')),
  attempts        integer not null default 1 check (attempts between 1 and 3),
  fcm_message_id  text,
  last_error      text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (alert_id, token_hash)
);

create index if not exists alert_deliveries_retry_idx
  on public.alert_deliveries (updated_at)
  where status in ('sending', 'failed');

alter table public.alert_deliveries enable row level security;

-- Supabase yeni tabloyu anon/authenticated/service_role'e açık başlatır
-- (varsayılan yetkiler); istemcilerden hepsini al. Politika bilerek YOK:
-- authenticated tabloya hiç erişemez, service_role RLS'i aşar.
revoke all on public.alert_deliveries from public, anon, authenticated;
grant select, insert, update, delete on public.alert_deliveries to service_role;

comment on table public.alert_deliveries is
  '#73: yakın uyarılarının cihaz başına FCM gönderim kaydı. Yalnızca service_role; docs/37.';
comment on column public.alert_deliveries.token_hash is
  'Cihaz token''ının sha256 özeti (hex). Tekillik bununla; token''ın kendisi saklanmaz.';
comment on column public.alert_deliveries.fcm_message_id is
  'FCM''in kabul yanıtındaki ad. Telefonda göründüğünü kanıtlamaz.';

-- ---------------------------------------------------------------------------
-- 2) claim_alert_pushes(): gönderilecekleri ayır
-- ---------------------------------------------------------------------------
-- Dönen her satır, Edge Function'ın şimdi göndermesi gereken bir mesajdır; satır
-- 'sending' durumuna alınmıştır. Edge Function her satır için finish_alert_push()
-- çağırır.
create or replace function public.claim_alert_pushes(
  p_limit   integer  default 50,
  p_max_age interval default interval '60 minutes',
  p_now     timestamptz default now()
)
returns table (
  delivery_id uuid,
  alert_id    uuid,
  patient_id  uuid,
  kind        text,
  token       text,
  attempts    integer
)
language plpgsql
volatile
security invoker
set search_path = public, pg_temp
as $$
declare
  v_kalan integer;
  v_alinan integer;
begin
  if p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception using
      errcode = '22023',
      message = 'limit_gecersiz',
      detail  = 'p_limit 1 ile 500 arasında olmalı.';
  end if;
  if p_max_age is null or p_max_age <= interval '0' then
    raise exception using
      errcode = '22023',
      message = 'pencere_gecersiz',
      detail  = 'p_max_age boş ya da sıfırdan küçük olamaz.';
  end if;

  v_kalan := p_limit;

  -- 0) Yarıda kalanlar: 'sending'de 5 dakikadan uzun duran satırın sonucu artık
  --    gelmeyecek (Edge Function 100 saniyeden sonra yeni gönderim başlatmaz, tur
  --    en geç 2 dakika içinde biter). Önce 'failed' yapılır;
  --    hakkı ve izni varsa (a) yeniden dener, yoksa izlemede "gönderiliyor" diye
  --    asılı kalmaz (deneme hakkı bitmiş, bağlantı iptal edilmiş, token silinmiş…).
  update public.alert_deliveries d
     set status = 'failed',
         last_error = 'yarida_kaldi: sonuç 5 dakika içinde yazılmadı',
         updated_at = p_now
   where d.status = 'sending'
     and d.updated_at < p_now - interval '5 minutes';

  -- a) Yeniden denemeler: başarısız (yarıda kalanlar dahil), hakkı bitmemiş, uyarı hâlâ
  --    pencerede, yakın hâlâ aktif ve token hâlâ o yakının. Cihaz özetle eşlenir:
  --    yakın arada çıkış yapıp aynı telefonda yeniden girdiyse (yeni satır, yeni id)
  --    yeniden deneme yeni satırla sürer.
  return query
  with secilen as (
    select d.id, dt.id as token_id
      from public.alert_deliveries d
      join public.alerts a          on a.id = d.alert_id
      join public.caregiver_links cl on cl.patient_id = a.patient_id
                                    and cl.caregiver_id = a.caregiver_id
                                    and cl.status = 'active'
      join public.device_tokens dt  on dt.user_id = a.caregiver_id
                                    and encode(sha256(convert_to(dt.token, 'UTF8')), 'hex') = d.token_hash
     where d.attempts < 3
       and d.status = 'failed'
       and a.created_at >= p_now - p_max_age
       and a.created_at <= p_now
     order by a.created_at
     limit v_kalan
       for update of d skip locked
  ),
  guncel as (
    update public.alert_deliveries d
       set status = 'sending',
           attempts = d.attempts + 1,
           device_token_id = s.token_id,
           updated_at = p_now
      from secilen s
     where d.id = s.id
    returning d.id, d.alert_id, d.device_token_id, d.attempts
  )
  select g.id, a.id, a.patient_id, a.kind, dt.token, g.attempts
    from guncel g
    join public.alerts a        on a.id = g.alert_id
    join public.device_tokens dt on dt.id = g.device_token_id;

  get diagnostics v_alinan = row_count;
  v_kalan := v_kalan - v_alinan;
  if v_kalan <= 0 then
    return;
  end if;

  -- b) Yeni gönderimler: pencere içindeki uyarı × yakının şu anki cihazları.
  --    Aynı (uyarı, cihaz özeti) için satır varsa on conflict ikinciyi açmaz.
  return query
  with aday as (
    select a.id as alert_id, a.patient_id, a.kind, a.created_at,
           dt.id as device_token_id, dt.token,
           encode(sha256(convert_to(dt.token, 'UTF8')), 'hex') as token_hash
      from public.alerts a
      join public.caregiver_links cl on cl.patient_id = a.patient_id
                                    and cl.caregiver_id = a.caregiver_id
                                    and cl.status = 'active'
      join public.device_tokens dt  on dt.user_id = a.caregiver_id
     where a.created_at >= p_now - p_max_age
       and a.created_at <= p_now
  ),
  yeni as (
    select x.*
      from aday x
     where not exists (
       select 1 from public.alert_deliveries d
        where d.alert_id = x.alert_id and d.token_hash = x.token_hash)
     order by x.created_at
     limit v_kalan
  ),
  eklenen as (
    insert into public.alert_deliveries
      (alert_id, device_token_id, token_hash, status, attempts, created_at, updated_at)
    select y.alert_id, y.device_token_id, y.token_hash, 'sending', 1, p_now, p_now
      from yeni y
    on conflict on constraint alert_deliveries_alert_id_token_hash_key do nothing
    returning alert_deliveries.id, alert_deliveries.alert_id,
              alert_deliveries.token_hash, alert_deliveries.attempts
  )
  select e.id, y.alert_id, y.patient_id, y.kind, y.token, e.attempts
    from eklenen e
    join yeni y on y.alert_id = e.alert_id and y.token_hash = e.token_hash;
end;
$$;

revoke all on function public.claim_alert_pushes(integer, interval, timestamptz)
  from public, anon, authenticated;
grant execute on function public.claim_alert_pushes(integer, interval, timestamptz)
  to service_role;

comment on function public.claim_alert_pushes(integer, interval, timestamptz) is
  '#73: gönderilecek uyarı+cihaz çiftlerini ayırır; yakın izni ve token sahipliği bu anda denetlenir.';

-- ---------------------------------------------------------------------------
-- 3) finish_alert_push(): sonucu yaz
-- ---------------------------------------------------------------------------
-- p_status:
--   'sent'          FCM kabul etti (p_fcm_message_id dolu olmalı)
--   'failed'        geçici hata; deneme hakkı varsa claim yeniden alır
--   'invalid_token' FCM token'ın artık geçersiz olduğunu söyledi; token silinir
-- Dönüş: satır 'sending' durumundaysa güncellenir ve true; değilse (zaten
-- sonuçlanmış ya da yok) hiçbir şey değişmez ve false.
create or replace function public.finish_alert_push(
  p_delivery_id    uuid,
  p_status         text,
  p_fcm_message_id text default null,
  p_error          text default null
)
returns boolean
language plpgsql
volatile
security invoker
set search_path = public, pg_temp
as $$
declare
  v_token_id uuid;
begin
  if p_status is null or p_status not in ('sent', 'failed', 'invalid_token') then
    raise exception using
      errcode = '22023',
      message = 'durum_gecersiz',
      detail  = 'p_status yalnızca sent, failed ya da invalid_token olabilir.';
  end if;
  if p_status = 'sent' and nullif(btrim(coalesce(p_fcm_message_id, '')), '') is null then
    raise exception using
      errcode = '22023',
      message = 'mesaj_kimligi_gerekli',
      detail  = 'sent durumunda FCM''in döndürdüğü mesaj adı yazılmalı.';
  end if;

  update public.alert_deliveries
     set status = p_status,
         fcm_message_id = case when p_status = 'sent' then p_fcm_message_id end,
         last_error = case when p_status = 'sent' then null else left(p_error, 500) end,
         updated_at = now()
   where id = p_delivery_id
     and status = 'sending'
  returning device_token_id into v_token_id;

  if not found then
    return false;
  end if;

  -- Ölü token: FCM bu adrese bir daha teslim etmeyecek. Satır silinince
  -- alert_deliveries.device_token_id boşalır (on delete set null).
  if p_status = 'invalid_token' and v_token_id is not null then
    delete from public.device_tokens where id = v_token_id;
  end if;

  return true;
end;
$$;

revoke all on function public.finish_alert_push(uuid, text, text, text)
  from public, anon, authenticated;
grant execute on function public.finish_alert_push(uuid, text, text, text)
  to service_role;

comment on function public.finish_alert_push(uuid, text, text, text) is
  '#73: gönderim sonucunu yazar (sent | failed | invalid_token); geçersiz token''ı siler.';
