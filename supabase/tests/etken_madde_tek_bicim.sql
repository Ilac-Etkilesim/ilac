-- =============================================================================
-- ETKEN MADDE ADLARINDA TEK BİÇİM (Issue #63)
-- =============================================================================
-- * GELİŞTİRME Supabase projesinde, SQL Editor'de (postgres rolüyle) çalıştırılır.
--   Ön koşul: 001 + 002, gerçek TİTCK kataloğu ve supabase/seed/etken_madde_tek_bicim.sql
--   (ya da katalog yeni tools/build_catalog.py çıktısıyla yüklenmiş olmalı).
-- * Kapsam yalnızca etkileşim kurallarındaki (K01–K24) maddeler ve denenen kutular.
-- * CI'da gerçek katalog yerine supabase/ci/test_katalog.sql (kurgusal ürünler)
--   ve seed'ler testten önce yüklenir. Gerçek kutular (3. ve 4. bölüm) katalogda yoksa
--   test kataloğundaki kurgusal karşılıkları kullanılır; ikisi de yoksa test durur.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Sonda "TEK BİÇİM SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) Kapsamdaki her madde tek kayıt, görünen adı tuz eki olmadan
-- ---------------------------------------------------------------------------
create temp table _beklenen (ad text primary key, gorunen text) on commit drop;
insert into _beklenen (ad, gorunen) values
  ('allopurinol', 'allopurinol'), ('avanafil', 'avanafil'), ('azatioprin', 'azatioprin'),
  ('esomeprazol', 'esomeprazol'), ('essitalopram', 'essitalopram'), ('flurbiprofen', 'flurbiprofen'),
  ('fluoksetin', 'fluoksetin'), ('fluvoksamin', 'fluvoksamin'), ('gemfibrozil', 'gemfibrozil'),
  ('gliseril trinitrat', 'gliseril trinitrat'), ('itrakonazol', 'itrakonazol'),
  ('izosorbid dinitrat', 'izosorbid dinitrat'), ('izosorbid mononitrat', 'izosorbid mononitrat'),
  ('klaritromisin', 'klaritromisin'), ('klopidogrel', 'klopidogrel'), ('klorheksidin', 'klorheksidin'),
  ('kolsisin', 'kolşisin'), ('linezolid', 'linezolid'), ('lovastatin', 'lovastatin'),
  ('metotreksat', 'metotreksat'), ('moklobemid', 'moklobemid'), ('omeprazol', 'omeprazol'),
  ('ornidazol', 'ornidazol'), ('parasetamol', 'parasetamol'), ('rasajilin', 'rasajilin'),
  ('riosiguat', 'riosiguat'), ('sildenafil', 'sildenafil'), ('simvastatin', 'simvastatin'),
  ('siklosporin', 'siklosporin'), ('siprofloksasin', 'siprofloksasin'),
  ('sulfametoksazol', 'sülfametoksazol'), ('tadalafil', 'tadalafil'), ('tamoksifen', 'tamoksifen'),
  ('teofilin', 'teofilin'), ('tizanidin', 'tizanidin'), ('tramadol', 'tramadol'),
  ('trimetoprim', 'trimetoprim'), ('vardenafil', 'vardenafil');

do $$ begin
  assert not exists (select 1 from _beklenen b
                     where (select count(*) from public.ingredients i where i.normalized_name = b.ad) <> 1),
    format('1a: kapsamdaki her madde tam bir kayıt olmalı; sorunlu: %s',
           (select string_agg(b.ad, ', ') from _beklenen b
            where (select count(*) from public.ingredients i where i.normalized_name = b.ad) <> 1));

  assert not exists (select 1 from _beklenen b join public.ingredients i on i.normalized_name = b.ad
                     where i.display_name is distinct from b.gorunen),
    format('1b: görünen ad tek biçimde olmalı; sorunlu: %s',
           (select string_agg(i.normalized_name || ' = ' || coalesce(i.display_name, 'null'), ', ')
            from _beklenen b join public.ingredients i on i.normalized_name = b.ad
            where i.display_name is distinct from b.gorunen));

  assert not exists (select 1 from public.ingredients
                     where normalized_name in (
                       'clarithromycin', 'klaritromisin laktobiyonat', 'klaritromisilin', 'colchicine',
                       'ciclosporin', 'theophylline', 'teofilin anhidrat', 'trimethoprim', 'sulfamethoxazole',
                       'klopidogrel bisulfat', 'esomeprazol sodyu', 'nitrogliserin', 'isosorbide dinitrate',
                       'isosorbitdinitrat', 'isosorbide mononitrate', 'tramadolhidroklorur', 'azathioprine',
                       'moclobemid', 'riociguat', 'sulfametoksazol trimetoprim', 'ornidazol siprofloksasin')),
    '1c: ikiz ya da birleşik eski kayıtlar kalmamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Ayraçsız kombinasyonlar iki maddeye bölünmüş
-- ---------------------------------------------------------------------------
do $$ begin
  assert exists (select 1 from public.products p
                 where exists (select 1 from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
                               where pi.product_gtin = p.gtin and i.normalized_name = 'sulfametoksazol')
                   and exists (select 1 from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
                               where pi.product_gtin = p.gtin and i.normalized_name = 'trimetoprim')),
    '2a: sülfametoksazol + trimetoprim ürünleri iki maddeye bağlı olmalı';

  assert exists (select 1 from public.products p
                 where exists (select 1 from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
                               where pi.product_gtin = p.gtin and i.normalized_name = 'ornidazol')
                   and exists (select 1 from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
                               where pi.product_gtin = p.gtin and i.normalized_name = 'siprofloksasin')),
    '2b: ornidazol + siprofloksasin ürünleri iki maddeye bağlı olmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 3) Denenen gerçek kutular tek biçimdeki adlarla geliyor
-- ---------------------------------------------------------------------------
-- Gerçek kutunun barkodu katalogda varsa o, yoksa (CI) test kataloğundaki kurgusal karşılığı
create temp table _kutu (rol text primary key, gercek text not null, kurgusal text not null, gtin text)
  on commit drop;
insert into _kutu (rol, gercek, kurgusal) values
  ('parol',     '08699717010093', '99981000000105'),  -- PAROL 500 MG
  ('klorhex',   '08699580510058', '99981000000235'),  -- KLORHEX PLUS
  ('tamoxifen', '08699525019783', '99981000000242'),  -- TAMOXIFEN 10 MG
  ('citoles',   '08699514096375', '99981000000259'),  -- CITOLES 10 MG
  ('klamaxin',  '08699508090471', '99981000000020'),  -- KLAMAXIN 500 (eski "clarithromycin")
  ('klarolid',  '08680150090216', '99981000000266'),  -- KLAROLİD 250 (eski "klaritromisin")
  ('kolsin',    '08699508120253', '99981000000099'),  -- KOLSIN 0.5 (eski "colchicine")
  ('colxeris',  '08699511099416', '99981000000273'),  -- Colxeris (eski "kolsisin")
  ('lopigrol',  '08680199090499', '99981000000112'),  -- LOPİGROL 75 (eski "klopidogrel bisulfat")
  ('plavidol',  '08680264860040', '99981000000280');  -- PLAVIDOL 75 (eski "klopidogrel")

update _kutu k set gtin = case
  when exists (select 1 from public.products p where p.gtin = k.gercek)   then k.gercek
  when exists (select 1 from public.products p where p.gtin = k.kurgusal) then k.kurgusal
end;

do $$ begin
  assert not exists (select 1 from _kutu where gtin is null),
    format('3: kutu katalogda bulunamadı: %s', (select string_agg(rol, ', ') from _kutu where gtin is null));
end $$;

do $$ declare v text; begin
  select string_agg(i.display_name, ' + ' order by i.display_name) into v
  from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
  where pi.product_gtin = (select gtin from _kutu where rol = 'parol');
  assert v = 'parasetamol', format('3a: PAROL 500 MG → parasetamol olmalı; gelen %s', v);

  select string_agg(i.display_name, ' + ' order by i.display_name) into v
  from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
  where pi.product_gtin = (select gtin from _kutu where rol = 'klorhex');
  assert v = 'flurbiprofen + klorheksidin', format('3b: KLORHEX PLUS → flurbiprofen + klorheksidin olmalı; gelen %s', v);

  select string_agg(i.display_name, ' + ' order by i.display_name) into v
  from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
  where pi.product_gtin = (select gtin from _kutu where rol = 'tamoxifen');
  assert v = 'tamoksifen', format('3c: TAMOXIFEN 10 MG → tamoksifen olmalı; gelen %s', v);

  select string_agg(i.display_name, ' + ' order by i.display_name) into v
  from public.product_ingredients pi join public.ingredients i on i.id = pi.ingredient_id
  where pi.product_gtin = (select gtin from _kutu where rol = 'citoles');
  assert v = 'essitalopram', format('3d: CITOLES 10 MG → essitalopram olmalı; gelen %s', v);
end $$;

-- ---------------------------------------------------------------------------
-- 4) Eskiden ayrı kayıtta duran ürünler artık "aynı etken madde" uyarısı veriyor
--    (önce: clarithromycin ile klaritromisin ayrı kayıttı, sonuç not_evaluated idi)
-- ---------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000063101', 'test-63-tek-1@example.invalid'),
  ('00000000-0000-4000-8000-000000063102', 'test-63-tek-2@example.invalid'),
  ('00000000-0000-4000-8000-000000063103', 'test-63-tek-3@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #63 tek biçim' from auth.users where email like 'test-63-tek-%@example.invalid'
on conflict (id) do nothing;

-- KLAMAXIN 500, KOLSIN 0.5, LOPİGROL 75 (barkodlar 3. bölümdeki _kutu tablosundan)
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
select v.patient_id::uuid, k.gtin, 'TEST', time '09:00'
from (values
  ('00000000-0000-4000-8000-000000063101', 'klamaxin'),
  ('00000000-0000-4000-8000-000000063102', 'kolsin'),
  ('00000000-0000-4000-8000-000000063103', 'lopigrol')
) as v(patient_id, rol)
join _kutu k on k.rol = v.rol;

grant select on _kutu to authenticated;

-- Yardımcı: verilen hasta olarak oturum açmış gibi, verilen kutuyu okut
create function pg_temp.kontrol(p_hasta text, p_rol text) returns jsonb language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_hasta, 'role', 'authenticated')::text, true);
  return public.check_drug_risk((select gtin from _kutu where rol = p_rol));
end $$;

set local role authenticated;

do $$ declare r jsonb; begin
  -- 4a) KLAMAXIN kullanan hasta KLAROLİD 250 (eski "klaritromisin") okutuyor
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063101', 'klarolid');
  assert r->>'status' = 'same_ingredient', format('4a: klaritromisin ikizi same_ingredient olmalı; gelen %s', r);

  -- 4b) KOLSIN kullanan hasta Colxeris (eski "kolsisin") okutuyor
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063102', 'colxeris');
  assert r->>'status' = 'same_ingredient', format('4b: kolşisin ikizi same_ingredient olmalı; gelen %s', r);

  -- 4c) LOPİGROL kullanan hasta PLAVIDOL 75 (eski "klopidogrel") okutuyor
  r := pg_temp.kontrol('00000000-0000-4000-8000-000000063103', 'plavidol');
  assert r->>'status' = 'same_ingredient', format('4c: klopidogrel ikizi same_ingredient olmalı; gelen %s', r);
end $$;

reset role;
select 'TEK BİÇİM SENARYOLARI GEÇTİ' as sonuc;
rollback;
