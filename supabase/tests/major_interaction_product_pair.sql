-- =============================================================================
-- CİDDİ ETKİLEŞİM OLAYI: ÜRÜN ÇİFTİ BAŞINA TEK KAYIT SENARYOLARI (#62 çoklu doz, #112)
-- =============================================================================
-- * 001 + 002 + 005 + 007 + 015 uygulanmış bir veritabanında (postgres rolüyle) çalıştırılır.
--   Katalog ya da kural seed'i gerekmez: madde, ürün ve kurallar kurgusal, testin içinde.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Aynı ürünün birden çok doz saati, uygulamadaki gibi tek bir çok satırlı INSERT ile
--   eklenir (pg_temp.ekle).
-- * Anahtarın gün eki (Türkiye günü) testte de aynı ifadeyle hesaplanır (pg_temp.gun);
--   tarih elle yazılmaz. "Başka bir gün" senaryoları, var olan olayın gün eki düne
--   çekilerek denenir (tetikleyicide zamanı sabitleyen parametre yok).
-- * Sonda "ÜRÜN ÇİFTİ OLAY SENARYOLARI GEÇTİ" satırı görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak)
-- ---------------------------------------------------------------------------
-- P1: iki aktif yakın (Y1, Y2), bir iptal (Y3), bir bekleyen (Y4)
-- P2, P3: tek aktif yakın (Y1)
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000112001', 'test-112-hasta1@example.invalid'),
  ('00000000-0000-4000-8000-000000112002', 'test-112-hasta2@example.invalid'),
  ('00000000-0000-4000-8000-000000112003', 'test-112-hasta3@example.invalid'),
  ('00000000-0000-4000-8000-000000112011', 'test-112-yakin1@example.invalid'),
  ('00000000-0000-4000-8000-000000112012', 'test-112-yakin2@example.invalid'),
  ('00000000-0000-4000-8000-000000112013', 'test-112-yakin-iptal@example.invalid'),
  ('00000000-0000-4000-8000-000000112014', 'test-112-yakin-bekleyen@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #112' from auth.users where email like 'test-112-%@example.invalid'
on conflict (id) do update set display_name = excluded.display_name;

insert into public.caregiver_links (patient_id, caregiver_id, status) values
  ('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112011', 'active'),
  ('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112012', 'active'),
  ('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112013', 'revoked'),
  ('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112014', 'pending'),
  ('00000000-0000-4000-8000-000000112002', '00000000-0000-4000-8000-000000112011', 'active'),
  ('00000000-0000-4000-8000-000000112003', '00000000-0000-4000-8000-000000112011', 'active');

-- Kurgusal maddeler (x, y, z, s1, s2, u, m, e)
insert into public.ingredients (id, normalized_name, display_name) values
  ('00000000-0000-4000-8000-0000001120a1', 'test112 madde x',  'test112 madde x'),
  ('00000000-0000-4000-8000-0000001120a2', 'test112 madde y',  'test112 madde y'),
  ('00000000-0000-4000-8000-0000001120a3', 'test112 madde z',  'test112 madde z'),
  ('00000000-0000-4000-8000-0000001120a4', 'test112 madde s1', 'test112 madde s1'),
  ('00000000-0000-4000-8000-0000001120a5', 'test112 madde s2', 'test112 madde s2'),
  ('00000000-0000-4000-8000-0000001120a6', 'test112 madde u',  'test112 madde u'),
  ('00000000-0000-4000-8000-0000001120a7', 'test112 madde m',  'test112 madde m'),
  ('00000000-0000-4000-8000-0000001120a8', 'test112 madde e',  'test112 madde e');

-- S: iki etken maddeli ürün (s1 + s2); Demo Y: y maddeli DEMO ürün
insert into public.products (gtin, display_name, is_demo, data_source) values
  ('99911200000011', 'TEST112 İlaç X (kurgusal)',      false, 'test #112'),
  ('99911200000028', 'TEST112 İlaç Y (kurgusal)',      false, 'test #112'),
  ('99911200000035', 'TEST112 İlaç Z (kurgusal)',      false, 'test #112'),
  ('99911200000042', 'TEST112 İlaç S (kurgusal)',      false, 'test #112'),
  ('99911200000059', 'TEST112 İlaç U (kurgusal)',      false, 'test #112'),
  ('99911200000066', 'TEST112 İlaç M (kurgusal)',      false, 'test #112'),
  ('99911200000073', 'TEST112 İlaç E (kurgusal)',      false, 'test #112'),
  ('99911200000080', 'TEST112 Demo Y (kurgusal)',      true,  'test #112');

insert into public.product_ingredients (product_gtin, ingredient_id) values
  ('99911200000011', '00000000-0000-4000-8000-0000001120a1'),
  ('99911200000028', '00000000-0000-4000-8000-0000001120a2'),
  ('99911200000035', '00000000-0000-4000-8000-0000001120a3'),
  ('99911200000042', '00000000-0000-4000-8000-0000001120a4'),
  ('99911200000042', '00000000-0000-4000-8000-0000001120a5'),
  ('99911200000059', '00000000-0000-4000-8000-0000001120a6'),
  ('99911200000066', '00000000-0000-4000-8000-0000001120a7'),
  ('99911200000073', '00000000-0000-4000-8000-0000001120a8'),
  ('99911200000080', '00000000-0000-4000-8000-0000001120a2');

-- x–y major, x–z major, s1–s2 major (aynı ürünün iki maddesi), x–u major ama doğrulanmamış,
-- x–m moderate, x–e major ama demo kural
insert into public.interaction_rules
  (ingredient_a_id, ingredient_b_id, severity, explanation, source_name, source_reference,
   verified_on, is_verified, is_demo)
select least(a::uuid, b::uuid), greatest(a::uuid, b::uuid), s,
       'TEST #112 kuralı. Hekiminize veya eczacınıza danışın.', 'TEST #112 kaynağı',
       '[#112 test] https://example.invalid', date '2026-12-14', v, d
from (values
  ('00000000-0000-4000-8000-0000001120a1', '00000000-0000-4000-8000-0000001120a2', 'major',    true,  false),
  ('00000000-0000-4000-8000-0000001120a1', '00000000-0000-4000-8000-0000001120a3', 'major',    true,  false),
  ('00000000-0000-4000-8000-0000001120a4', '00000000-0000-4000-8000-0000001120a5', 'major',    true,  false),
  ('00000000-0000-4000-8000-0000001120a1', '00000000-0000-4000-8000-0000001120a6', 'major',    false, false),
  ('00000000-0000-4000-8000-0000001120a1', '00000000-0000-4000-8000-0000001120a7', 'moderate', true,  false),
  ('00000000-0000-4000-8000-0000001120a1', '00000000-0000-4000-8000-0000001120a8', 'major',    true,  true)
) as t(a, b, s, v, d);

-- Yardımcı: verilen hasta olarak oturum açmış gibi bir ürünü verilen doz saatleriyle
-- TEK bir çok satırlı INSERT ile listesine ekle (#112'deki gibi)
create function pg_temp.ekle(p_hasta text, p_gtin text, p_saatler text[]) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_hasta, 'role', 'authenticated')::text, true);
  insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
  select p_hasta::uuid, p_gtin, 'TEST', s::time
  from unnest(p_saatler) as s;
