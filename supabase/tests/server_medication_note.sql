-- =============================================================================
-- SUNUCU İLAÇ NOTU SENARYOLARI (#130, #131 · migration 016)
-- =============================================================================
-- * 001 + 002 + 006 + 012 + 016 uygulanmış bir veritabanında (postgres rolüyle) çalışır.
--   Madde, ürün ve kurallar kurgusal, testin içinde.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Sonda "SUNUCU İLAÇ NOTU SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak)
-- ---------------------------------------------------------------------------
-- P: senaryo hastası · P2: başka bir hasta (P'nin listesi ona karışmamalı)
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000131001', 'test-131-hasta@example.invalid'),
  ('00000000-0000-4000-8000-000000131002', 'test-131-hasta2@example.invalid'),
  ('00000000-0000-4000-8000-000000131003', 'test-131-hasta3@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #131' from auth.users where email like 'test-131-%@example.invalid'
on conflict (id) do update set display_name = excluded.display_name;

-- Maddeler: A–B major (doğrulanmış), A–C moderate, A–E major ama doğrulanmamış,
-- A–F major ama DEMO kural, D needs_review
insert into public.ingredients (id, normalized_name, display_name, needs_review) values
  ('00000000-0000-4000-8000-0000001310a1', 'test131 madde a', 'test131 madde a', false),
  ('00000000-0000-4000-8000-0000001310a2', 'test131 madde b', 'test131 madde b', false),
  ('00000000-0000-4000-8000-0000001310a3', 'test131 madde c', 'test131 madde c', false),
  ('00000000-0000-4000-8000-0000001310a4', 'test131 madde d', 'test131 madde d', true),
  ('00000000-0000-4000-8000-0000001310a5', 'test131 madde e', 'test131 madde e', false),
  ('00000000-0000-4000-8000-0000001310a6', 'test131 madde f', 'test131 madde f', false);

insert into public.products (gtin, display_name, is_demo, data_source) values
  ('99983100000011', 'TEST131 İlaç A',       false, 'test #131'),
  ('99983100000028', 'TEST131 İlaç B',       false, 'test #131'),
  ('99983100000035', 'TEST131 İlaç C',       false, 'test #131'),
  ('99983100000042', 'TEST131 İlaç C2',      false, 'test #131'),
  ('99983100000059', 'TEST131 İlaç D',       false, 'test #131'),
  ('99983100000066', 'TEST131 Maddesiz',     false, 'test #131'),
  ('99983100000073', 'TEST131 Demo B',       true,  'test #131'),
  ('99983100000080', 'TEST131 İlaç E',       false, 'test #131'),
  ('99983100000097', 'TEST131 İlaç F',       false, 'test #131'),
  ('99983100000103', 'TEST131 İlaç B2',      false, 'test #131'),
  ('99983100000110', 'TEST131 ' || repeat('Uzun', 120), false, 'test #131');

insert into public.product_ingredients (product_gtin, ingredient_id) values
  ('99983100000011', '00000000-0000-4000-8000-0000001310a1'),
  ('99983100000028', '00000000-0000-4000-8000-0000001310a2'),
  ('99983100000035', '00000000-0000-4000-8000-0000001310a3'),
  ('99983100000042', '00000000-0000-4000-8000-0000001310a3'),
  ('99983100000059', '00000000-0000-4000-8000-0000001310a4'),
  ('99983100000073', '00000000-0000-4000-8000-0000001310a2'),
  ('99983100000080', '00000000-0000-4000-8000-0000001310a5'),
  ('99983100000097', '00000000-0000-4000-8000-0000001310a6'),
  ('99983100000103', '00000000-0000-4000-8000-0000001310a2'),
  ('99983100000110', '00000000-0000-4000-8000-0000001310a2');

insert into public.interaction_rules
  (ingredient_a_id, ingredient_b_id, severity, explanation, source_name, source_reference,
   verified_on, is_verified, is_demo)
select least(a::uuid, b::uuid), greatest(a::uuid, b::uuid), s,
       'TEST #131 kuralı. Hekiminize veya eczacınıza danışın.', 'TEST #131 kaynağı',
       '[#131 test] https://example.invalid', date '2026-12-10', v, d
from (values
  ('00000000-0000-4000-8000-0000001310a1', '00000000-0000-4000-8000-0000001310a2', 'major',    true,  false),
  ('00000000-0000-4000-8000-0000001310a1', '00000000-0000-4000-8000-0000001310a3', 'moderate', true,  false),
  ('00000000-0000-4000-8000-0000001310a1', '00000000-0000-4000-8000-0000001310a5', 'major',    false, false),
  ('00000000-0000-4000-8000-0000001310a1', '00000000-0000-4000-8000-0000001310a6', 'major',    true,  true)
) as t(a, b, s, v, d);

-- ---------------------------------------------------------------------------
-- 1) Yetkiler ve tetikleyici
-- ---------------------------------------------------------------------------
do $$
begin
  assert exists (select 1 from pg_trigger
                  where tgname = 'trg_server_medication_note'
                    and tgrelid = 'public.patient_medications'::regclass
                    and not tgisinternal),
    '1a: trg_server_medication_note tetikleyicisi yok';
  assert not has_function_privilege('authenticated', 'public.medication_note_for(uuid,text)', 'EXECUTE'),
    '1b: medication_note_for istemciye açık olmamalı';
  assert not has_function_privilege('anon', 'public.medication_note_for(uuid,text)', 'EXECUTE'),
    '1c: medication_note_for anon''a açık olmamalı';
  assert has_column_privilege('authenticated', 'public.patient_medications', 'pharmacist_note', 'INSERT'),
    '1d: eski sürümler için INSERT yetkisi korunmalı';
  assert not has_column_privilege('authenticated', 'public.patient_medications', 'pharmacist_note', 'UPDATE'),
    '1e: notu istemci güncelleyememeli';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Hasta P oturumu: notlar sunucuda üretilir, istemci metni yok sayılır
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000131001","role":"authenticated"}', true);

-- 2a) Boş listeye A: kural yok → not yok (istemci bir not gönderse bile)
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time, pharmacist_note)
values ('00000000-0000-4000-8000-000000131001', '99983100000011', '1 tablet', '08:00',
        'İstemciden gelen yanlış not');

