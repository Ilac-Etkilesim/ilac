-- =============================================================================
-- confirm_dose() VE İLAÇ EKLEME/PASİF YAPMA YETKİ SENARYOLARI (Issue #64)
-- =============================================================================
-- * Yalnızca GELİŞTİRME Supabase projesinde, SQL Editor'de (postgres rolüyle)
--   001, 002 ve 006 migration'ları uygulandıktan SONRA çalıştırılır.
--   003 ve 004 uygulanmış olsa da olmasa da çalışır (ikisine de bağımlı değil).
-- * Diğer test dosyalarından bağımsızdır; ayrı ayrı çalıştırılabilir.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir:
--   veritabanında hiçbir test kullanıcısı / veri KALMAZ.
-- * Bir kontrol başarısız olursa betik o noktada hata mesajıyla durur.
--   Sonda "CONFIRM_DOSE SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- * Tüm adlar/UUID'ler/GTIN'ler kurgusaldır (TEST/DEMO); gerçek hasta verisi yoktur.
-- * Not: aynı anda gelen iki isteği (yarış durumu) tek oturumdan test etmek
--   mümkün değil; idempotentlik tek ifadelik "on conflict" ile sağlanıyor ve
--   burada sıralı çift gönderim test ediliyor.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak, RLS'e takılmadan)
-- ---------------------------------------------------------------------------
-- A = hasta, B = başka hasta, Y = A'nın aktif yakını
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000064a1', 'test-doz-hasta-a@example.invalid'),
  ('00000000-0000-4000-8000-0000000064b1', 'test-doz-hasta-b@example.invalid'),
  ('00000000-0000-4000-8000-0000000064c1', 'test-doz-yakin@example.invalid');

insert into public.profiles (id, display_name) values
  ('00000000-0000-4000-8000-0000000064a1', 'TEST Doz Hasta A'),
  ('00000000-0000-4000-8000-0000000064b1', 'TEST Doz Hasta B'),
  ('00000000-0000-4000-8000-0000000064c1', 'TEST Doz Yakın')
-- 003_profile_on_signup.sql uygulanmışsa auth.users insert'i profiles satırını
-- trigger ile zaten açıyor; uygulanmamışsa satırı burada açıyoruz. İki durumda
-- da çalışsın diye çakışmada yalnızca adı sabitliyoruz (rls_scenarios.sql ile aynı).
on conflict (id) do update set display_name = excluded.display_name;

insert into public.caregiver_links (patient_id, caregiver_id, status) values
  ('00000000-0000-4000-8000-0000000064a1', '00000000-0000-4000-8000-0000000064c1', 'active');

insert into public.products (gtin, display_name, is_demo, data_source) values
  ('99980000006409', 'TEST DEMO Doz ürünü 1', true, 'TEST'),
  ('99980000006416', 'TEST DEMO Doz ürünü 2', true, 'TEST');

-- A: m1 aktif, m2 pasif, m3 aktif (bugün 'skipped' kaydı var); B: m4 aktif
insert into public.patient_medications (id, patient_id, product_gtin, dose_label, scheduled_time, active) values
  ('c0000000-0000-4000-8000-000000006401', '00000000-0000-4000-8000-0000000064a1', '99980000006409', '1 tablet', '08:00', true),
  ('c0000000-0000-4000-8000-000000006402', '00000000-0000-4000-8000-0000000064a1', '99980000006416', '1 tablet', '12:00', false),
  ('c0000000-0000-4000-8000-000000006403', '00000000-0000-4000-8000-0000000064a1', '99980000006416', '1 tablet', '20:00', true),
  ('c0000000-0000-4000-8000-000000006404', '00000000-0000-4000-8000-0000000064b1', '99980000006409', '1 tablet', '09:00', true);

insert into public.dose_events (id, patient_id, patient_medication_id, scheduled_date, status) values
  ('d0000000-0000-4000-8000-000000006403', '00000000-0000-4000-8000-0000000064a1',
   'c0000000-0000-4000-8000-000000006403', (now() at time zone 'Europe/Istanbul')::date, 'skipped');

-- ---------------------------------------------------------------------------
-- 1) Yapı: tek sürüm, imza, security invoker, search_path sabit, yetkiler
-- ---------------------------------------------------------------------------
do $$ begin
  assert (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'confirm_dose') = 1,
    '1a: confirm_dose tek bir sürüm olmalı';
  assert (select pg_get_function_identity_arguments(p.oid) from pg_proc p
          join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'confirm_dose')
         = 'p_patient_medication_id uuid, p_scheduled_date date',
    '1b: confirm_dose imzası (p_patient_medication_id uuid, p_scheduled_date date) olmalı';
  assert (select not p.prosecdef and exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')
          from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'confirm_dose'),
    '1c: confirm_dose security invoker olmalı ve search_path sabit olmalı';
  assert has_function_privilege('authenticated', 'public.confirm_dose(uuid, date)', 'EXECUTE'),
    '1d: authenticated confirm_dose çalıştırabilmeli';
  assert not has_function_privilege('anon', 'public.confirm_dose(uuid, date)', 'EXECUTE'),
    '1e: anon confirm_dose çalıştıramamalı';

  -- patient_medications: ekleme yalnızca izinli sütunlarda, silme yok
  assert has_column_privilege('authenticated', 'public.patient_medications', 'product_gtin', 'INSERT'),
    '1f: authenticated product_gtin ile ilaç ekleyebilmeli';
  assert not has_column_privilege('authenticated', 'public.patient_medications', 'created_at', 'INSERT'),
    '1g: created_at client tarafından yazılamamalı';
  assert not has_column_privilege('authenticated', 'public.patient_medications', 'id', 'INSERT'),
    '1h: id client tarafından seçilememeli';
  assert not has_table_privilege('authenticated', 'public.patient_medications', 'DELETE'),
    '1i: patient_medications sert silinememeli';
  assert not has_table_privilege('anon', 'public.patient_medications', 'INSERT'),
    '1j: anon ilaç ekleyememeli';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Hasta A — kendi dozunu onaylar; başkasının / pasif / geçmiş dozu onaylayamaz
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000064a1","role":"authenticated"}', true);

