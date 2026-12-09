-- =============================================================================
-- SUNUCU OLAY KAYDI SENARYOLARI (Issue #71)
-- =============================================================================
-- * 001 + 002 + 005 + 007 uygulanmış bir veritabanında (postgres rolüyle) çalıştırılır.
--   Katalog ya da kural seed'i gerekmez: madde, ürün ve kurallar kurgusal, testin içinde.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Zaman gerektiren adımlar record_unconfirmed_dose_alerts()'e p_now verilerek
--   sabit bir günde (10 Aralık 2026, Türkiye saati) denenir.
-- * Sonda "OLAY KAYDI SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak)
-- ---------------------------------------------------------------------------
-- P: hasta (iki aktif yakın, bir iptal, bir bekleyen) · P2: yakını olmayan hasta
-- P3: doz senaryoları için hasta · X: kimseyle bağlantısı olmayan kullanıcı
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000071001', 'test-71-hasta@example.invalid'),
  ('00000000-0000-4000-8000-000000071002', 'test-71-hasta2@example.invalid'),
  ('00000000-0000-4000-8000-000000071003', 'test-71-hasta3@example.invalid'),
  ('00000000-0000-4000-8000-000000071011', 'test-71-yakin1@example.invalid'),
  ('00000000-0000-4000-8000-000000071012', 'test-71-yakin2@example.invalid'),
  ('00000000-0000-4000-8000-000000071013', 'test-71-yakin-iptal@example.invalid'),
  ('00000000-0000-4000-8000-000000071014', 'test-71-yakin-bekleyen@example.invalid'),
  ('00000000-0000-4000-8000-000000071099', 'test-71-ilgisiz@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #71' from auth.users where email like 'test-71-%@example.invalid'
on conflict (id) do update set display_name = excluded.display_name;

insert into public.caregiver_links (patient_id, caregiver_id, status) values
  ('00000000-0000-4000-8000-000000071001', '00000000-0000-4000-8000-000000071011', 'active'),
  ('00000000-0000-4000-8000-000000071001', '00000000-0000-4000-8000-000000071012', 'active'),
  ('00000000-0000-4000-8000-000000071001', '00000000-0000-4000-8000-000000071013', 'revoked'),
  ('00000000-0000-4000-8000-000000071001', '00000000-0000-4000-8000-000000071014', 'pending'),
  ('00000000-0000-4000-8000-000000071003', '00000000-0000-4000-8000-000000071011', 'active'),
  ('00000000-0000-4000-8000-000000071003', '00000000-0000-4000-8000-000000071013', 'revoked');

-- Kurgusal maddeler: A–B major (doğrulanmış), A–C moderate, A–D major ama doğrulanmamış,
-- A–E major ama demo kural
insert into public.ingredients (id, normalized_name, display_name) values
  ('00000000-0000-4000-8000-0000000710a1', 'test71 madde a', 'test71 madde a'),
  ('00000000-0000-4000-8000-0000000710a2', 'test71 madde b', 'test71 madde b'),
  ('00000000-0000-4000-8000-0000000710a3', 'test71 madde c', 'test71 madde c'),
  ('00000000-0000-4000-8000-0000000710a4', 'test71 madde d', 'test71 madde d'),
  ('00000000-0000-4000-8000-0000000710a5', 'test71 madde e', 'test71 madde e');

insert into public.products (gtin, display_name, is_demo, data_source) values
  ('99982000000010', 'TEST71 İlaç A (kurgusal)', false, 'test #71'),
  ('99982000000027', 'TEST71 İlaç B (kurgusal)', false, 'test #71'),
  ('99982000000034', 'TEST71 İlaç C (kurgusal)', false, 'test #71'),
  ('99982000000041', 'TEST71 İlaç D (kurgusal)', false, 'test #71'),
  ('99982000000058', 'TEST71 İlaç E (kurgusal)', false, 'test #71'),
  ('99982000000065', 'TEST71 Demo B (kurgusal)', true,  'test #71');

insert into public.product_ingredients (product_gtin, ingredient_id) values
  ('99982000000010', '00000000-0000-4000-8000-0000000710a1'),
  ('99982000000027', '00000000-0000-4000-8000-0000000710a2'),
  ('99982000000034', '00000000-0000-4000-8000-0000000710a3'),
  ('99982000000041', '00000000-0000-4000-8000-0000000710a4'),
  ('99982000000058', '00000000-0000-4000-8000-0000000710a5'),
  ('99982000000065', '00000000-0000-4000-8000-0000000710a2');

insert into public.interaction_rules
  (ingredient_a_id, ingredient_b_id, severity, explanation, source_name, source_reference,
   verified_on, is_verified, is_demo)
select least(a::uuid, b::uuid), greatest(a::uuid, b::uuid), s,
       'TEST #71 kuralı. Hekiminize veya eczacınıza danışın.', 'TEST #71 kaynağı',
       '[#71 test] https://example.invalid', date '2026-12-06', v, d
from (values
  ('00000000-0000-4000-8000-0000000710a1', '00000000-0000-4000-8000-0000000710a2', 'major',    true,  false),
  ('00000000-0000-4000-8000-0000000710a1', '00000000-0000-4000-8000-0000000710a3', 'moderate', true,  false),
  ('00000000-0000-4000-8000-0000000710a1', '00000000-0000-4000-8000-0000000710a4', 'major',    false, false),
  ('00000000-0000-4000-8000-0000000710a1', '00000000-0000-4000-8000-0000000710a5', 'major',    true,  true)
) as t(a, b, s, v, d);

-- Eklenen ilaç satırlarının id'leri
create temp table _ilac (ad text primary key, id uuid not null) on commit drop;
grant select, insert on _ilac to authenticated;

-- Yardımcı: verilen hasta olarak oturum açmış gibi listesine ilaç ekle
create function pg_temp.ekle(p_hasta text, p_ad text, p_gtin text) returns uuid language plpgsql as $$
declare v_id uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_hasta, 'role', 'authenticated')::text, true);
  insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
  values (p_hasta::uuid, p_gtin, 'TEST', time '09:00')
  returning id into v_id;
  insert into _ilac (ad, id) values (p_ad, v_id);
  return v_id;
