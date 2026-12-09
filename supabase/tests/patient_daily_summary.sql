-- =============================================================================
-- YAKININ GÜNLÜK ÖZETİ SENARYOLARI (Issue #102)
-- =============================================================================
-- * 001 + 002 + 010 uygulanmış bir veritabanında (postgres rolüyle) çalıştırılır.
--   Katalog gerekmez: ürünler kurgusal, testin içinde.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Saat karşılaştırması gerçek saate göre yapıldığı için durumlar iki gün üzerinden
--   denenir: iki gün önce (saatler geçmiş) ve iki gün sonra (saatler gelmemiş).
-- * Sonda "GÜNLÜK ÖZET SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak)
-- ---------------------------------------------------------------------------
-- P: hasta · P2: başka hasta · C: P'nin aktif yakını · R: iptal edilmiş · Q: bekleyen
-- X: kimseyle bağlantısı olmayan kullanıcı
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000102001', 'test-102-hasta@example.invalid'),
  ('00000000-0000-4000-8000-000000102002', 'test-102-hasta2@example.invalid'),
  ('00000000-0000-4000-8000-000000102011', 'test-102-yakin@example.invalid'),
  ('00000000-0000-4000-8000-000000102012', 'test-102-yakin-iptal@example.invalid'),
  ('00000000-0000-4000-8000-000000102013', 'test-102-yakin-bekleyen@example.invalid'),
  ('00000000-0000-4000-8000-000000102099', 'test-102-ilgisiz@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #102' from auth.users where email like 'test-102-%@example.invalid'
on conflict (id) do update set display_name = excluded.display_name;

insert into public.caregiver_links (patient_id, caregiver_id, status) values
  ('00000000-0000-4000-8000-000000102001', '00000000-0000-4000-8000-000000102011', 'active'),
  ('00000000-0000-4000-8000-000000102001', '00000000-0000-4000-8000-000000102012', 'revoked'),
  ('00000000-0000-4000-8000-000000102001', '00000000-0000-4000-8000-000000102013', 'pending');

insert into public.products (gtin, display_name, is_demo, data_source) values
  ('99983000000017', 'TEST102 İlaç A (kurgusal)', false, 'test #102'),
  ('99983000000024', 'TEST102 İlaç B (kurgusal)', false, 'test #102'),
  ('99983000000031', 'TEST102 İlaç C (kurgusal)', false, 'test #102'),
  ('99983000000048', 'TEST102 İlaç D (kurgusal)', false, 'test #102'),
  ('99983000000055', 'TEST102 İlaç E (kurgusal)', false, 'test #102'),
  ('99983000000062', 'TEST102 İlaç F (kurgusal)', false, 'test #102');

-- Günler (Türkiye saati): G = iki gün önce, S = iki gün sonra
create temp table _gun on commit drop as
select (now() at time zone 'Europe/Istanbul')::date - 2 as gecmis,
       (now() at time zone 'Europe/Istanbul')::date + 2 as gelecek;
grant select on _gun to authenticated;

-- P'nin ilaçları (G'den 10 gün önce eklendi):
--   a 09:00 G'de 'taken' · b 13:00 G'de 'skipped' · c 20:00 kayıt yok
--   d 08:00 PASİF · e 07:00 G günü 10:00'da eklendi (G'de listelenmez)
--   f 06:00 G günü 07:00'de eklendi ama G için kaydı var (listelenir)
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time, active, created_at)
select '00000000-0000-4000-8000-000000102001', v.gtin, v.etiket, v.saat::time, v.aktif,
       case v.eklenme
         when 'eski' then (g.gecmis - 10)::timestamp at time zone 'Europe/Istanbul'
         else (g.gecmis + v.eklenme::time) at time zone 'Europe/Istanbul'
       end
from _gun g, (values
  ('99983000000017', 'a 1x1', '09:00', true,  'eski'),
  ('99983000000024', 'b 1x1', '13:00', true,  'eski'),
  ('99983000000031', 'c 1x1', '20:00', true,  'eski'),
  ('99983000000048', 'd 1x1', '08:00', false, 'eski'),
  ('99983000000055', 'e 1x1', '07:00', true,  '10:00'),
  ('99983000000062', 'f 1x1', '06:00', true,  '07:00')
) as v(gtin, etiket, saat, aktif, eklenme);