end $$;

-- Yardımcı: anahtarın gün eki (015'teki ifadeyle aynı); p_once gün kadar önce
create function pg_temp.gun(p_once integer default 0) returns text language sql as $$
  select to_char((now() at time zone 'Europe/Istanbul')::date - p_once, 'YYYY-MM-DD');
$$;

-- Yardımcı: hastanın ciddi etkileşim olay satırı sayısı (isteğe bağlı yakın ve anahtar)
create function pg_temp.olay(p_hasta text, p_yakin text default null, p_anahtar text default null)
returns bigint language sql as $$
  select count(*) from public.alerts
  where patient_id = p_hasta::uuid and kind = 'major_interaction'
    and (p_yakin is null or caregiver_id = p_yakin::uuid)
    and (p_anahtar is null or event_key = p_anahtar);
$$;

-- ---------------------------------------------------------------------------
-- a) Listede Y varken X üç doz saatiyle tek INSERT'te eklenir → yakın başına 1 olay
-- d) İki aktif yakına birer; iptal edilmiş ve bekleyen bağlantıya 0
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000028', array['09:00']);
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000011', array['08:00', '14:00', '20:00']);
reset role;

do $$ declare
  v_p1 constant text := '00000000-0000-4000-8000-000000112001';
  v_xy constant text := 'major_interaction:00000000-0000-4000-8000-000000112001:99911200000011:99911200000028:'
                         || pg_temp.gun();
  v bigint;
