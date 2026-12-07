-- =============================================================================
-- KAYNAKLI ETKİLEŞİM KURALLARI SENARYOLARI (Issue #53)
-- =============================================================================
-- * GELİŞTİRME Supabase projesinde, SQL Editor'de (postgres rolüyle) çalıştırılır.
--   Ön koşul: 001 + 002, gerçek TİTCK kataloğu ve
--   supabase/seed/interaction_rules_kaynakli.sql uygulanmış olmalı.
-- * CI'da gerçek katalog yerine supabase/ci/test_katalog.sql (kurgusal ürünler)
--   ve seed'ler testten önce yüklenir; test iki durumda da aynı kontrolleri yapar.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir:
--   test kullanıcıları ve ilaç listeleri veritabanında KALMAZ.
-- * Test ürünleri gerçek katalogdan etken maddeye göre seçilir (GTIN sabit değil).
-- * Sonda "ETKİLEŞİM KURALI SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) Kural kayıtlarının kendisi (postgres olarak)
-- ---------------------------------------------------------------------------
do $$ begin
  assert (select count(distinct substr(source_reference, 1, 9)) from public.interaction_rules
          where source_reference like '[#53 K%') = 10,
    '1a: K01–K10 kodlarının hepsi en az bir kural satırı üretmeli';

  assert not exists (select 1 from public.interaction_rules
                     where source_reference like '[#53 K%'
                       and (is_demo or not is_verified or verified_on is null
                            or coalesce(source_name, '') = ''
                            or source_reference !~ 'https://')),
    '1b: her kuralda kaynak adı, link ve kontrol tarihi olmalı; demo olmamalı';

  assert not exists (select 1 from public.interaction_rules
                     where source_reference like '[#53 K%'
                       and (explanation !~ 'danışın'
                            or lower(explanation) ~ '(güvenli|guvenli|doğrulandı|dogrulandi)')),
    '1c: açıklamalar hekime/eczacıya yönlendirmeli, "güvenli" dememeli';

  assert not exists (select 1 from public.interaction_rules r
                     join public.ingredients i on i.id in (r.ingredient_a_id, r.ingredient_b_id)
                     where r.source_reference like '[#53 K%' and i.needs_review),
    '1d: needs_review (kategori adı) kayıtlarına kural bağlanmamalı';

  assert not exists (select 1 from public.interaction_rules r
                     join public.ingredients i on i.id in (r.ingredient_a_id, r.ingredient_b_id)
                     where r.source_reference like '[#53 K%' and i.normalized_name like 'demo_%'),
    '1e: demo maddelere kural bağlanmamalı';

  assert exists (select 1 from public.interaction_rules r
                 join public.ingredients i on i.id in (r.ingredient_a_id, r.ingredient_b_id)
                 where r.source_reference like '[#53 K10]%' and i.normalized_name in ('trimethoprim', 'trimetoprim')),
    '1f: ATC''si boş trimetoprim kaydı adla K10''a bağlanmalı';

  assert not exists (select 1 from public.interaction_rules r
                     join public.ingredients i on i.id in (r.ingredient_a_id, r.ingredient_b_id)
                     where r.source_reference like '[#53 K%'
                       and i.normalized_name = 'siprofloksasin hidraklorur'),
    '1g: yalnız göz damlası ATC''li siprofloksasin kaydına kural bağlanmamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Kurulum: her senaryo için ayrı test hastası, listesinde tek ilaç
-- ---------------------------------------------------------------------------
create temp table _urun (rol text primary key, gtin text) on commit drop;

-- Etken maddeye göre tek etken maddeli, aktif, demo olmayan bir ürün seç
insert into _urun (rol, gtin)
select v.rol,
       (select p.gtin
        from public.products p
        join public.product_ingredients pi on pi.product_gtin = p.gtin
        join public.ingredients i on i.id = pi.ingredient_id
        where i.normalized_name = any (v.madde::text[]) and not p.is_demo and p.license_status = 'aktif'
          and (select count(*) from public.product_ingredients x where x.product_gtin = p.gtin) = v.madde_sayisi
        order by p.gtin limit 1)
from (values
  -- tek biçim (#63) öncesi ve sonrası adlar birlikte: test iki durumda da çalışır
  ('simvastatin',    '{simvastatin}',                                 1),
  ('klaritromisin',  '{klaritromisin}',                               1),
  ('nitrat',         '{isosorbide mononitrate,izosorbid mononitrat}', 1),
  ('sildenafil',     '{sildenafil}',                                  1),
  ('metotreksat',    '{metotreksat}',                                 1),
  ('kotrimoksazol',  '{trimethoprim,trimetoprim}',                    2),  -- sülfametoksazol + trimetoprim
  ('tizanidin',      '{tizanidin}',                                   1),
  ('ornidazol_sipro','{ornidazol siprofloksasin}',                    1),
  ('kolsisin',       '{kolsisin}',                                    1),
  ('parasetamol',    '{parasetamol}',                                 1)
) as v(rol, madde, madde_sayisi);

-- ornidazol-siprofloksasin ürünlerinin hepsi askıda (ruhsat durumu kontrolü etkilemez).
-- Tek biçim (#63) sonrası bu ürünler iki ayrı maddeye (ornidazol + siprofloksasin) bağlı.
update _urun set gtin = (
  select p.gtin from public.products p
  where not p.is_demo
    and (exists (select 1 from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
                 where pi.product_gtin = p.gtin and i.normalized_name = 'ornidazol siprofloksasin')
         or (exists (select 1 from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
                     where pi.product_gtin = p.gtin and i.normalized_name = 'ornidazol')
             and exists (select 1 from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
                         where pi.product_gtin = p.gtin and i.normalized_name = 'siprofloksasin')))
  order by p.gtin limit 1)
where rol = 'ornidazol_sipro' and gtin is null;

do $$ begin
  assert not exists (select 1 from _urun where gtin is null),
    format('2: test ürünlerinden biri katalogda bulunamadı: %s',
           (select string_agg(rol, ', ') from _urun where gtin is null));
end $$;

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000053001', 'test-53-simva@example.invalid'),
  ('00000000-0000-4000-8000-000000053002', 'test-53-klari@example.invalid'),
  ('00000000-0000-4000-8000-000000053003', 'test-53-nitrat@example.invalid'),
  ('00000000-0000-4000-8000-000000053004', 'test-53-mtx@example.invalid'),
  ('00000000-0000-4000-8000-000000053005', 'test-53-tiza@example.invalid'),
  ('00000000-0000-4000-8000-000000053006', 'test-53-kols@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #53' from auth.users where email like 'test-53-%@example.invalid'
on conflict (id) do nothing;

insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
select v.patient_id::uuid, u.gtin, 'TEST', time '09:00'
from (values
  ('00000000-0000-4000-8000-000000053001', 'simvastatin'),
  ('00000000-0000-4000-8000-000000053002', 'klaritromisin'),
  ('00000000-0000-4000-8000-000000053003', 'nitrat'),
  ('00000000-0000-4000-8000-000000053004', 'metotreksat'),
  ('00000000-0000-4000-8000-000000053005', 'tizanidin'),
  ('00000000-0000-4000-8000-000000053006', 'kolsisin')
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
  -- 3a) Simvastatin kullanan hasta klaritromisin okutuyor (K01)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000053001', 'klaritromisin');
  assert r->>'status' = 'risk_found' and r->>'severity' = 'major' and r->>'source' like 'ZOCOR%',
    format('3a: simvastatin + klaritromisin risk_found/major/ZOCOR olmalı; gelen %s', r);

  -- 3b) Ters yön: klaritromisin kullanan hasta simvastatin okutuyor (K01)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000053002', 'simvastatin');
  assert r->>'status' = 'risk_found' and r->>'source' like 'ZOCOR%',
    format('3b: ters yön de risk_found olmalı; gelen %s', r);

  -- 3c) İzosorbid mononitrat kullanan hasta sildenafil okutuyor (K03)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000053003', 'sildenafil');
  assert r->>'status' = 'risk_found' and r->>'source' like 'VIAGRA%',
    format('3c: nitrat + sildenafil risk_found/VIAGRA olmalı; gelen %s', r);

  -- 3d) Metotreksat kullanan hasta kombine sülfametoksazol-trimetoprim okutuyor (K10, adla eşleme)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000053004', 'kotrimoksazol');
  assert r->>'status' = 'risk_found' and r->>'source' like 'BACTRIM%',
    format('3d: metotreksat + ko-trimoksazol risk_found/BACTRIM olmalı; gelen %s', r);

  -- 3e) Tizanidin kullanan hasta ornidazol-siprofloksasin okutuyor (K07, adla eşleme)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000053005', 'ornidazol_sipro');
  assert r->>'status' = 'risk_found' and r->>'source' like 'ZANAFLEX%',
    format('3e: tizanidin + ornidazol-siprofloksasin risk_found/ZANAFLEX olmalı; gelen %s', r);

  -- 3f) Kolşisin kullanan hasta klaritromisin okutuyor (K09)
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000053006', 'klaritromisin');
  assert r->>'status' = 'risk_found' and r->>'source' like 'COLCRYS%',
    format('3f: kolşisin + klaritromisin risk_found/COLCRYS olmalı; gelen %s', r);

  -- 3g) Kural olmayan çift: simvastatin + parasetamol → "güvenli" değil, not_evaluated
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000053001', 'parasetamol');
  assert r->>'status' = 'not_evaluated' and r->>'reason' like '%güvenlik kanıtı değildir%',
    format('3g: kuralı olmayan çift not_evaluated olmalı; gelen %s', r);
end $$;

reset role;
select 'ETKİLEŞİM KURALI SENARYOLARI GEÇTİ' as sonuc;
rollback;