do $$ declare r jsonb; r2 jsonb; begin
  -- 2a) kendi aktif ilacı, tarih verilmeden (bugün)
  r := public.confirm_dose('c0000000-0000-4000-8000-000000006401');
  assert r->>'result' = 'kaydedildi' and r->>'dose_status' = 'taken',
    format('2a: ilk onay kaydedildi/taken olmalı; gelen %s', r);
  assert (r->>'scheduled_date')::date = (now() at time zone 'Europe/Istanbul')::date,
    format('2a: tarih verilmezse bugün (Türkiye saati) olmalı; gelen %s', r);
  assert r->>'patient_medication_id' = 'c0000000-0000-4000-8000-000000006401'
         and r->>'dose_event_id' is not null and r->>'confirmed_at' is not null,
    format('2a: dönüşte kimlikler ve confirmed_at olmalı; gelen %s', r);

  -- 2b) aynı doz ikinci kez (bu sefer tarih açıkça) -> tek satır, aynı kayıt
  r2 := public.confirm_dose('c0000000-0000-4000-8000-000000006401',
                            (now() at time zone 'Europe/Istanbul')::date);
  assert r2->>'result' = 'zaten_kayitli',
    format('2b: ikinci onay zaten_kayitli olmalı; gelen %s', r2);
  assert r2->>'dose_event_id' = r->>'dose_event_id'
         and r2->>'confirmed_at' = r->>'confirmed_at'
         and r2->>'updated_at' is null,
    format('2b: ikinci onay aynı satırı değiştirmeden dönmeli; gelen %s', r2);
  -- üçüncü kez de aynı
  r2 := public.confirm_dose('c0000000-0000-4000-8000-000000006401');
  assert r2->>'result' = 'zaten_kayitli' and r2->>'dose_event_id' = r->>'dose_event_id',
    format('2b: üçüncü onay da zaten_kayitli olmalı; gelen %s', r2);
  assert (select count(*) from public.dose_events
          where patient_medication_id = 'c0000000-0000-4000-8000-000000006401') = 1,
    '2b: çift onay sonrası tam olarak 1 satır olmalı';

  -- 2c) bugün 'skipped' işaretlenmiş doz onaylanırsa aynı satır 'taken' olur
  r := public.confirm_dose('c0000000-0000-4000-8000-000000006403');
  assert r->>'result' = 'guncellendi' and r->>'dose_status' = 'taken'
         and r->>'dose_event_id' = 'd0000000-0000-4000-8000-000000006403'
         and r->>'updated_at' is not null,
    format('2c: skipped -> taken güncellendi olmalı, updated_at dolu; gelen %s', r);
  assert (select count(*) from public.dose_events
          where patient_medication_id = 'c0000000-0000-4000-8000-000000006403') = 1,
    '2c: skipped -> taken sonrası yine 1 satır olmalı';
