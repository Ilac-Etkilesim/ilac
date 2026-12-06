-- =============================================================================
-- KAYNAKLI ETKİLEŞİM KURALLARI — İKİNCİ SET SENARYOLARI (Issue #63)
-- =============================================================================
-- * GELİŞTİRME Supabase projesinde, SQL Editor'de (postgres rolüyle) çalıştırılır.
--   Ön koşul: 001 + 002, gerçek TİTCK kataloğu, etken_madde_tek_bicim.sql,
--   interaction_rules_kaynakli.sql (#53) ve interaction_rules_kaynakli_2.sql (#63) uygulanmış olmalı.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Test ürünleri gerçek katalogdan etken maddeye göre seçilir (GTIN sabit değil).
-- * CI'da gerçek katalog yerine supabase/ci/test_katalog.sql (kurgusal ürünler)
--   ve seed'ler testten önce yüklenir; test iki durumda da aynı kontrolleri yapar.
-- * Sonda "İKİNCİ KURAL SETİ SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) Kural kayıtlarının kendisi (postgres olarak)
-- ---------------------------------------------------------------------------
do $$ begin
  assert (select count(distinct substr(source_reference, 1, 9)) from public.interaction_rules
          where source_reference like '[#63 K%') = 14,
    '1a: K11–K24 kodlarının hepsi en az bir kural satırı üretmeli';

  assert (select count(distinct substr(source_reference, 1, 9)) from public.interaction_rules
          where source_reference like '[#53 K%') = 10,
    '1b: ilk set (#53, K01–K10) yerinde durmalı';

  assert not exists (select 1 from public.interaction_rules
                     where source_reference like '[#63 K%'
                       and (is_demo or not is_verified or verified_on is null
                            or coalesce(source_name, '') = ''
                            or source_reference !~ 'https://'
                            or explanation !~ 'danışın'
                            or lower(explanation) ~ '(güvenli|guvenli|doğrulandı|dogrulandi)')),
    '1c: kaynak, link, tarih dolu olmalı; açıklama hekime/eczacıya yönlendirmeli, "güvenli" dememeli';

  assert not exists (select 1 from public.interaction_rules
                     where (source_reference like '[#63 K11]%' or source_reference like '[#63 K12]%')
                       and severity <> 'moderate'),
    '1d: K11 ve K12 (klopidogrel + PPI) moderate olmalı';

  assert not exists (select 1 from public.interaction_rules r
                     join public.ingredients i on i.id in (r.ingredient_a_id, r.ingredient_b_id)
                     where r.source_reference like '[#63 K%'
                       and (i.needs_review or i.normalized_name like 'demo_%')),
    '1e: needs_review ve demo kayıtlara kural bağlanmamalı';

  assert not exists (select 1 from public.interaction_rules r
                     join public.ingredients i on i.id in (r.ingredient_a_id, r.ingredient_b_id)
                     where r.source_reference like '[#63 K15]%' and i.normalized_name = 'mefenamic acid'),
    '1f: tramadolün ATC kodunu taşıyan "mefenamic acid" kaydına kural bağlanmamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Kurulum: her senaryo için ayrı test hastası, listesinde tek ilaç
-- ---------------------------------------------------------------------------
create temp table _urun (rol text primary key, gtin text) on commit drop;

insert into _urun (rol, gtin)
select v.rol,
       (select p.gtin
        from public.products p
        join public.product_ingredients pi on pi.product_gtin = p.gtin
        join public.ingredients i on i.id = pi.ingredient_id
        where i.normalized_name = v.madde and not p.is_demo and p.license_status = 'aktif'
          and (select count(*) from public.product_ingredients x where x.product_gtin = p.gtin) = 1
        order by p.gtin limit 1)
from (values
  ('klopidogrel',    'klopidogrel'),
  ('omeprazol',      'omeprazol'),
  ('fluoksetin',     'fluoksetin'),
  ('linezolid',      'linezolid'),
  ('rasajilin',      'rasajilin'),
  ('tramadol',       'tramadol'),
  ('azatioprin',     'azatioprin'),
  ('allopurinol',    'allopurinol'),
  ('teofilin',       'teofilin'),
  ('siprofloksasin', 'siprofloksasin'),
  ('sildenafil',     'sildenafil'),
  ('riociguat',      'riosiguat'),
  ('pantoprazol',    'pantoprazol')
) as v(rol, madde);

do $$ begin
  assert not exists (select 1 from _urun where gtin is null),
    format('2: test ürünlerinden biri katalogda bulunamadı: %s',
           (select string_agg(rol, ', ') from _urun where gtin is null));
end $$;

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000063001', 'test-63-klopi@example.invalid'),
  ('00000000-0000-4000-8000-000000063002', 'test-63-fluok@example.invalid'),
  ('00000000-0000-4000-8000-000000063003', 'test-63-rasa@example.invalid'),
  ('00000000-0000-4000-8000-000000063004', 'test-63-azat@example.invalid'),
  ('00000000-0000-4000-8000-000000063005', 'test-63-teof@example.invalid'),
  ('00000000-0000-4000-8000-000000063006', 'test-63-silde@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #63' from auth.users where email like 'test-63-%@example.invalid'
on conflict (id) do nothing;

insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
select v.patient_id::uuid, u.gtin, 'TEST', time '09:00'
from (values
  ('00000000-0000-4000-8000-000000063001', 'klopidogrel'),
  ('00000000-0000-4000-8000-000000063002', 'fluoksetin'),
  ('00000000-0000-4000-8000-000000063003', 'rasajilin'),
  ('00000000-0000-4000-8000-000000063004', 'azatioprin'),
  ('00000000-0000-4000-8000-000000063005', 'teofilin'),
  ('00000000-0000-4000-8000-000000063006', 'sildenafil')
) as v(patient_id, rol)
join _urun u on u.rol = v.rol;

grant select on _urun to authenticated;

-- ---------------------------------------------------------------------------
-- 3) Giriş yapmış hasta olarak check_drug_risk()
-- ---------------------------------------------------------------------------
-- Yardımcı: verilen hasta olarak oturum açmış gibi, verilen rolün ürününü okut
create function pg_temp.kontrol(p_hasta text, p_rol text) returns jsonb language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_hasta, 'role', 'authenticated')::text, true);
  return public.check_drug_risk((select gtin from _urun where rol = p_rol));