-- 2b) B üç doz saatiyle tek INSERT, istemci notu yanlış: hepsine ciddi etkileşim notu
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time, pharmacist_note)
values
  ('00000000-0000-4000-8000-000000131001', '99983100000028', '1 tablet', '08:00', 'YANLIŞ'),
  ('00000000-0000-4000-8000-000000131001', '99983100000028', '1 tablet', '14:00', 'YANLIŞ'),
  ('00000000-0000-4000-8000-000000131001', '99983100000028', '1 tablet', '20:00', null);

-- 2c) C: A ile yalnızca moderate → kalıcı not yok
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000035', '1 tablet', '09:00');

-- 2d) C2: C ile aynı etken madde (A ile moderate, major yok) → aynı etken madde notu
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000042', '1 tablet', '10:00');

-- 2e) D: needs_review madde → tamamlanamadı
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000059', '1 tablet', '11:00');

-- 2f) Etken maddesi kayıtlı olmayan ürün → tamamlanamadı
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000066', '1 tablet', '12:00');

-- 2g) DEMO ürün (B maddeli, A ile major olurdu) → ciddi değil, tamamlanamadı
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000073', '1 tablet', '13:00');

-- 2h) E: A ile major ama kural doğrulanmamış → not yok
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000080', '1 tablet', '15:00');

-- 2i) F: A ile major ama DEMO kural → not yok
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000097', '1 tablet', '16:00');

reset role;

do $$
declare
  v_not text;
  v_tamamlanamadi constant text :=
    'DEMO · Etkileşim kontrolü tamamlanamadı. Eczacınıza danışın. '
    'Bu kayıt, ilacın güvenli olduğu anlamına gelmez.';
