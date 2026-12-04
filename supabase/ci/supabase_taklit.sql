-- =============================================================================
-- SUPABASE TAKLİT KATMANI — yalnızca CI'daki boş PostgreSQL için (Issue #57)
-- =============================================================================
-- Gerçek bir Supabase projesinde bu nesneler zaten vardır. CI'da ise sıfırdan
-- açılmış düz bir PostgreSQL kullanıyoruz; migration'lar ve testler aşağıdaki
-- Supabase'e özgü parçalara ihtiyaç duyduğu için en küçük taklitlerini kuruyoruz.
--
-- !! Bu dosyayı ASLA gerçek bir Supabase projesinde çalıştırmayın. !!
-- !! Supabase'in kendi auth şemasıyla çakışır.                       !!
--
-- Taklit edilenler:
--   1. Roller: anon, authenticated, service_role
--   2. auth şeması ve auth.users tablosu (yalnızca bizim kullandığımız sütunlar)
--   3. auth.uid(): oturumdaki request.jwt.claims içinden "sub" alanını okur
--   4. Supabase'in public şemasındaki varsayılan yetkileri: yeni tablo ve
--      fonksiyonlarda anon/authenticated/service_role'e otomatik yetki verilir.
--      Böylece bir migration "revoke" yazmayı unutursa testler bunu yakalar.
--
-- Taklit, gerçek Supabase'in birebir aynısı DEĞİLDİR. Yeşil CI, canlı
-- doğrulamanın yerini tutmaz (bkz. docs/14).
-- =============================================================================

-- 1) Roller --------------------------------------------------------------------
-- nologin: bu rollerle doğrudan bağlanılmaz; testler "set local role" ile geçer.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin noinherit;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin noinherit;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    -- Supabase'te service_role RLS'i atlar (bypassrls).
    create role service_role nologin noinherit bypassrls;
  end if;
end
$$;

-- 2) auth şeması ve auth.users -------------------------------------------------
create schema if not exists auth;

create table if not exists auth.users (
  id                 uuid primary key default gen_random_uuid(),
  email              text,
  -- PR #37'deki 003 migration'ının trigger'ı bu sütunu okuyor.
  raw_user_meta_data jsonb not null default '{}'::jsonb,
  created_at         timestamptz not null default now()
);

-- 3) auth.uid() ----------------------------------------------------------------
-- Supabase, giriş yapan kullanıcının JWT içeriğini her istekte
-- request.jwt.claims ayarına koyar; auth.uid() oradaki "sub" alanını döndürür.
-- Testler bu ayarı set_config('request.jwt.claims', '{"sub": ...}', true)
-- ile kendileri yapıyor. Ayar yoksa veya boşsa null döner (giriş yapılmamış).
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(
    coalesce(
      nullif(current_setting('request.jwt.claim.sub', true), ''),
      nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
    ),
    ''
  )::uuid
$$;

grant usage on schema auth to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;

-- 4) Supabase'in varsayılan yetkileri ------------------------------------------
grant usage on schema public to anon, authenticated, service_role;

alter default privileges in schema public
  grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public
  grant all on sequences to anon, authenticated, service_role;
alter default privileges in schema public
  grant all on functions to anon, authenticated, service_role;