end $$;

set local role authenticated;

do $$ declare r jsonb; begin
  -- 3a) Klopidogrel kullanan hasta omeprazol okutuyor (K11, moderate)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063001', 'omeprazol');
  assert r->>'status' = 'risk_found' and r->>'severity' = 'moderate' and r->>'source' like 'PLAVIX%',
    format('3a: klopidogrel + omeprazol risk_found/moderate/PLAVIX olmalı; gelen %s', r);

  -- 3b) Aynı hasta pantoprazol okutuyor: kural yok (prospektüs yalnız omeprazol/esomeprazol diyor)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063001', 'pantoprazol');
  assert r->>'status' = 'not_evaluated',
    format('3b: klopidogrel + pantoprazol için kural yok, not_evaluated olmalı; gelen %s', r);

  -- 3c) Fluoksetin kullanan hasta linezolid okutuyor (K14)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063002', 'linezolid');
  assert r->>'status' = 'risk_found' and r->>'severity' = 'major' and r->>'source' like 'PROZAC%',
    format('3c: fluoksetin + linezolid risk_found/major/PROZAC olmalı; gelen %s', r);

  -- 3d) Rasajilin kullanan hasta tramadol okutuyor (K15)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063003', 'tramadol');
  assert r->>'status' = 'risk_found' and r->>'source' like 'Rasajilin%',
    format('3d: rasajilin + tramadol risk_found olmalı; gelen %s', r);

  -- 3e) Azatioprin kullanan hasta allopurinol okutuyor (K16)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063004', 'allopurinol');
  assert r->>'status' = 'risk_found' and r->>'source' like 'IMURAN%',
    format('3e: azatioprin + allopurinol risk_found/IMURAN olmalı; gelen %s', r);

  -- 3f) Teofilin kullanan hasta siprofloksasin okutuyor (K21)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063005', 'siprofloksasin');
  assert r->>'status' = 'risk_found' and r->>'source' like 'CIPRO%',
    format('3f: teofilin + siprofloksasin risk_found/CIPRO olmalı; gelen %s', r);

  -- 3g) Sildenafil kullanan hasta riosiguat okutuyor (K23)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063006', 'riociguat');
  assert r->>'status' = 'risk_found' and r->>'source' like 'ADEMPAS%',
    format('3g: sildenafil + riosiguat risk_found/ADEMPAS olmalı; gelen %s', r);
end $$;

reset role;
select 'İKİNCİ KURAL SETİ SENARYOLARI GEÇTİ' as sonuc;
rollback;
