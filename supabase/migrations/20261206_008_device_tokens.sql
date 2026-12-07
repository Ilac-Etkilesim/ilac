-- SPRINT 7 / TASLAK. 001'den SONRA uygulanır; başka migration'a bağımlı değildir
-- (yalnızca auth.users ve auth.uid() kullanır). Canlı ortamda çalıştırmadan önce
-- Metehan + Eray incelemeli; ekip onayı gerekir. Henüz ilac-dev'e uygulanmadı.
-- Numara: 005 (#85 rls_auto_enable), 006 (#93 confirm_dose) ve 007 (#94
-- alert_events) alındığı için 008. Tarih öneki hepsinden sonra; hangi PR önce
-- birleşirse birleşsin uygulama sırası doğru kalır.
--
-- Kapsam: #74 (S7-05) cihaz kaydı — sözleşme docs/26.
--   1) device_tokens tablosu: hangi hesabın hangi cihazda oturumu var
--   2) register_device_token(): token'ı çağıran hesaba bağlar; token başka
--      hesaptaysa sahibini değiştirir (security definer, tek yazma yolu)
--   3) authenticated: yalnızca kendi satırını okur ve siler; doğrudan
--      insert/update yok
--
-- ---------------------------------------------------------------------------
-- Neden security definer (PR #92'de Eray'ın bulgusu):
--   İlk tasarımda uygulama tabloya doğrudan upsert yapıyordu. Token başka bir
--   hesaba aitken (A çıkış yapamadan oturumu düştü, çıkış internet yokken
--   yapıldı, uygulama verisi silindi) B aynı telefonda giriş yapınca upsert
--   A'nın satırını güncellemek zorunda; update politikasındaki
--   using (user_id = auth.uid()) bunu reddediyor ve satır A'da kalıyor.
--   Sonuç: A'nın bildirimleri B'nin elindeki telefona gitmeye devam ediyor.
--   Token'ı yalnızca o cihaz bildiği için "token'ı gösteren hesap sahibidir"
--   kuralı güvenlidir; fonksiyon bu kuralı RLS'i aşarak uygular. Fonksiyon
--   dışında tabloya yazma yolu bırakılmadı.
--
-- Fonksiyon dönüşü (jsonb):
--   {"result": "kaydedildi"}  yeni kayıt açıldı veya aynı hesabın kaydı tazelendi
--   {"result": "tasindi"}     token başka hesaptaydı, bu hesaba taşındı
--   Hangi hesaptan taşındığı söylenmez (başka hesabın varlığı sızmaz).
-- Hatalar (raise exception, sqlstate / mesaj):
--   42501 / oturum_gerekli      auth.uid() boş
--   22023 / token_bos           boş ya da yalnızca boşluk
--   22023 / platform_gecersiz   android | ios | diger dışında
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- 1) Tablo
-- ---------------------------------------------------------------------------
create table if not exists public.device_tokens (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  token      text not null unique,
  platform   text not null check (platform in ('android', 'ios', 'diger')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists device_tokens_user_id_idx
  on public.device_tokens (user_id);

alter table public.device_tokens enable row level security;

-- Supabase yeni tabloyu anon/authenticated/service_role'e açık başlatır
-- (varsayılan yetkiler); önce hepsini al, sonra yalnızca gerekeni ver.
revoke all on public.device_tokens from public, anon, authenticated;
grant select, delete on public.device_tokens to authenticated;

drop policy if exists device_tokens_select_own on public.device_tokens;
create policy device_tokens_select_own on public.device_tokens
  for select to authenticated using (user_id = auth.uid());

-- Çıkışta uygulama kendi cihazının kaydını siler (gizlilik: docs/26).
-- Başka hesabın token'ı silinmeye çalışılırsa politika satırı göstermez,
-- 0 satır silinir, hata çıkmaz.
drop policy if exists device_tokens_delete_own on public.device_tokens;
create policy device_tokens_delete_own on public.device_tokens
  for delete to authenticated using (user_id = auth.uid());

-- insert/update politikası bilerek YOK: tek yazma yolu aşağıdaki fonksiyon.
-- Edge Function (#73) service_role ile çalışır; RLS'i aşar, ölü token'ı silebilir.

-- ---------------------------------------------------------------------------
-- 2) register_device_token()
-- ---------------------------------------------------------------------------
create or replace function public.register_device_token(
  p_token text,
  p_platform text
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_token text := btrim(coalesce(p_token, ''));
  v_platform text := lower(btrim(coalesce(p_platform, '')));
  v_eski_sahip uuid;
begin
  if v_uid is null then
    raise exception 'oturum_gerekli' using errcode = '42501';
  end if;
  if v_token = '' then
    raise exception 'token_bos' using errcode = '22023';
  end if;
  if v_platform not in ('android', 'ios', 'diger') then
    raise exception 'platform_gecersiz' using errcode = '22023';
  end if;

  -- Var olan satırı kilitle: aynı token için eş zamanlı iki çağrı sıraya girer.
  select user_id into v_eski_sahip
    from public.device_tokens
   where token = v_token
   for update;

  if not found then
    -- İki yeni kayıt aynı anda gelirse on conflict ikinci satırı açmaz.
    insert into public.device_tokens (user_id, token, platform)
    values (v_uid, v_token, v_platform)
    on conflict (token) do update
      set user_id = excluded.user_id,
          platform = excluded.platform,
          updated_at = now();
    return jsonb_build_object('result', 'kaydedildi');
  end if;

  update public.device_tokens
     set user_id = v_uid,
         platform = v_platform,
         updated_at = now()
   where token = v_token;

  if v_eski_sahip = v_uid then
    return jsonb_build_object('result', 'kaydedildi');
  end if;
  return jsonb_build_object('result', 'tasindi');
end;
$$;

-- Yalnızca giriş yapmış hesap çağırabilir; anon ve public çağıramaz.
revoke all on function public.register_device_token(text, text) from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;

comment on table public.device_tokens is
  'Bildirim için cihaz token''ları (#74). Yazma yalnızca register_device_token() ile; docs/26.';
comment on function public.register_device_token(text, text) is
  'Token''ı çağıran hesaba bağlar; başka hesaptaysa taşır. Dönüş: {"result": "kaydedildi"|"tasindi"}.';
