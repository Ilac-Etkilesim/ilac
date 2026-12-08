-- =============================================================================
-- DOZ KONTROLÜ ZAMANLAMASI VE OLAY ERİŞİMİ SENARYOLARI (Issue #72)
-- =============================================================================
-- * 001 + 002 + 006 + 007 + 009 uygulanmış bir veritabanında (postgres rolüyle)
--   çalıştırılır. CI'da cron şeması supabase/ci/supabase_taklit.sql ile taklit edilir;
--   ilac-dev'de gerçek pg_cron'un cron.job tablosu okunur.
-- * Katalog ya da seed gerekmez: kullanıcılar, ürün ve olaylar kurgusal, testin içinde.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Olaylar 007'deki kontrol fonksiyonuna p_now verilerek sabit bir günde
--   (10 Aralık 2026, Türkiye saati) yazılır.
-- * Sonda "DOZ KONTROLÜ ZAMANLAMA VE ERİŞİM SENARYOLARI GEÇTİ" görünüyorsa
--   hepsi geçmiştir (hem not hem tablo sonucu olarak verilir; SQL Editor
--   notları göstermez).
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) Zamanlanmış görev kaydı (postgres olarak)
-- ---------------------------------------------------------------------------
do $$ declare
  v_sayi bigint;
  v_job record;
begin
  select count(*) into v_sayi from cron.job where jobname = 'onaylanmayan-doz-kontrolu';
  assert v_sayi = 1,
    format('1a: ''onaylanmayan-doz-kontrolu'' adlı yalnızca bir görev olmalı; bulunan %s', v_sayi);

  select * into v_job from cron.job where jobname = 'onaylanmayan-doz-kontrolu';
  assert v_job.schedule = '*/15 * * * *',
    format('1b: görev 15 dakikada bir çalışmalı; zamanlama %s', v_job.schedule);
  assert v_job.command = 'select public.record_unconfirmed_dose_alerts()',
    format('1b: görev kontrol fonksiyonunu çağırmalı; komut %s', v_job.command);
  assert v_job.active, '1b: görev etkin olmalı';

  -- Görev, kaydedildiği kullanıcının yetkisiyle çalışır; o kullanıcı fonksiyonu çağırabilmeli
  assert has_function_privilege(v_job.username,
           'public.record_unconfirmed_dose_alerts(interval, timestamptz)', 'execute'),
    format('1c: görevin kullanıcısı (%s) kontrol fonksiyonunu çağırabilmeli', v_job.username);

  -- Görevin komutu geçerli SQL olmalı (rollback'le geri alınır)
  execute v_job.command;
end $$;

-- ---------------------------------------------------------------------------
-- 2) Kurulum (postgres olarak)
-- ---------------------------------------------------------------------------
-- P: hasta · Q: başka hasta
-- Y1, Y2, R: P'nin aktif yakınları (R'nin izni sonra geri alınacak, Y2'nin bağlantısı silinecek)
-- N: P'nin bekleyen (pending) yakını · Z: yalnız Q'nun aktif yakını · X: bağlantısız kullanıcı
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000072001', 'test-72-hasta-p@example.invalid'),
  ('00000000-0000-4000-8000-000000072002', 'test-72-hasta-q@example.invalid'),
  ('00000000-0000-4000-8000-000000072011', 'test-72-yakin-y1@example.invalid'),
  ('00000000-0000-4000-8000-000000072012', 'test-72-yakin-y2@example.invalid'),
  ('00000000-0000-4000-8000-000000072013', 'test-72-yakin-r@example.invalid'),
  ('00000000-0000-4000-8000-000000072014', 'test-72-yakin-n@example.invalid'),
  ('00000000-0000-4000-8000-000000072021', 'test-72-yakin-z@example.invalid'),
  ('00000000-0000-4000-8000-000000072099', 'test-72-ilgisiz-x@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #72' from auth.users where email like 'test-72-%@example.invalid'
on conflict (id) do update set display_name = excluded.display_name;

insert into public.caregiver_links (patient_id, caregiver_id, status) values
  ('00000000-0000-4000-8000-000000072001', '00000000-0000-4000-8000-000000072011', 'active'),
  ('00000000-0000-4000-8000-000000072001', '00000000-0000-4000-8000-000000072012', 'active'),
  ('00000000-0000-4000-8000-000000072001', '00000000-0000-4000-8000-000000072013', 'active'),
  ('00000000-0000-4000-8000-000000072001', '00000000-0000-4000-8000-000000072014', 'pending'),
  ('00000000-0000-4000-8000-000000072002', '00000000-0000-4000-8000-000000072021', 'active');

insert into public.products (gtin, display_name, is_demo, data_source) values
  ('99983000000017', 'TEST72 İlaç (kurgusal)', true, 'test #72');

-- P ve Q'nun 09:00 ilacı, 8 Aralık'tan beri listede; 10 Aralık için onay yok
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time, active, created_at)
values
  ('00000000-0000-4000-8000-000000072001', '99983000000017', 'TEST sabah', time '09:00', true, timestamptz '2026-12-08 08:00+03'),
  ('00000000-0000-4000-8000-000000072002', '99983000000017', 'TEST sabah', time '09:00', true, timestamptz '2026-12-08 08:00+03');