end $$;

-- Yardımcı: verilen kullanıcı olarak alerts'te kaç satır görünüyor (RLS)
create function pg_temp.gorunen(p_kim text) returns bigint language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_kim, 'role', 'authenticated')::text, true);
  return (select count(*) from public.alerts);
end $$;

-- ---------------------------------------------------------------------------
-- 1) Ciddi etkileşim olayı (hasta kendi listesine ilaç ekliyor)
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000071001', 'p_a', '99982000000010');
reset role;

do $$ begin
  assert (select count(*) from public.alerts where patient_id = '00000000-0000-4000-8000-000000071001') = 0,
    '1a: listede tek ilaç varken olay yazılmamalı';
end $$;

set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000071001', 'p_b', '99982000000027');
reset role;

-- Anahtar 015'ten beri hasta + ürün çifti + gün (Türkiye günü):
-- major_interaction:<hasta>:<küçük GTIN>:<büyük GTIN>:<YYYY-MM-DD>
do $$ declare
  v_anahtar text := 'major_interaction:00000000-0000-4000-8000-000000071001:99982000000010:99982000000027:'
                    || to_char((now() at time zone 'Europe/Istanbul')::date, 'YYYY-MM-DD');
begin
  assert (select count(*) from public.alerts
          where patient_id = '00000000-0000-4000-8000-000000071001'
            and kind = 'major_interaction' and event_key = v_anahtar) = 2,
    '1b: A–B (major, doğrulanmış) için iki aktif yakına birer olay yazılmalı';

  assert (select array_agg(caregiver_id order by caregiver_id) from public.alerts
          where patient_id = '00000000-0000-4000-8000-000000071001')
         = array['00000000-0000-4000-8000-000000071011', '00000000-0000-4000-8000-000000071012']::uuid[],
    '1c: iptal edilmiş ve bekleyen bağlantıya olay gitmemeli';

  assert not exists (select 1 from public.alerts
                     where patient_id = '00000000-0000-4000-8000-000000071001'
                       and not (safe_message like 'DEMO%'
                                and safe_message like '%TEST71 İlaç A%'
                                and safe_message like '%TEST71 İlaç B%'
                                and safe_message like '%danışın%'
                                and lower(safe_message) !~ '(güvenli|guvenli)')),
    '1d: metin DEMO etiketli olmalı, iki ilacı adıyla söylemeli, danışmaya yönlendirmeli, "güvenli" dememeli';