end $$;

-- Hata durumları: her biri hem SQLSTATE hem mesaj anahtarıyla kontrol edilir.
do $$ declare v_state text; v_msg text; begin
  -- 2d) başka hastanın (B) ilacı
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-000000006404');
    raise exception '2d BAŞARISIZ: başka hastanın ilacına doz yazılabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '42501' and v_msg = 'ilac_bulunamadi',
      format('2d: 42501/ilac_bulunamadi beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 2e) var olmayan ilaç kaydı -> aynı hata (varlık bilgisi sızmaz)
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-0000000064ff');
    raise exception '2e BAŞARISIZ: olmayan ilaç için doz yazılabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '42501' and v_msg = 'ilac_bulunamadi',
      format('2e: 42501/ilac_bulunamadi beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 2f) kendi ama pasif ilacı
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-000000006402');
    raise exception '2f BAŞARISIZ: pasif ilaca doz yazılabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = 'P0001' and v_msg = 'ilac_pasif',
      format('2f: P0001/ilac_pasif beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 2g) dün ve yarın -> yalnızca bugün onaylanabilir
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-000000006401',
                                (now() at time zone 'Europe/Istanbul')::date - 1);
    raise exception '2g BAŞARISIZ: dünün dozu sonradan onaylanabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = 'P0001' and v_msg = 'tarih_bugun_degil',
      format('2g: P0001/tarih_bugun_degil beklendi (dün); gelen %s/%s', v_state, v_msg);
  end;
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-000000006401',
                                (now() at time zone 'Europe/Istanbul')::date + 1);
    raise exception '2g BAŞARISIZ: yarının dozu önceden onaylanabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = 'P0001' and v_msg = 'tarih_bugun_degil',
      format('2g: P0001/tarih_bugun_degil beklendi (yarın); gelen %s/%s', v_state, v_msg);
  end;

  -- 2h) ilaç kimliği boş
  begin
    perform public.confirm_dose(null);
    raise exception '2h BAŞARISIZ: boş ilaç kimliği kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22004' and v_msg = 'ilac_id_bos',
      format('2h: 22004/ilac_id_bos beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- Hatalı çağrıların hiçbiri satır bırakmadı
  assert (select count(*) from public.dose_events
          where patient_medication_id = 'c0000000-0000-4000-8000-000000006402') = 0,
    '2f: pasif ilaç için satır oluşmamalı';
  assert (select count(*) from public.dose_events
          where patient_medication_id = 'c0000000-0000-4000-8000-000000006401') = 1,
    '2g: dün/yarın denemeleri yeni satır açmamalı';
end $$;

-- 2i–2p) patient_medications: kendi ilacını ekler / pasif yapar, başkasınınkini değil
insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
values ('00000000-0000-4000-8000-0000000064a1', '99980000006409', '1 tablet (akşam)', '21:00');