begin
  v := pg_temp.olay(v_p1);
  assert v = 2, format('a: X (3 doz saati) + Y için toplam 2 olay (yakın başına 1) beklenirdi; gelen %s', v);
  v := pg_temp.olay(v_p1, '00000000-0000-4000-8000-000000112011', v_xy);
  assert v = 1, format('a/d: yakın 1 için X–Y anahtarıyla 1 olay beklenirdi; gelen %s', v);
  v := pg_temp.olay(v_p1, '00000000-0000-4000-8000-000000112012', v_xy);
  assert v = 1, format('d: yakın 2 için X–Y anahtarıyla 1 olay beklenirdi; gelen %s', v);
  v := pg_temp.olay(v_p1, '00000000-0000-4000-8000-000000112013') + pg_temp.olay(v_p1, '00000000-0000-4000-8000-000000112014');
  assert v = 0, format('d: iptal edilmiş ve bekleyen bağlantıya olay gitmemeli; gelen %s', v);

  assert not exists (select 1 from public.alerts
                     where patient_id = v_p1::uuid
                       and not (safe_message like 'DEMO%'
                                and safe_message like '%TEST112 İlaç X%'
                                and safe_message like '%TEST112 İlaç Y%'
                                and safe_message like '%danışın%'
                                and lower(safe_message) !~ '(güvenli|guvenli|kesin)')),
    'a: metin DEMO etiketli olmalı, iki ilacı adıyla söylemeli, danışmaya yönlendirmeli';
end $$;

-- ---------------------------------------------------------------------------
-- b) X sonradan 4. bir doz saatiyle eklenir → hâlâ yakın başına 1
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000011', array['23:00']);
reset role;

do $$ declare v bigint; begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 2, format('b: X''in 4. doz saati yeni olay yazmamalı; toplam 2 beklenirdi, gelen %s', v);
end $$;

-- ---------------------------------------------------------------------------
-- c) Y'nin 2, X'in 3 satırı → yakın başına 1
--    P2: ayrı INSERT'ler · P3: hepsi aynı INSERT'te (her satırın tetikleyicisi diğerlerini görür)
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000112002', '99911200000028', array['09:00', '21:00']);
select pg_temp.ekle('00000000-0000-4000-8000-000000112002', '99911200000011', array['08:00', '14:00', '20:00']);
reset role;

set local role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-4000-8000-000000112003', 'role', 'authenticated')::text, true);
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time) values
  ('00000000-0000-4000-8000-000000112003', '99911200000028', 'TEST', time '09:00'),
  ('00000000-0000-4000-8000-000000112003', '99911200000028', 'TEST', time '21:00'),
  ('00000000-0000-4000-8000-000000112003', '99911200000011', 'TEST', time '08:00'),
  ('00000000-0000-4000-8000-000000112003', '99911200000011', 'TEST', time '14:00'),
  ('00000000-0000-4000-8000-000000112003', '99911200000011', 'TEST', time '20:00');
reset role;