end $$;

-- Moderate kural, doğrulanmamış kural, demo kural ve demo ürün olay üretmez
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000071001', 'p_c', '99982000000034');
select pg_temp.ekle('00000000-0000-4000-8000-000000071001', 'p_d', '99982000000041');
select pg_temp.ekle('00000000-0000-4000-8000-000000071001', 'p_e', '99982000000058');
select pg_temp.ekle('00000000-0000-4000-8000-000000071001', 'p_demo_b', '99982000000065');
reset role;

do $$ begin
  assert (select count(*) from public.alerts where patient_id = '00000000-0000-4000-8000-000000071001') = 2,
    '1e: moderate, doğrulanmamış ya da demo kural ve demo ürün olay üretmemeli';
end $$;

-- B'yi pasif yapıp yeniden etkinleştirmek aynı olayı tekrar yazmaz; doz saati değişikliği de
set local role authenticated;
update public.patient_medications set active = false where id = (select id from _ilac where ad = 'p_b');
update public.patient_medications set active = true  where id = (select id from _ilac where ad = 'p_b');
update public.patient_medications set scheduled_time = time '10:00' where id = (select id from _ilac where ad = 'p_b');
reset role;

do $$ begin
  assert (select count(*) from public.alerts where patient_id = '00000000-0000-4000-8000-000000071001') = 2,
    '1f: yeniden etkinleştirme ve saat değişikliği aynı olayı ikinci kez yazmamalı';
end $$;

-- Yakını olmayan hasta: ekleme çalışır, olay yazılmaz
set local role authenticated;
select pg_temp.ekle('00000000-0000-4000-8000-000000071002', 'p2_a', '99982000000010');
select pg_temp.ekle('00000000-0000-4000-8000-000000071002', 'p2_b', '99982000000027');
reset role;

do $$ begin
  assert (select count(*) from public.alerts where patient_id = '00000000-0000-4000-8000-000000071002') = 0,
    '1g: aktif yakını olmayan hasta için olay satırı yazılmamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Onaylanmayan doz olayı (zamanlanmış kontrol; postgres olarak, p_now ile)
-- ---------------------------------------------------------------------------
-- 1. bölümün ilaçları gerçek saatle eklendi; sabit günlü bu senaryoları etkilemesinler
update public.patient_medications set active = false
where patient_id in ('00000000-0000-4000-8000-000000071001', '00000000-0000-4000-8000-000000071002');

-- P3'ün ilaçları 8 Aralık'tan beri listede, hepsi 09:00
--   m1 A: onay yok · m2 C: 10 Aralık 'taken' · m3 E: 10 Aralık 'skipped'
--   m4 D: 10 Aralık 09:30'da eklendi · m5 B: pasif
--   m6 C: 23:30, onay yok, 10 Aralık 08:00'de eklendi (gece yarısı senaryosu)
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time, active, created_at)
values
  ('00000000-0000-4000-8000-000000071003', '99982000000010', 'm1 sabah', time '09:00', true,  timestamptz '2026-12-08 08:00+03'),
  ('00000000-0000-4000-8000-000000071003', '99982000000034', 'm2 sabah', time '09:00', true,  timestamptz '2026-12-08 08:00+03'),
  ('00000000-0000-4000-8000-000000071003', '99982000000058', 'm3 sabah', time '09:00', true,  timestamptz '2026-12-08 08:00+03'),
  ('00000000-0000-4000-8000-000000071003', '99982000000041', 'm4 sabah', time '09:00', true,  timestamptz '2026-12-10 09:30+03'),
  ('00000000-0000-4000-8000-000000071003', '99982000000027', 'm5 sabah', time '09:00', false, timestamptz '2026-12-08 08:00+03'),
  ('00000000-0000-4000-8000-000000071003', '99982000000034', 'm6 gece',  time '23:30', true,  timestamptz '2026-12-10 08:00+03');