-- P2'nin ilacı (C bu hastaya bağlı değil)
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-000000102002', '99983000000017', 'p2 1x1', time '09:00');

create temp table _ilac on commit drop as
select split_part(dose_label, ' ', 1) as ad, id
from public.patient_medications where patient_id = '00000000-0000-4000-8000-000000102001';
grant select on _ilac to authenticated;

insert into public.dose_events (patient_id, patient_medication_id, scheduled_date, status, confirmed_at)
select '00000000-0000-4000-8000-000000102001', i.id, g.gecmis, v.durum,
       (g.gecmis + v.saat::time) at time zone 'Europe/Istanbul'
from _gun g, (values ('a', 'taken', '09:05'), ('b', 'skipped', '13:10'), ('f', 'taken', '07:30')) as v(ad, durum, saat)
join _ilac i using (ad);

-- Yardımcı: verilen kullanıcı olarak özet (satırları json dizisi olarak)
create function pg_temp.ozet(p_kim text, p_hasta text, p_gun date) returns jsonb language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_kim, 'role', 'authenticated')::text, true);
  return coalesce((select jsonb_agg(to_jsonb(s)) from public.patient_daily_summary(p_hasta::uuid, p_gun) s), '[]'::jsonb);
end $$;

-- Yardımcı: çağrı hata verirse SQLSTATE ve mesajı döndür
create function pg_temp.hata(p_kim text, p_hasta text, p_gun date) returns text language plpgsql as $$
begin
  perform pg_temp.ozet(p_kim, p_hasta, p_gun);
  return 'hata yok';
exception when others then
  return sqlstate || ' ' || sqlerrm;
end $$;

set local role authenticated;

-- ---------------------------------------------------------------------------
-- 1) Hastanın kendisi, geçmiş gün
-- ---------------------------------------------------------------------------
do $$ declare
  r jsonb := pg_temp.ozet('00000000-0000-4000-8000-000000102001', '00000000-0000-4000-8000-000000102001',
                          (select gecmis from _gun));
begin
  assert jsonb_array_length(r) = 4,
    format('1a: G günü için 4 satır olmalı (a, b, c, f; d pasif, e sonradan eklendi); gelen %s', r);

  assert (select array_agg(x->>'dose_label' order by ord) from jsonb_array_elements(r) with ordinality as t(x, ord))
         = array['f 1x1', 'a 1x1', 'b 1x1', 'c 1x1'],
    '1b: satırlar saate göre sıralı olmalı (06:00, 09:00, 13:00, 20:00)';

  assert (select array_agg(x->>'status' || '|' || (x->>'status_label') order by x->>'scheduled_time')
          from jsonb_array_elements(r) x)
         = array['taken|Doz onaylandı', 'taken|Doz onaylandı', 'skipped|Atlandı olarak işaretlendi',
                 'not_confirmed|Alımı onaylanmadı'],
    format('1c: durumlar f taken, a taken, b skipped, c not_confirmed olmalı; gelen %s', r);

  assert (select x->>'product_name' from jsonb_array_elements(r) x where x->>'dose_label' = 'a 1x1')
         = 'TEST102 İlaç A (kurgusal)',
    '1d: ilaç adı ürün adından gelmeli';

  assert (select (x->>'recorded_at') is not null from jsonb_array_elements(r) x where x->>'dose_label' = 'a 1x1')
     and (select (x->>'recorded_at') is null from jsonb_array_elements(r) x where x->>'dose_label' = 'c 1x1'),
    '1e: kaydı olan dozda kayıt zamanı dolu, olmayanda boş olmalı';

  assert not exists (select 1 from jsonb_array_elements(r) x where x->>'dose_label' in ('d 1x1', 'e 1x1')),
    '1f: pasif ilaç (d) ve o günün saatinden sonra eklenen ilaç (e) listelenmemeli';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Gelecek gün: saati gelmemiş dozlar
-- ---------------------------------------------------------------------------
do $$ declare
  r jsonb := pg_temp.ozet('00000000-0000-4000-8000-000000102001', '00000000-0000-4000-8000-000000102001',
                          (select gelecek from _gun));