do $$ declare v bigint; begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112002', '00000000-0000-4000-8000-000000112011',
         'major_interaction:00000000-0000-4000-8000-000000112002:99911200000011:99911200000028:' || pg_temp.gun());
  assert v = 1 and pg_temp.olay('00000000-0000-4000-8000-000000112002') = 1,
    format('c: Y 2 satır + X 3 satır (ayrı INSERT) için 1 olay beklenirdi; gelen %s', v);
  v := pg_temp.olay('00000000-0000-4000-8000-000000112003', '00000000-0000-4000-8000-000000112011',
         'major_interaction:00000000-0000-4000-8000-000000112003:99911200000011:99911200000028:' || pg_temp.gun());
  assert v = 1 and pg_temp.olay('00000000-0000-4000-8000-000000112003') = 1,
    format('c: Y 2 satır + X 3 satır (tek INSERT) için 1 olay beklenirdi; gelen %s', v);
end $$;

-- ---------------------------------------------------------------------------
-- e) Kendi iki maddesi arasında major kural olan ürün 2 doz saatiyle → 0 olay
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000042', array['10:00', '22:00']);
reset role;

do $$ declare v bigint; begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 2 and not exists (select 1 from public.alerts where event_key like '%99911200000042%'),
    format('e: ürün kendisiyle olay üretmemeli; toplam 2 beklenirdi, gelen %s', v);
end $$;

-- ---------------------------------------------------------------------------
-- f) X ile etkileşen üçüncü ürün Z → ayrı anahtarla ayrı olay
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000035', array['12:00']);
reset role;

do $$ declare v bigint; begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001', null,
         'major_interaction:00000000-0000-4000-8000-000000112001:99911200000011:99911200000035:' || pg_temp.gun());
  assert v = 2, format('f: X–Z için iki aktif yakına birer olay beklenirdi; gelen %s', v);
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 4, format('f: toplam 4 olay (X–Y ve X–Z, yakın başına) beklenirdi; gelen %s', v);
end $$;

-- ---------------------------------------------------------------------------
-- g) Demo ürün, doğrulanmamış kural, moderate kural, demo kural → 0 (gerileme kontrolü)
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000080', array['09:00', '21:00']);
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000059', array['09:00']);
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000066', array['09:00']);
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000073', array['09:00']);
reset role;

do $$ declare v bigint; begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 4, format('g: demo ürün, doğrulanmamış, moderate ve demo kural olay üretmemeli; toplam 4 beklenirdi, gelen %s', v);
end $$;

-- ---------------------------------------------------------------------------
-- h) Aynı gün: olayı yazılmış bir çiftin satırını pasif → aktif yapmak ya da ürünü pasif
--    yapıp yeni satırla yeniden eklemek yeni olay yazmaz (anahtar gün içinde aynı).
--    Başka bir gün: yeniden ekleme de, yeniden etkinleştirme de yakın başına yeni olay yazar.
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-4000-8000-000000112001', 'role', 'authenticated')::text, true);
update public.patient_medications set active = false
where patient_id = '00000000-0000-4000-8000-000000112001' and product_gtin = '99911200000028';
update public.patient_medications set active = true
where patient_id = '00000000-0000-4000-8000-000000112001' and product_gtin = '99911200000028';
reset role;

do $$ declare v bigint; begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 4, format('h1: aynı gün yeniden etkinleştirme yeni olay yazmamalı; toplam 4 beklenirdi, gelen %s', v);
end $$;

set local role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-4000-8000-000000112001', 'role', 'authenticated')::text, true);
update public.patient_medications set active = false
where patient_id = '00000000-0000-4000-8000-000000112001' and product_gtin = '99911200000028';
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000028', array['07:00']);
reset role;

do $$ declare v bigint; begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 4, format('h2: aynı gün ürünü yeni satırla yeniden eklemek yeni olay yazmamalı; toplam 4 beklenirdi, gelen %s', v);
end $$;

-- h3) Başka bir gün yeniden ekleme: X–Y olaylarının gün eki düne çekilir (postgres olarak),
--     sonra Y pasif yapılıp yeni satırla yeniden eklenir
update public.alerts
set event_key = left(event_key, length(event_key) - 10) || pg_temp.gun(1)
where patient_id = '00000000-0000-4000-8000-000000112001'
  and event_key = 'major_interaction:00000000-0000-4000-8000-000000112001:99911200000011:99911200000028:'
                  || pg_temp.gun();