insert into _ilac (ad, id)
select split_part(dose_label, ' ', 1), id from public.patient_medications
where patient_id = '00000000-0000-4000-8000-000000071003';

insert into public.dose_events (patient_id, patient_medication_id, scheduled_date, status)
select '00000000-0000-4000-8000-000000071003', id, date '2026-12-10', s
from (values ('m2', 'taken'), ('m3', 'skipped')) as v(ad, s)
join _ilac using (ad);

do $$ declare
  v_once bigint;
  v_sayi integer;
  v_p3 constant uuid := '00000000-0000-4000-8000-000000071003';
begin
  assert (select count(*) from public.alerts where patient_id = v_p3) = 0,
    '2: P3 kurulumu olay üretmemeli (A–B kuralı var ama B pasif eklendi)';

  -- 2a) 09:59: bekleme süresi (60 dk) dolmadı
  perform public.record_unconfirmed_dose_alerts(interval '60 minutes', timestamptz '2026-12-10 09:59+03');
  assert (select count(*) from public.alerts where patient_id = v_p3) = 0,
    '2a: bekleme süresi dolmadan olay yazılmamalı (önceki günlerin dozları da geri yazılmamalı)';

  -- 2b) 10:00: m1 (onay yok) ve m3 (skipped) için; m2 onaylı, m4 sonradan eklendi, m5 pasif
  select count(*) into v_once from public.alerts;
  v_sayi := public.record_unconfirmed_dose_alerts(interval '60 minutes', timestamptz '2026-12-10 10:00+03');
  assert v_sayi = (select count(*) from public.alerts) - v_once,
    '2b: dönüş değeri yazılan satır sayısı olmalı';
  assert (select array_agg(event_key order by event_key) from public.alerts
          where patient_id = v_p3 and kind = 'unconfirmed_dose')
         = (select array_agg('unconfirmed_dose:' || id::text || ':2026-12-10' order by 'unconfirmed_dose:' || id::text || ':2026-12-10')
            from _ilac where ad in ('m1', 'm3')),
    '2b: yalnız m1 (onay yok) ve m3 (skipped) için olay yazılmalı';
  assert not exists (select 1 from public.alerts
                     where patient_id = v_p3 and caregiver_id <> '00000000-0000-4000-8000-000000071011'),
    '2b: yalnız aktif yakına (iptal edilmiş bağlantıya değil) yazılmalı';

  -- 2c) Aynı kontrol tekrar çalışınca yeni satır yok
  v_sayi := public.record_unconfirmed_dose_alerts(interval '60 minutes', timestamptz '2026-12-10 10:00+03');
  assert (select count(*) from public.alerts where patient_id = v_p3) = 2,
    '2c: aynı doz için olay ikinci kez yazılmamalı';

  -- 2d) Metin
  assert not exists (select 1 from public.alerts
                     where patient_id = v_p3
                       and not (safe_message like 'DEMO%'
                                and safe_message like '%Doz onayı henüz kaydedilmedi%'
                                and safe_message like '%planlanan saat 09:00%'
                                and safe_message like '%TEST71 İlaç%'
                                and lower(safe_message) !~ '(alınmadı|alinmadi|güvenli|guvenli)')),
    '2d: metin DEMO etiketli olmalı, ilacı ve saati söylemeli, "alınmadı" ya da "güvenli" dememeli';

  -- 2e) 23:59: m6'nın (23:30) süresi henüz dolmadı
  perform public.record_unconfirmed_dose_alerts(interval '60 minutes', timestamptz '2026-12-10 23:59+03');
  assert (select count(*) from public.alerts where patient_id = v_p3) = 2,
    '2e: 23:30 dozu için 23:59''da olay yazılmamalı';

  -- 2f) Gece yarısından sonra: m6'nın 10 Aralık dozu yakalanır, eski günlere dönülmez
  perform public.record_unconfirmed_dose_alerts(interval '60 minutes', timestamptz '2026-12-11 00:45+03');
  assert (select count(*) from public.alerts where patient_id = v_p3) = 3
     and exists (select 1 from public.alerts
                 where patient_id = v_p3
                   and event_key = 'unconfirmed_dose:' || (select id from _ilac where ad = 'm6')::text || ':2026-12-10'),
    '2f: son tarihi gece yarısını geçen doz ertesi gün yazılmalı';

  -- 2g) Bekleme süresi parametresi
  perform public.record_unconfirmed_dose_alerts(interval '15 minutes', timestamptz '2026-12-12 09:14+03');
  assert not exists (select 1 from public.alerts where patient_id = v_p3 and event_key like '%:2026-12-12'),
    '2g: 15 dakikalık bekleme süresi dolmadan olay yazılmamalı';
  perform public.record_unconfirmed_dose_alerts(interval '15 minutes', timestamptz '2026-12-12 09:15+03');
  assert exists (select 1 from public.alerts
                 where patient_id = v_p3
                   and event_key = 'unconfirmed_dose:' || (select id from _ilac where ad = 'm1')::text || ':2026-12-12'),
    '2g: 15 dakikalık bekleme süresi dolunca olay yazılmalı';

  -- 2h) Geçersiz bekleme süresi
  begin
    perform public.record_unconfirmed_dose_alerts(interval '-5 minutes', timestamptz '2026-12-12 10:00+03');
    raise exception 'beklenen hata gelmedi';
  exception when invalid_parameter_value then
    assert sqlerrm = 'bekleme_suresi_gecersiz', '2h: negatif bekleme süresi reddedilmeli';
  end;