begin
  assert jsonb_array_length(r) = 5,
    format('2a: S günü için 5 satır olmalı (a, b, c, e, f; d pasif); gelen %s', r);
  assert not exists (select 1 from jsonb_array_elements(r) x
                     where x->>'status' <> 'upcoming' or x->>'status_label' <> 'Henüz saati gelmedi'),
    '2b: saati gelmemiş bütün dozlar upcoming / "Henüz saati gelmedi" olmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 3) Aktif yakın aynı özeti görür
-- ---------------------------------------------------------------------------
do $$ begin
  assert pg_temp.ozet('00000000-0000-4000-8000-000000102011', '00000000-0000-4000-8000-000000102001',
                      (select gecmis from _gun))
       = pg_temp.ozet('00000000-0000-4000-8000-000000102001', '00000000-0000-4000-8000-000000102001',
                      (select gecmis from _gun)),
    '3a: aktif yakın hastanın kendisiyle aynı özeti görmeli';

  -- Tarih verilmezse bugün; hata vermeden dönmeli ve pasif ilaç yine yok
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-000000102011', 'role', 'authenticated')::text, true);
  assert not exists (select 1 from public.patient_daily_summary('00000000-0000-4000-8000-000000102001')
                     where dose_label = 'd 1x1'),
    '3b: tarih verilmeden (bugün) çağrılabilmeli, pasif ilaç görünmemeli';
end $$;

-- ---------------------------------------------------------------------------
-- 4) İzinsiz erişim: boş liste değil, hata
-- ---------------------------------------------------------------------------
do $$ declare v text; begin
  v := pg_temp.hata('00000000-0000-4000-8000-000000102012', '00000000-0000-4000-8000-000000102001', (select gecmis from _gun));
  assert v = '42501 hasta_verisine_erisim_yok', format('4a: iptal edilmiş yakın hata almalı; gelen %s', v);

  v := pg_temp.hata('00000000-0000-4000-8000-000000102013', '00000000-0000-4000-8000-000000102001', (select gecmis from _gun));
  assert v = '42501 hasta_verisine_erisim_yok', format('4b: bekleyen bağlantı hata almalı; gelen %s', v);

  v := pg_temp.hata('00000000-0000-4000-8000-000000102099', '00000000-0000-4000-8000-000000102001', (select gecmis from _gun));
  assert v = '42501 hasta_verisine_erisim_yok', format('4c: ilgisiz kullanıcı hata almalı; gelen %s', v);

  v := pg_temp.hata('00000000-0000-4000-8000-000000102011', '00000000-0000-4000-8000-000000102002', (select gecmis from _gun));
  assert v = '42501 hasta_verisine_erisim_yok', format('4d: yakın bağlı olmadığı hastayı görememeli; gelen %s', v);

  v := pg_temp.hata('00000000-0000-4000-8000-000000102001', null, (select gecmis from _gun));
  assert v = '22023 hasta_belirtilmedi', format('4e: hasta kimliği boşsa hata vermeli; gelen %s', v);
end $$;

reset role;

-- 4f) Oturumsuz (anon) çağıramaz
do $$ begin
  assert not has_function_privilege('anon', 'public.patient_daily_summary(uuid, date)', 'execute')
     and has_function_privilege('authenticated', 'public.patient_daily_summary(uuid, date)', 'execute'),
    '4f: anon çağıramamalı, authenticated çağırabilmeli';
end $$;

-- ---------------------------------------------------------------------------
-- 5) Metin sınırları
-- ---------------------------------------------------------------------------
do $$ begin
  assert not exists (
    select 1 from (values ('Doz onaylandı'), ('Atlandı olarak işaretlendi'), ('Alımı onaylanmadı'), ('Henüz saati gelmedi')) t(m)
    where lower(m) ~ '(alınmadı|alinmadi|güvenli|guvenli)'),
    '5a: durum metinlerinde "alınmadı" ya da "güvenli" olmamalı';
  assert position('alınmadı' in lower(pg_get_functiondef('public.patient_daily_summary(uuid, date)'::regprocedure))) = 0
     and position('güvenli' in lower(pg_get_functiondef('public.patient_daily_summary(uuid, date)'::regprocedure))) = 0,
    '5b: fonksiyon tanımında "alınmadı" ya da "güvenli" geçmemeli';
end $$;

select 'GÜNLÜK ÖZET SENARYOLARI GEÇTİ' as sonuc;
rollback;