set local role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-4000-8000-000000112001', 'role', 'authenticated')::text, true);
update public.patient_medications set active = false
where patient_id = '00000000-0000-4000-8000-000000112001' and product_gtin = '99911200000028';
select pg_temp.ekle('00000000-0000-4000-8000-000000112001', '99911200000028', array['07:30']);
reset role;

do $$ declare
  v_on constant text := 'major_interaction:00000000-0000-4000-8000-000000112001:99911200000011:99911200000028:';
  v bigint;
begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112011', v_on || pg_temp.gun())
     + pg_temp.olay('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112012', v_on || pg_temp.gun());
  assert v = 2, format('h3: başka gün yeniden eklemede iki aktif yakına birer yeni olay beklenirdi; gelen %s', v);
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001', null, v_on || pg_temp.gun(1));
  assert v = 2, format('h3: dünkü olaylar yerinde kalmalı; gelen %s', v);
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 6, format('h3: toplam 6 beklenirdi; gelen %s', v);
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112013')
     + pg_temp.olay('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112014');
  assert v = 0, format('h3: iptal edilmiş ve bekleyen bağlantıya olay gitmemeli; gelen %s', v);
end $$;

-- h4) Başka bir gün yeniden etkinleştirme: X–Z olaylarının gün eki düne çekilir,
--     sonra Z pasif → aktif yapılır (007'de bu hiç tekrar yazmıyordu; 015 kararıyla yazar)
update public.alerts
set event_key = left(event_key, length(event_key) - 10) || pg_temp.gun(1)
where patient_id = '00000000-0000-4000-8000-000000112001'
  and event_key = 'major_interaction:00000000-0000-4000-8000-000000112001:99911200000011:99911200000035:'
                  || pg_temp.gun();

set local role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-4000-8000-000000112001', 'role', 'authenticated')::text, true);
update public.patient_medications set active = false
where patient_id = '00000000-0000-4000-8000-000000112001' and product_gtin = '99911200000035';
update public.patient_medications set active = true
where patient_id = '00000000-0000-4000-8000-000000112001' and product_gtin = '99911200000035';
reset role;

do $$ declare
  v_on constant text := 'major_interaction:00000000-0000-4000-8000-000000112001:99911200000011:99911200000035:';
  v bigint;
begin
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112011', v_on || pg_temp.gun())
     + pg_temp.olay('00000000-0000-4000-8000-000000112001', '00000000-0000-4000-8000-000000112012', v_on || pg_temp.gun());
  assert v = 2, format('h4: başka gün yeniden etkinleştirmede iki aktif yakına birer yeni olay beklenirdi; gelen %s', v);
  v := pg_temp.olay('00000000-0000-4000-8000-000000112001');
  assert v = 8, format('h4: toplam 8 beklenirdi; gelen %s', v);
end $$;

-- ---------------------------------------------------------------------------
-- Erişim: fonksiyon hâlâ istemciye kapalı ve security definer
-- ---------------------------------------------------------------------------
do $$ begin
  assert not has_function_privilege('authenticated', 'public.record_major_interaction_alerts()', 'execute')
     and not has_function_privilege('anon', 'public.record_major_interaction_alerts()', 'execute'),
    'erişim: anon ve authenticated record_major_interaction_alerts() çağırabilmemeli';
  assert (select prosecdef from pg_proc where oid = 'public.record_major_interaction_alerts()'::regprocedure),
    'erişim: fonksiyon security definer kalmalı';
  assert exists (select 1 from pg_trigger
                 where tgname = 'trg_major_interaction_alerts'
                   and tgrelid = 'public.patient_medications'::regclass and not tgisinternal),
    'erişim: tetikleyici yerinde olmalı';
end $$;

select 'ÜRÜN ÇİFTİ OLAY SENARYOLARI GEÇTİ' as sonuc;
rollback;