end $$;

-- ---------------------------------------------------------------------------
-- 3) Erişim
-- ---------------------------------------------------------------------------
-- 3a) İstemci kontrol fonksiyonunu çağıramaz
do $$ begin
  assert not has_function_privilege('anon',
           'public.record_unconfirmed_dose_alerts(interval, timestamptz)', 'execute')
     and not has_function_privilege('authenticated',
           'public.record_unconfirmed_dose_alerts(interval, timestamptz)', 'execute'),
    '3a: anon ve authenticated record_unconfirmed_dose_alerts() çağırabilmemeli';
end $$;

set local role authenticated;

do $$ declare v bigint; begin
  -- 3a) Çağırmayı denerse yetki hatası alır
  begin
    perform set_config('request.jwt.claims',
      json_build_object('sub', '00000000-0000-4000-8000-000000071001', 'role', 'authenticated')::text, true);
    perform public.record_unconfirmed_dose_alerts();
    raise exception '3a: istemci record_unconfirmed_dose_alerts() çağırabilmemeli';
  exception when insufficient_privilege then null;
  end;

  -- 3b) İstemci alerts'e doğrudan yazamaz
  begin
    insert into public.alerts (patient_id, caregiver_id, kind, safe_message, event_key)
    values ('00000000-0000-4000-8000-000000071001', '00000000-0000-4000-8000-000000071011',
            'major_interaction', 'sahte', 'sahte');
    raise exception '3b: istemci alerts tablosuna yazabilmemeli';
  exception when insufficient_privilege then null;
  end;

  -- 3c) Okuma (alerts_read): yakın yalnız kendine yazılanları, iptal/ilgisiz kimse hiçbirini
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000071011');
  assert v = 1 + 7, format('3c: yakın 1, P için 1 + P3 için 7 olay görmeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000071012');
  assert v = 1, format('3c: yakın 2 yalnız P için 1 olay görmeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000071013');
  assert v = 0, format('3c: bağlantısı iptal edilmiş yakın olay görmemeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000071099');
  assert v = 0, format('3c: ilgisiz kullanıcı olay görmemeli; gelen %s', v);
  -- Hasta kendi olaylarını yakın sayısı kadar satır olarak görür (event_key aynı)
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000071001');
  assert v = 2, format('3c: hasta kendi 2 olay satırını görmeli; gelen %s', v);
end $$;

reset role;
select 'OLAY KAYDI SENARYOLARI GEÇTİ' as sonuc;
rollback;