do $$ declare v_state text; n int; begin
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000064a1') = 4,
    '2i: hasta A kendi ilacını ekleyebilmeli (3 + 1 = 4)';
  assert (select active from public.patient_medications
          where dose_label = '1 tablet (akşam)') = true,
    '2i: yeni eklenen ilaç varsayılan olarak aktif olmalı';
  assert (select created_at from public.patient_medications
          where dose_label = '1 tablet (akşam)') >= now() - interval '1 minute',
    '2i: created_at sunucu tarafından atanmalı';

  -- 2j) başka hasta adına ilaç ekleme
  begin
    insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
    values ('00000000-0000-4000-8000-0000000064b1', '99980000006409', '1 tablet', '10:00');
    raise exception '2j BAŞARISIZ: başka hasta adına ilaç eklenebildi';
  exception when insufficient_privilege then null;
  end;

  -- 2k) created_at geriye tarihlenemez, id seçilemez
  begin
    insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time, created_at)
    values ('00000000-0000-4000-8000-0000000064a1', '99980000006409', '1 tablet', '10:00', now() - interval '30 days');
    raise exception '2k BAŞARISIZ: created_at client tarafından yazılabildi';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.patient_medications (id, patient_id, product_gtin, dose_label, scheduled_time)
    values ('c0000000-0000-4000-8000-0000000064ee', '00000000-0000-4000-8000-0000000064a1', '99980000006409', '1 tablet', '10:00');
    raise exception '2k BAŞARISIZ: id client tarafından seçilebildi';
  exception when insufficient_privilege then null;
  end;

  -- 2l) kendi ilacını pasif yapma
  update public.patient_medications set active = false
  where dose_label = '1 tablet (akşam)';
  get diagnostics n = row_count;
  assert n = 1, '2l: hasta A kendi ilacını pasif yapabilmeli';
  assert (select active from public.patient_medications
          where dose_label = '1 tablet (akşam)') = false,
    '2l: pasif yapılan ilaç active=false olmalı';

  -- 2m) başka hastanın ilacını pasif yapma -> RLS satırı gizler, 0 satır
  update public.patient_medications set active = false
  where id = 'c0000000-0000-4000-8000-000000006404';
  get diagnostics n = row_count;
  assert n = 0, '2m: hasta A, hasta B''nin ilacını pasif yapamamalı';

  -- 2n) sert silme yok
  begin
    delete from public.patient_medications where dose_label = '1 tablet (akşam)';
    raise exception '2n BAŞARISIZ: ilaç kaydı silinebildi';
  exception when insufficient_privilege then null;
  end;

  -- 2p) kendi ilacını başka hastaya devretme (patient_id sütunu güncellenemez)
  begin
    update public.patient_medications set patient_id = '00000000-0000-4000-8000-0000000064b1'
    where id = 'c0000000-0000-4000-8000-000000006401';
    raise exception '2p BAŞARISIZ: patient_id güncellenebildi';
  exception when insufficient_privilege then null;
  end;
end $$;

-- ---------------------------------------------------------------------------
-- 3) postgres olarak ara kontrol: B adına hiçbir şey yazılmadı
-- ---------------------------------------------------------------------------
reset role;
do $$ begin
  assert (select count(*) from public.dose_events
          where patient_id = '00000000-0000-4000-8000-0000000064b1') = 0,
    '3a: hasta B için hiç doz kaydı oluşmamalı';
  assert (select active from public.patient_medications
          where id = 'c0000000-0000-4000-8000-000000006404') = true,
    '3b: hasta B''nin ilacı hâlâ aktif olmalı';
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000064b1') = 1,
    '3c: hasta B adına yeni ilaç eklenmemiş olmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 4) Aktif yakın Y — okuma yetkisi değişmedi (regresyon), yazamaz
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000064c1","role":"authenticated"}', true);