-- Olayları kontrol fonksiyonu yazar: P için Y1, Y2, R'ye; Q için Z'ye
do $$ begin
  perform public.record_unconfirmed_dose_alerts(interval '60 minutes', timestamptz '2026-12-10 10:00+03');
  assert (select count(*) from public.alerts where patient_id = '00000000-0000-4000-8000-000000072001') = 3,
    '2: P için üç aktif yakına birer olay yazılmalı';
  assert (select count(*) from public.alerts where patient_id = '00000000-0000-4000-8000-000000072002') = 1,
    '2: Q için aktif yakını Z''ye bir olay yazılmalı';
end $$;

-- Politikanın yazandan bağımsız çalıştığını görmek için elle (sunucu adına) eklenen satırlar:
-- P'nin olayı bekleyen yakın N'ye, Q'nun yakını Z'ye ve bağlantısız X'e yazılmış olsa bile
insert into public.alerts (patient_id, caregiver_id, kind, safe_message, event_key) values
  ('00000000-0000-4000-8000-000000072001', '00000000-0000-4000-8000-000000072014',
   'unconfirmed_dose', 'DEMO · TEST #72 elle eklenen olay', 'test72:n'),
  ('00000000-0000-4000-8000-000000072001', '00000000-0000-4000-8000-000000072021',
   'unconfirmed_dose', 'DEMO · TEST #72 elle eklenen olay', 'test72:z'),
  ('00000000-0000-4000-8000-000000072001', '00000000-0000-4000-8000-000000072099',
   'unconfirmed_dose', 'DEMO · TEST #72 elle eklenen olay', 'test72:x');

-- Yardımcı: verilen kullanıcı olarak alerts'te kaç satır görünüyor (RLS)
create function pg_temp.gorunen(p_kim text) returns bigint language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    case when p_kim is null then ''
         else json_build_object('sub', p_kim, 'role', 'authenticated')::text end, true);
  return (select count(*) from public.alerts);
end $$;

-- ---------------------------------------------------------------------------
-- 3) Okuma: yalnız hasta ve izinli (aktif) yakın
-- ---------------------------------------------------------------------------
set local role authenticated;

do $$ declare v bigint; begin
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072001');
  assert v = 6, format('3a: hasta P kendi 6 olay satırının hepsini görmeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072002');
  assert v = 1, format('3b: hasta Q yalnız kendi olayını görmeli, P''ninkini görmemeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072011');
  assert v = 1, format('3c: aktif yakın Y1 yalnız kendine yazılan olayı görmeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072012');
  assert v = 1, format('3c: aktif yakın Y2 yalnız kendine yazılan olayı görmeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072013');
  assert v = 1, format('3c: izni henüz geri alınmamış R kendi olayını görmeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072014');
  assert v = 0, format('3d: bekleyen (pending) yakın, adına satır olsa bile olay görmemeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072021');
  assert v = 1, format('3e: Q''nun yakını Z yalnız Q''nun olayını görmeli, P''nin olayını görmemeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072099');
  assert v = 0, format('3f: bağlantısız kullanıcı olay görmemeli; gelen %s', v);
  v := pg_temp.gorunen(null);
  assert v = 0, format('3g: oturum kimliği olmayan istek olay görmemeli; gelen %s', v);
end $$;

reset role;

-- ---------------------------------------------------------------------------
-- 4) İzin geri alınınca eski olaylar da görünmez
-- ---------------------------------------------------------------------------
-- R'nin izni geri alınır (revoked); Y2'nin bağlantı satırı tamamen silinir.
update public.caregiver_links set status = 'revoked'
where patient_id = '00000000-0000-4000-8000-000000072001'
  and caregiver_id = '00000000-0000-4000-8000-000000072013';
delete from public.caregiver_links
where patient_id = '00000000-0000-4000-8000-000000072001'
  and caregiver_id = '00000000-0000-4000-8000-000000072012';