begin
  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000011';
  assert v_not is null, format('2a: kuralı olmayan ilaçta not olmamalı, gelen: %s', v_not);

  assert (select count(*) from public.patient_medications
           where patient_id = '00000000-0000-4000-8000-000000131001'
             and product_gtin = '99983100000028'
             and pharmacist_note = 'DEMO · Ciddi etkileşim kaydı: listedeki TEST131 İlaç A ile '
                                   'birlikte kullanımı kaynakta ciddi etkileşim olarak geçiyor. '
                                   'Eczacınıza veya hekiminize danışın.') = 3,
    '2b: üç doz satırının üçü de ciddi etkileşim notu almalı';
  assert not exists (select 1 from public.patient_medications
                      where patient_id = '00000000-0000-4000-8000-000000131001'
                        and pharmacist_note in ('YANLIŞ', 'İstemciden gelen yanlış not')),
    '2b: istemcinin gönderdiği not kaydedilmemeli';
  assert not exists (select 1 from public.patient_medications
                      where patient_id = '00000000-0000-4000-8000-000000131001'
                        and product_gtin = '99983100000028'
                        and pharmacist_note like '%Aynı etken madde%'),
    '2b: aynı INSERT''in kardeş satırları birbirine "aynı etken madde" dememeli';

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000035';
  assert v_not is null, format('2c: moderate kuralda kalıcı not olmamalı, gelen: %s', v_not);

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000042';
  assert v_not = 'DEMO · Aynı etken madde: test131 madde c, listedeki TEST131 İlaç C içinde de var. '
                 'Eczacınıza danışın.',
    format('2d: aynı etken madde notu beklenen biçimde değil, gelen: %s', v_not);

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000059';
  assert v_not = v_tamamlanamadi, format('2e: needs_review için tamamlanamadı notu bekleniyordu, gelen: %s', v_not);

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000066';
  assert v_not = v_tamamlanamadi, format('2f: etken maddesiz ürün için tamamlanamadı bekleniyordu, gelen: %s', v_not);

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000073';
  assert v_not = v_tamamlanamadi, format('2g: DEMO ürün için tamamlanamadı bekleniyordu, gelen: %s', v_not);

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000080';
  assert v_not is null, format('2h: doğrulanmamış kural not üretmemeli, gelen: %s', v_not);

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000097';
  assert v_not is null, format('2i: DEMO kural not üretmemeli, gelen: %s', v_not);

  assert not exists (select 1 from public.patient_medications
                      where patient_id = '00000000-0000-4000-8000-000000131001'
                        and pharmacist_note like '%güvenli%'
                        and pharmacist_note not like '%güvenli olduğu anlamına gelmez%'),
    '2j: "güvenli" yalnızca olumsuz cümlede geçebilir';
end $$;

-- ---------------------------------------------------------------------------
-- 3) Pasif ilaçlar ve başka hastalar hesaba katılmaz
-- ---------------------------------------------------------------------------
-- A pasif: B2 (B maddeli) artık A ile ciddi değil; aktif B ile aynı etken madde
update public.patient_medications set active = false
 where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000011';

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000131001","role":"authenticated"}', true);
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131001', '99983100000103', '1 tablet', '17:00');

-- P2'nin listesi boş: B eklemesi P'deki A'yı görmemeli
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000131002","role":"authenticated"}', true);
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131002', '99983100000028', '1 tablet', '08:00');
reset role;

do $$
declare
  v_not text;
begin
  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131001' and product_gtin = '99983100000103';
  assert v_not = 'DEMO · Aynı etken madde: test131 madde b, listedeki TEST131 İlaç B içinde de var. '
                 'Eczacınıza danışın.',
    format('3a: pasif A yok sayılıp aynı etken madde notu bekleniyordu, gelen: %s', v_not);

  select pharmacist_note into v_not from public.patient_medications
   where patient_id = '00000000-0000-4000-8000-000000131002' and product_gtin = '99983100000028';
  assert v_not is null, format('3b: başka hastanın listesi karışmamalı, gelen: %s', v_not);
end $$;

-- ---------------------------------------------------------------------------
-- 4) Not 500 karakteri asla aşmaz (uzun ürün adı)
-- ---------------------------------------------------------------------------
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000131003', '99983100000110', '1 tablet', '08:00');

do $$
declare
  v_not text := public.medication_note_for('00000000-0000-4000-8000-000000131003', '99983100000011');
begin
  assert v_not like 'DEMO · Ciddi etkileşim kaydı: listedeki TEST131 Uzun%',
    format('4a: uzun adlı ürünle ciddi etkileşim notu bekleniyordu, gelen: %s', left(v_not, 80));
  assert char_length(v_not) <= 500, '4b: not 500 karakteri aşmamalı';
end $$;

-- 4c) 501 karakterlik istemci notu artık hata vermez, sunucu notu yazılır
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000131003","role":"authenticated"}', true);
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time, pharmacist_note)
values ('00000000-0000-4000-8000-000000131003', '99983100000035', '1 tablet', '09:00', repeat('A', 501));
reset role;

do $$
begin
  assert exists (select 1 from public.patient_medications
                  where patient_id = '00000000-0000-4000-8000-000000131003'
                    and product_gtin = '99983100000035'
                    and pharmacist_note is null),
    '4c: istemcinin uzun notu yok sayılmalı, kural olmadığı için not boş kalmalı';
end $$;

select 'SUNUCU İLAÇ NOTU SENARYOLARI GEÇTİ' as sonuc;

rollback;