do $$ declare v_state text; v_msg text; n int; begin
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000064a1') = 4,
    '4a: aktif yakın, hasta A''nın 4 ilacını (pasifler dahil) görmeli';
  assert (select count(*) from public.dose_events
          where patient_id = '00000000-0000-4000-8000-0000000064a1') = 2,
    '4b: aktif yakın, hasta A''nın 2 doz onayını görmeli';
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000064b1') = 0,
    '4c: yakın, bağlı olmadığı hasta B''nin ilaçlarını görmemeli';

  -- 4d) hastanın ilacını görebilse de onun adına doz onaylayamaz
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-000000006401');
    raise exception '4d BAŞARISIZ: yakın hasta adına doz onaylayabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '42501' and v_msg = 'ilac_bulunamadi',
      format('4d: 42501/ilac_bulunamadi beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 4e) doğrudan insert ile de yazamaz (m2'nin bugünü boş, çakışma yok)
  begin
    insert into public.dose_events (patient_id, patient_medication_id, scheduled_date, status)
    values ('00000000-0000-4000-8000-0000000064a1', 'c0000000-0000-4000-8000-000000006402',
            (now() at time zone 'Europe/Istanbul')::date, 'taken');
    raise exception '4e BAŞARISIZ: yakın dose_events''e yazabildi';
  exception when insufficient_privilege then null;
  end;

  -- 4f) hasta adına ilaç ekleyemez
  begin
    insert into public.patient_medications (patient_id, product_gtin, dose_label, scheduled_time)
    values ('00000000-0000-4000-8000-0000000064a1', '99980000006409', '1 tablet', '10:00');
    raise exception '4f BAŞARISIZ: yakın hasta adına ilaç ekleyebildi';
  exception when insufficient_privilege then null;
  end;

  -- 4g) hastanın ilacını pasif yapamaz
  update public.patient_medications set active = false
  where id = 'c0000000-0000-4000-8000-000000006401';
  get diagnostics n = row_count;
  assert n = 0, '4g: yakın hastanın ilacını pasif yapamamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 5) Hasta B — kendi dozunu onaylayabilir, A'nınkini göremez
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000064b1","role":"authenticated"}', true);
do $$ declare r jsonb; begin
  assert (select count(*) from public.dose_events) = 0,
    '5a: hasta B, hasta A''nın doz onaylarını görmemeli';
  r := public.confirm_dose('c0000000-0000-4000-8000-000000006404');
  assert r->>'result' = 'kaydedildi', format('5b: hasta B kendi dozunu onaylayabilmeli; gelen %s', r);
end $$;

-- ---------------------------------------------------------------------------
-- 6) Oturumsuz authenticated ve anon
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
do $$ declare v_state text; v_msg text; begin
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-000000006401');
    raise exception '6a BAŞARISIZ: kimliksiz çağrı kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '28000' and v_msg = 'oturum_yok',
      format('6a: 28000/oturum_yok beklendi; gelen %s/%s', v_state, v_msg);
  end;
end $$;

reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$ begin
  begin
    perform public.confirm_dose('c0000000-0000-4000-8000-000000006401');
    raise exception '6b BAŞARISIZ: anon confirm_dose çağırabildi';
  exception when insufficient_privilege then null;
  end;
end $$;

-- ---------------------------------------------------------------------------
-- 7) Son durum (postgres): her doz için en fazla bir satır
-- ---------------------------------------------------------------------------
reset role;
do $$ begin
  assert (select count(*) from public.dose_events
          where patient_id in ('00000000-0000-4000-8000-0000000064a1',
                               '00000000-0000-4000-8000-0000000064b1')) = 3,
    '7a: toplam 3 doz satırı olmalı (A: m1, m3; B: m4)';
  assert not exists (
    select 1 from public.dose_events
    group by patient_medication_id, scheduled_date having count(*) > 1),
    '7b: aynı (ilaç, gün) için birden fazla satır olmamalı';
end $$;

select 'CONFIRM_DOSE SENARYOLARI GEÇTİ' as sonuc;

rollback;