-- Ertesi günün kontrolü: geri alınmış izne yeni olay yazılmaz
do $$ begin
  perform public.record_unconfirmed_dose_alerts(interval '60 minutes', timestamptz '2026-12-11 10:00+03');
  assert (select count(*) from public.alerts
          where caregiver_id = '00000000-0000-4000-8000-000000072013') = 1,
    '4a: izni geri alınan R''ye yeni olay yazılmamalı (eski satır silinmez, yalnız görünmez)';
  assert (select count(*) from public.alerts
          where caregiver_id = '00000000-0000-4000-8000-000000072011') = 2,
    '4a: aktif yakın Y1''e ertesi günün olayı yazılmalı';
end $$;

set local role authenticated;

do $$ declare v bigint; begin
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072013');
  assert v = 0, format('4b: izni geri alınan yakın eski olayları da görmemeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072012');
  assert v = 0, format('4c: bağlantısı silinen yakın eski olayları görmemeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072011');
  assert v = 2, format('4d: izni süren yakın Y1 iki günün olayını görmeye devam etmeli; gelen %s', v);
  v := pg_temp.gorunen('00000000-0000-4000-8000-000000072001');
  assert v = 7, format('4e: hasta kendi olaylarının hepsini görmeye devam etmeli; gelen %s', v);
end $$;

reset role;

-- ---------------------------------------------------------------------------
-- 5) Yetkiler: anon hiçbir şey, authenticated yalnız select
-- ---------------------------------------------------------------------------
do $$ declare
  v_yetki text;
begin
  foreach v_yetki in array array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'] loop
    assert not has_table_privilege('anon', 'public.alerts', v_yetki),
      format('5a: anon alerts üzerinde %s yetkisine sahip olmamalı', v_yetki);
  end loop;
  foreach v_yetki in array array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'] loop
    assert not has_table_privilege('authenticated', 'public.alerts', v_yetki),
      format('5b: authenticated alerts üzerinde %s yetkisine sahip olmamalı', v_yetki);
  end loop;
  assert has_table_privilege('authenticated', 'public.alerts', 'SELECT'),
    '5b: authenticated alerts''i (RLS ile) okuyabilmeli';
  assert (select relrowsecurity from pg_class where oid = 'public.alerts'::regclass),
    '5c: alerts üzerinde RLS açık olmalı';
end $$;

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$ begin
  begin
    perform count(*) from public.alerts;
    raise exception '5a: anon alerts''i okuyabilmemeli';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

set local role authenticated;
do $$ begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-000000072001', 'role', 'authenticated')::text, true);
  begin
    update public.alerts set safe_message = 'değiştirildi'
    where patient_id = '00000000-0000-4000-8000-000000072001';
    raise exception '5d: hasta olay metnini değiştirebilmemeli';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.alerts where patient_id = '00000000-0000-4000-8000-000000072001';
    raise exception '5d: hasta olay silebilmemeli';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- ---------------------------------------------------------------------------
-- 6) İstemci cron şemasına ve kontrol fonksiyonuna erişemez
-- ---------------------------------------------------------------------------
do $$ begin
  assert not has_schema_privilege('anon', 'cron', 'usage')
     and not has_schema_privilege('authenticated', 'cron', 'usage'),
    '6a: anon ve authenticated cron şemasını kullanamamalı';
  assert not has_function_privilege('anon',
           'public.record_unconfirmed_dose_alerts(interval, timestamptz)', 'execute')
     and not has_function_privilege('authenticated',
           'public.record_unconfirmed_dose_alerts(interval, timestamptz)', 'execute'),
    '6b: anon ve authenticated kontrol fonksiyonunu çağıramamalı';
end $$;

set local role authenticated;
do $$ begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-000000072001', 'role', 'authenticated')::text, true);
  begin
    perform count(*) from cron.job;
    raise exception '6c: istemci cron.job tablosunu okuyabilmemeli';
  exception when insufficient_privilege then null;
  end;
  begin
    perform cron.schedule('test72-sahte', '* * * * *', 'select 1');
    raise exception '6c: istemci görev zamanlayabilmemeli';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.record_unconfirmed_dose_alerts();
    raise exception '6b: istemci kontrol fonksiyonunu çağırabilmemeli';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

do $$ begin
  raise notice 'DOZ KONTROLÜ ZAMANLAMA VE ERİŞİM SENARYOLARI GEÇTİ';
end $$;

rollback;

select 'DOZ KONTROLÜ ZAMANLAMA VE ERİŞİM SENARYOLARI GEÇTİ' as sonuc;
