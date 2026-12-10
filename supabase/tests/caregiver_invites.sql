-- =============================================================================
-- YAKIN DAVETİ VE BAĞLANTI İPTALİ SENARYOLARI (Issue #99)
-- =============================================================================
-- * Yalnızca GELİŞTİRME Supabase projesinde, SQL Editor'de (postgres rolüyle)
--   001, 002 ve 011 migration'ları uygulandıktan SONRA çalıştırılır (002, test
--   ürününün etken maddesiz eklenebilmesi için). Diğer migration'lar uygulanmış
--   olsa da olmasa da çalışır.
-- * Diğer test dosyalarından bağımsızdır; ayrı ayrı çalıştırılabilir.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir:
--   veritabanında hiçbir test kullanıcısı / veri KALMAZ.
-- * Bir kontrol başarısız olursa betik o noktada hata mesajıyla durur.
--   Sonda "YAKIN DAVETİ SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- * Tüm adlar/UUID'ler/GTIN'ler kurgusaldır (TEST/DEMO); gerçek hasta verisi yoktur.
-- * Transaction içinde now() sabit olduğu için "süresi dolmuş kod", satırın
--   tarihleri postgres olarak geriye çekilerek oluşturulur.
-- * Not: aynı kodla aynı anda gelen iki kabul isteği (yarış) tek oturumdan test
--   edilemiyor; tek kullanım tek ifadelik update ile sağlanıyor (bkz. docs/32).
-- * Üretilen kodlar test boyunca set_config('test.kod_N', ...) ile saklanır.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak, RLS'e takılmadan)
-- ---------------------------------------------------------------------------
-- A = hasta, B = başka hasta, Y = A'nın yakını olacak kişi, Z = başka bir kullanıcı
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000099a1', 'test-davet-hasta-a@example.invalid'),
  ('00000000-0000-4000-8000-0000000099b1', 'test-davet-hasta-b@example.invalid'),
  ('00000000-0000-4000-8000-0000000099c1', 'test-davet-yakin-y@example.invalid'),
  ('00000000-0000-4000-8000-0000000099d1', 'test-davet-kisi-z@example.invalid');

insert into public.profiles (id, display_name) values
  ('00000000-0000-4000-8000-0000000099a1', 'TEST Davet Hasta A'),
  ('00000000-0000-4000-8000-0000000099b1', 'TEST Davet Hasta B'),
  ('00000000-0000-4000-8000-0000000099c1', 'TEST Davet Yakın Y'),
  ('00000000-0000-4000-8000-0000000099d1', 'TEST Davet Kişi Z')
-- 003 uygulanmışsa profiles satırı trigger ile zaten açılıyor (rls_scenarios.sql ile aynı).
on conflict (id) do update set display_name = excluded.display_name;

insert into public.products (gtin, display_name, is_demo, data_source) values
  ('99980000009908', 'TEST DEMO Davet ürünü', true, 'TEST');

insert into public.patient_medications (id, patient_id, product_gtin, dose_label, scheduled_time, active) values
  ('c0000000-0000-4000-8000-000000009901', '00000000-0000-4000-8000-0000000099a1', '99980000009908', '1 tablet', '08:00', true),
  ('c0000000-0000-4000-8000-000000009902', '00000000-0000-4000-8000-0000000099b1', '99980000009908', '1 tablet', '09:00', true);

insert into public.dose_events (patient_id, patient_medication_id, scheduled_date, status) values
  ('00000000-0000-4000-8000-0000000099a1', 'c0000000-0000-4000-8000-000000009901',
   (now() at time zone 'Europe/Istanbul')::date, 'taken');

-- Y için A'ya ait bir uyarı satırı (bağlantı yokken / iptalde görünmemeli)
insert into public.alerts (patient_id, caregiver_id, kind, safe_message) values
  ('00000000-0000-4000-8000-0000000099a1', '00000000-0000-4000-8000-0000000099c1',
   'unconfirmed_dose', 'TEST DEMO uyarı');

-- B ile Y arasında eski usul 'pending' bağlantı (davetle etkinleşmeli)
insert into public.caregiver_links (patient_id, caregiver_id, status) values
  ('00000000-0000-4000-8000-0000000099b1', '00000000-0000-4000-8000-0000000099c1', 'pending');

-- ---------------------------------------------------------------------------
-- 1) Yapı: imzalar, security definer + sabit search_path, yetkiler, RLS
-- ---------------------------------------------------------------------------
do $$
declare
  f record;
begin
  for f in select * from (values
      ('create_caregiver_invite', '', 'public.create_caregiver_invite()'),
      ('accept_caregiver_invite', 'p_code text', 'public.accept_caregiver_invite(text)'),
      ('revoke_caregiver_link', 'p_link_id uuid', 'public.revoke_caregiver_link(uuid)')
    ) as t(ad, imza, tam)
  loop
    assert (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname = f.ad) = 1,
      format('1a: %s tek bir sürüm olmalı', f.ad);
    assert (select pg_get_function_identity_arguments(p.oid) from pg_proc p
            join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname = f.ad) = f.imza,
      format('1b: %s imzası (%s) olmalı', f.ad, f.imza);
    assert (select p.prosecdef and exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname = f.ad),
      format('1c: %s security definer olmalı ve search_path sabit olmalı', f.ad);
    assert has_function_privilege('authenticated', f.tam, 'EXECUTE'),
      format('1d: authenticated %s çalıştırabilmeli', f.ad);
    assert not has_function_privilege('anon', f.tam, 'EXECUTE'),
      format('1e: anon %s çalıştıramamalı', f.ad);
  end loop;

  -- caregiver_invites: RLS açık, politika yok, istemciye hiçbir yetki yok
  assert (select relrowsecurity from pg_class where oid = 'public.caregiver_invites'::regclass),
    '1f: caregiver_invites üzerinde RLS açık olmalı';
  assert not exists (select 1 from pg_policies
                     where schemaname = 'public' and tablename = 'caregiver_invites'),
    '1g: caregiver_invites üzerinde istemci politikası olmamalı';
  assert not has_table_privilege('authenticated', 'public.caregiver_invites', 'SELECT')
     and not has_table_privilege('authenticated', 'public.caregiver_invites', 'INSERT')
     and not has_table_privilege('authenticated', 'public.caregiver_invites', 'UPDATE')
     and not has_table_privilege('authenticated', 'public.caregiver_invites', 'DELETE'),
    '1h: authenticated caregiver_invites tablosuna doğrudan erişememeli';
  assert not has_table_privilege('anon', 'public.caregiver_invites', 'SELECT'),
    '1i: anon caregiver_invites tablosunu okuyamamalı';
  -- Kodun düz hâli için sütun yok, yalnızca özet
  assert not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = 'caregiver_invites'
                       and column_name = 'code'),
    '1j: caregiver_invites kodun düz hâlini saklamamalı';

  -- caregiver_links: istemci hâlâ yalnızca okuyabilir (genişleme yok)
  assert has_table_privilege('authenticated', 'public.caregiver_links', 'SELECT'),
    '1k: authenticated caregiver_links okuyabilmeli';
  assert not has_table_privilege('authenticated', 'public.caregiver_links', 'INSERT')
     and not has_table_privilege('authenticated', 'public.caregiver_links', 'UPDATE')
     and not has_table_privilege('authenticated', 'public.caregiver_links', 'DELETE')
     and not has_any_column_privilege('authenticated', 'public.caregiver_links', 'UPDATE'),
    '1l: authenticated caregiver_links tablosuna doğrudan yazamamalı';

  -- can_view_patient yalnızca aktif bağlantıya izin veriyor (001'deki hâli)
  assert (select prosrc from pg_proc where oid = 'public.can_view_patient(uuid)'::regprocedure)
         like '%cl.status = ''active''%',
    '1m: can_view_patient yalnızca status = ''active'' bağlantıyı kabul etmeli';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Hasta A — davet kodu üretir, tabloyu doğrudan göremez, kendi kodunu kullanamaz
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099a1","role":"authenticated"}', true);

do $$ declare r jsonb; v_state text; v_msg text; begin
  r := public.create_caregiver_invite();
  assert r->>'code' ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{4}-[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{4}$',
    format('2a: kod XXXX-XXXX biçiminde, karışmayan karakterlerden olmalı; gelen %s', r);
  assert (r->>'expires_at')::timestamptz = now() + interval '24 hours'
         and (r->>'valid_hours')::int = 24,
    format('2a: kod 24 saat geçerli olmalı; gelen %s', r);
  assert r->>'invite_id' is not null and r->>'message' is not null,
    format('2a: dönüşte invite_id ve message olmalı; gelen %s', r);
  perform set_config('test.kod_1', r->>'code', true);

  -- 2b) tabloyu doğrudan okuyamaz
  begin
    perform 1 from public.caregiver_invites;
    raise exception '2b BAŞARISIZ: hasta caregiver_invites tablosunu doğrudan okuyabildi';
  exception when insufficient_privilege then null;
  end;

  -- 2c) doğrudan bağlantı açamaz (kendini bir yakına bağlamak gibi)
  begin
    insert into public.caregiver_links (patient_id, caregiver_id, status)
    values ('00000000-0000-4000-8000-0000000099a1', '00000000-0000-4000-8000-0000000099d1', 'active');
    raise exception '2c BAŞARISIZ: hasta caregiver_links''e doğrudan yazabildi';
  exception when insufficient_privilege then null;
  end;

  -- 2d) kendi kodunu kullanamaz (kod tüketilmez)
  begin
    perform public.accept_caregiver_invite(current_setting('test.kod_1'));
    raise exception '2d BAŞARISIZ: hasta kendi davet kodunu kullanabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = 'P0001' and v_msg = 'kendi_davet_kodun',
      format('2d: P0001/kendi_davet_kodun beklendi; gelen %s/%s', v_state, v_msg);
  end;
end $$;

-- ---------------------------------------------------------------------------
-- 3) postgres: yalnızca özet saklanıyor, kod tüketilmedi
-- ---------------------------------------------------------------------------
reset role;
do $$ declare v_kod text := replace(current_setting('test.kod_1'), '-', ''); begin
  assert (select count(*) from public.caregiver_invites
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 1,
    '3a: hasta A için tam olarak 1 davet satırı olmalı';
  assert (select code_hash from public.caregiver_invites
          where patient_id = '00000000-0000-4000-8000-0000000099a1')
         = encode(sha256(convert_to(v_kod, 'UTF8')), 'hex'),
    '3b: code_hash, kodun sha256 özeti olmalı';
  assert not exists (select 1 from public.caregiver_invites i
                     where position(v_kod in row_to_json(i)::text) > 0),
    '3c: kodun düz hâli hiçbir sütunda geçmemeli';
  assert (select used_at is null and used_by is null from public.caregiver_invites
          where patient_id = '00000000-0000-4000-8000-0000000099a1'),
    '3d: hastanın kendi kodunu deneme girişimi kodu tüketmemeli';
end $$;

-- ---------------------------------------------------------------------------
-- 4) Yakın Y — bağlanmadan önce göremez; kodu girer, bağlanır, görür
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099c1","role":"authenticated"}', true);

do $$ declare r jsonb; v_kod text; begin
  assert not public.can_view_patient('00000000-0000-4000-8000-0000000099a1'),
    '4a: bağlantıdan önce Y, hasta A''yı görememeli';
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 0,
    '4a: bağlantıdan önce Y, A''nın ilaçlarını görmemeli';
  assert (select count(*) from public.alerts
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 0,
    '4a: bağlantıdan önce Y, A''nın uyarısını görmemeli';

  -- Küçük harf, boşluk ve tiresiz yazım da kabul edilir
  v_kod := lower(replace(current_setting('test.kod_1'), '-', ' '));
  r := public.accept_caregiver_invite('  ' || v_kod || ' ');
  assert r->>'result' = 'baglandi' and r->>'status' = 'active',
    format('4b: kabul baglandi/active olmalı; gelen %s', r);
  assert r->>'patient_id' = '00000000-0000-4000-8000-0000000099a1'
         and r->>'patient_display_name' = 'TEST Davet Hasta A'
         and r->>'link_id' is not null and r->>'accepted_at' is not null,
    format('4b: dönüşte hasta kimliği, adı, link_id ve accepted_at olmalı; gelen %s', r);
  perform set_config('test.link_y', r->>'link_id', true);

  assert public.can_view_patient('00000000-0000-4000-8000-0000000099a1'),
    '4c: bağlantıdan sonra Y, hasta A''yı görebilmeli';
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 1,
    '4c: Y, A''nın ilacını görmeli';
  assert (select count(*) from public.dose_events
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 1,
    '4c: Y, A''nın doz onayını görmeli';
  assert (select count(*) from public.profiles
          where id = '00000000-0000-4000-8000-0000000099a1') = 1,
    '4c: Y, A''nın profilini görmeli';
  assert (select count(*) from public.alerts
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 1,
    '4c: Y, A''ya ait kendi uyarısını görmeli';
  -- Bağlantı yalnızca A için: B'nin verisi görünmez (B ile bağlantı hâlâ pending)
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000099b1') = 0,
    '4d: Y, bağlı olmadığı hasta B''nin ilacını görmemeli';
end $$;

-- ---------------------------------------------------------------------------
-- 5) Kişi Z — kullanılmış / olmayan / boş / bozuk kod reddedilir, aynı hata
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099d1","role":"authenticated"}', true);

do $$ declare v_state text; v_msg text; v_kod text; begin
  foreach v_kod in array array[
      current_setting('test.kod_1'),   -- kullanılmış
      'ZZZZ-ZZZZ',                      -- (büyük olasılıkla) hiç üretilmemiş
      'ab',                             -- biçimi bozuk
      'ABCD-EFGH-JKMN'                  -- fazla uzun
    ]
  loop
    begin
      perform public.accept_caregiver_invite(v_kod);
      raise exception '5a BAŞARISIZ: geçersiz kod kabul edildi: %', v_kod;
    exception when others then
      get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
      assert v_state = 'P0001' and v_msg = 'davet_kodu_gecersiz',
        format('5a: %s için P0001/davet_kodu_gecersiz beklendi; gelen %s/%s', v_kod, v_state, v_msg);
    end;
  end loop;

  foreach v_kod in array array['', '  - ']
  loop
    begin
      perform public.accept_caregiver_invite(v_kod);
      raise exception '5b BAŞARISIZ: boş kod kabul edildi';
    exception when others then
      get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
      assert v_state = '22004' and v_msg = 'davet_kodu_bos',
        format('5b: 22004/davet_kodu_bos beklendi; gelen %s/%s', v_state, v_msg);
    end;
  end loop;
  begin
    perform public.accept_caregiver_invite(null);
    raise exception '5b BAŞARISIZ: null kod kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22004' and v_msg = 'davet_kodu_bos',
      format('5b: null için 22004/davet_kodu_bos beklendi; gelen %s/%s', v_state, v_msg);
  end;

  assert not public.can_view_patient('00000000-0000-4000-8000-0000000099a1'),
    '5c: Z, reddedilen denemelerden sonra hasta A''yı görememeli';
  assert (select count(*) from public.caregiver_links) = 0,
    '5c: Z hiçbir bağlantı satırı görmemeli (başka bağlantıların varlığı sızmamalı)';
end $$;

-- ---------------------------------------------------------------------------
-- 6) Süresi dolmuş kod reddedilir
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099a1","role":"authenticated"}', true);
do $$ declare r jsonb; begin
  r := public.create_caregiver_invite();
  perform set_config('test.kod_2', r->>'code', true);
  perform set_config('test.davet_2', r->>'invite_id', true);
end $$;

reset role;
update public.caregiver_invites
   set created_at = now() - interval '25 hours',
       expires_at = now() - interval '1 hour'
 where id = current_setting('test.davet_2')::uuid;

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099d1","role":"authenticated"}', true);
do $$ declare v_state text; v_msg text; begin
  begin
    perform public.accept_caregiver_invite(current_setting('test.kod_2'));
    raise exception '6a BAŞARISIZ: süresi dolmuş kod kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = 'P0001' and v_msg = 'davet_kodu_gecersiz',
      format('6a: P0001/davet_kodu_gecersiz beklendi; gelen %s/%s', v_state, v_msg);
  end;
  assert not public.can_view_patient('00000000-0000-4000-8000-0000000099a1'),
    '6a: süresi dolmuş kodla bağlantı kurulmamalı';
end $$;

-- Süresi tam şimdi dolan kod da geçersiz (expires_at > now() koşulu)
reset role;
update public.caregiver_invites
   set created_at = now() - interval '24 hours',
       expires_at = now()
 where id = current_setting('test.davet_2')::uuid;
set local role authenticated;
do $$ declare v_state text; v_msg text; begin
  begin
    perform public.accept_caregiver_invite(current_setting('test.kod_2'));
    raise exception '6b BAŞARISIZ: süresi tam şimdi dolan kod kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = 'P0001' and v_msg = 'davet_kodu_gecersiz',
      format('6b: P0001/davet_kodu_gecersiz beklendi; gelen %s/%s', v_state, v_msg);
  end;
end $$;

-- ---------------------------------------------------------------------------
-- 7) Geçerli kod sınırı (3) ve zaten bağlı yakının kod kullanması
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099a1","role":"authenticated"}', true);
do $$ declare r jsonb; v_state text; v_msg text; i int; begin
  -- Şu an A'nın geçerli kodu yok (1. kullanıldı, 2.'nin süresi doldu)
  for i in 3..5 loop
    r := public.create_caregiver_invite();
    perform set_config('test.kod_' || i, r->>'code', true);
  end loop;
  assert current_setting('test.kod_3') <> current_setting('test.kod_4')
     and current_setting('test.kod_4') <> current_setting('test.kod_5'),
    '7a: her çağrı farklı bir kod üretmeli';

  begin
    perform public.create_caregiver_invite();
    raise exception '7b BAŞARISIZ: 4. geçerli kod oluşturulabildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = 'P0001' and v_msg = 'davet_siniri',
      format('7b: P0001/davet_siniri beklendi; gelen %s/%s', v_state, v_msg);
  end;
end $$;

-- Y zaten bağlıyken A'nın başka bir kodunu girer: zaten_bagli, kod tüketilir
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099c1","role":"authenticated"}', true);
do $$ declare r jsonb; begin
  r := public.accept_caregiver_invite(current_setting('test.kod_3'));
  assert r->>'result' = 'zaten_bagli' and r->>'status' = 'active'
         and r->>'link_id' = current_setting('test.link_y'),
    format('7c: zaten bağlı yakın için zaten_bagli ve aynı link_id beklendi; gelen %s', r);
end $$;

-- Z, A'nın bir kodunu kullanır: A'nın ikinci yakını olur
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099d1","role":"authenticated"}', true);
do $$ declare r jsonb; begin
  r := public.accept_caregiver_invite(current_setting('test.kod_4'));
  assert r->>'result' = 'baglandi', format('7d: Z bağlanabilmeli; gelen %s', r);
  perform set_config('test.link_z', r->>'link_id', true);
  -- Z yalnızca kendi bağlantı satırını görür, Y'ninkini değil
  assert (select count(*) from public.caregiver_links) = 1,
    '7d: Z yalnızca kendi bağlantı satırını görmeli';
end $$;

reset role;
do $$ begin
  assert (select count(*) from public.caregiver_invites
          where patient_id = '00000000-0000-4000-8000-0000000099a1' and used_at is not null) = 3,
    '7e: kod 1, 3 ve 4 kullanılmış olmalı (zaten bağlı yakının girdiği kod da tüketilir)';
  assert (select count(*) from public.caregiver_links
          where patient_id = '00000000-0000-4000-8000-0000000099a1'
            and caregiver_id = '00000000-0000-4000-8000-0000000099c1') = 1,
    '7e: aynı hasta–yakın çifti için tek satır olmalı';
  assert (select used_by from public.caregiver_invites
          where code_hash = encode(sha256(convert_to(replace(current_setting('test.kod_4'), '-', ''), 'UTF8')), 'hex'))
         = '00000000-0000-4000-8000-0000000099d1',
    '7e: used_by kodu kullanan kişi olmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 8) İptal: yalnızca hasta, yalnızca kendi bağlantısını
-- ---------------------------------------------------------------------------
set local role authenticated;

-- 8a) yakın Y kendi bağlantısını bu fonksiyonla iptal edemez, doğrudan da değiştiremez
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099c1","role":"authenticated"}', true);
do $$ declare v_state text; v_msg text; n int; begin
  begin
    perform public.revoke_caregiver_link(current_setting('test.link_y')::uuid);
    raise exception '8a BAŞARISIZ: yakın bağlantıyı hasta yerine iptal edebildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '42501' and v_msg = 'baglanti_bulunamadi',
      format('8a: 42501/baglanti_bulunamadi beklendi; gelen %s/%s', v_state, v_msg);
  end;
  begin
    update public.caregiver_links set status = 'revoked'
     where id = current_setting('test.link_y')::uuid;
    raise exception '8a BAŞARISIZ: yakın caregiver_links''i doğrudan güncelleyebildi';
  exception when insufficient_privilege then null;
  end;
end $$;

-- 8b) başka hasta B, A'nın bağlantısını iptal edemez; olmayan id ile aynı hata
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099b1","role":"authenticated"}', true);
do $$ declare v_state text; v_msg text; v_id uuid; begin
  foreach v_id in array array[current_setting('test.link_y')::uuid,
                              'e0000000-0000-4000-8000-0000000099ff'::uuid]
  loop
    begin
      perform public.revoke_caregiver_link(v_id);
      raise exception '8b BAŞARISIZ: başka hastanın / olmayan bağlantı iptal edildi';
    exception when others then
      get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
      assert v_state = '42501' and v_msg = 'baglanti_bulunamadi',
        format('8b: 42501/baglanti_bulunamadi beklendi; gelen %s/%s', v_state, v_msg);
    end;
  end loop;
end $$;

-- 8c) hasta A iptal eder; ikinci çağrı zaten_iptal; boş id hatası
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099a1","role":"authenticated"}', true);
do $$ declare r jsonb; v_state text; v_msg text; begin
  r := public.revoke_caregiver_link(current_setting('test.link_y')::uuid);
  assert r->>'result' = 'iptal_edildi' and r->>'status' = 'revoked'
         and r->>'revoked_at' is not null
         and r->>'caregiver_id' = '00000000-0000-4000-8000-0000000099c1',
    format('8c: iptal_edildi/revoked beklendi; gelen %s', r);

  r := public.revoke_caregiver_link(current_setting('test.link_y')::uuid);
  assert r->>'result' = 'zaten_iptal' and r->>'status' = 'revoked',
    format('8c: ikinci iptal zaten_iptal olmalı; gelen %s', r);

  begin
    perform public.revoke_caregiver_link(null);
    raise exception '8c BAŞARISIZ: boş bağlantı kimliği kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22004' and v_msg = 'baglanti_id_bos',
      format('8c: 22004/baglanti_id_bos beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- Hasta, iptal ettiği bağlantıyı doğrudan yeniden etkinleştiremez
  begin
    update public.caregiver_links set status = 'active'
     where id = current_setting('test.link_y')::uuid;
    raise exception '8c BAŞARISIZ: hasta iptal edilen bağlantıyı doğrudan etkinleştirebildi';
  exception when insufficient_privilege then null;
  end;
end $$;

-- 8d) Y artık hiçbir şey göremez (anında); kendi bağlantı satırını revoked görür
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099c1","role":"authenticated"}', true);
do $$ begin
  assert not public.can_view_patient('00000000-0000-4000-8000-0000000099a1'),
    '8d: iptalden sonra can_view_patient false olmalı';
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 0,
    '8d: iptalden sonra Y, A''nın ilaçlarını görmemeli';
  assert (select count(*) from public.dose_events
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 0,
    '8d: iptalden sonra Y, A''nın doz onaylarını görmemeli';
  assert (select count(*) from public.profiles
          where id = '00000000-0000-4000-8000-0000000099a1') = 0,
    '8d: iptalden sonra Y, A''nın profilini görmemeli';
  assert (select count(*) from public.alerts
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 0,
    '8d: iptalden sonra Y, A''ya ait uyarıları görmemeli';
  assert (select status from public.caregiver_links
          where id = current_setting('test.link_y')::uuid) = 'revoked',
    '8d: Y kendi bağlantı satırını revoked olarak görmeli';
end $$;

-- 8e) Z'nin bağlantısı etkilenmedi
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099d1","role":"authenticated"}', true);
do $$ begin
  assert public.can_view_patient('00000000-0000-4000-8000-0000000099a1'),
    '8e: Y''nin iptali Z''nin bağlantısını etkilememeli';
end $$;

-- ---------------------------------------------------------------------------
-- 9) İptalden sonra yeniden davet: aynı satır yeniden etkinleşir
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099c1","role":"authenticated"}', true);
do $$ declare r jsonb; begin
  r := public.accept_caregiver_invite(current_setting('test.kod_5'));
  assert r->>'result' = 'baglandi' and r->>'status' = 'active'
         and r->>'link_id' = current_setting('test.link_y'),
    format('9a: yeniden davet aynı bağlantıyı active yapmalı; gelen %s', r);
  assert (select revoked_at is null and accepted_at is not null from public.caregiver_links
          where id = current_setting('test.link_y')::uuid),
    '9a: yeniden bağlanınca revoked_at boşalmalı, accepted_at dolu olmalı';
  assert (select count(*) from public.patient_medications
          where patient_id = '00000000-0000-4000-8000-0000000099a1') = 1,
    '9b: yeniden bağlanan Y, A''nın ilacını tekrar görmeli';
end $$;

-- ---------------------------------------------------------------------------
-- 10) Bekleyen (pending) bağlantı davetle etkinleşir
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099b1","role":"authenticated"}', true);
do $$ declare r jsonb; begin
  r := public.create_caregiver_invite();
  perform set_config('test.kod_b', r->>'code', true);
end $$;

select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099c1","role":"authenticated"}', true);
do $$ declare r jsonb; begin
  assert not public.can_view_patient('00000000-0000-4000-8000-0000000099b1'),
    '10a: pending bağlantıyla Y, hasta B''yi görememeli';
  r := public.accept_caregiver_invite(current_setting('test.kod_b'));
  assert r->>'result' = 'baglandi' and r->>'patient_id' = '00000000-0000-4000-8000-0000000099b1',
    format('10b: pending bağlantı davetle active olmalı; gelen %s', r);
  assert public.can_view_patient('00000000-0000-4000-8000-0000000099b1'),
    '10b: davetten sonra Y, hasta B''yi görebilmeli';
end $$;

-- ---------------------------------------------------------------------------
-- 11) Oturumsuz authenticated ve anon
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
do $$ declare v_state text; v_msg text; begin
  begin
    perform public.create_caregiver_invite();
    raise exception '11a BAŞARISIZ: kimliksiz davet üretildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '28000' and v_msg = 'oturum_yok',
      format('11a: create için 28000/oturum_yok beklendi; gelen %s/%s', v_state, v_msg);
  end;
  begin
    perform public.accept_caregiver_invite('ABCD-EFGH');
    raise exception '11a BAŞARISIZ: kimliksiz kabul yapıldı';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '28000' and v_msg = 'oturum_yok',
      format('11a: accept için 28000/oturum_yok beklendi; gelen %s/%s', v_state, v_msg);
  end;
  begin
    perform public.revoke_caregiver_link(current_setting('test.link_y')::uuid);
    raise exception '11a BAŞARISIZ: kimliksiz iptal yapıldı';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '28000' and v_msg = 'oturum_yok',
      format('11a: revoke için 28000/oturum_yok beklendi; gelen %s/%s', v_state, v_msg);
  end;
end $$;

reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$ begin
  begin
    perform public.create_caregiver_invite();
    raise exception '11b BAŞARISIZ: anon create_caregiver_invite çağırabildi';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.accept_caregiver_invite('ABCD-EFGH');
    raise exception '11b BAŞARISIZ: anon accept_caregiver_invite çağırabildi';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.revoke_caregiver_link('e0000000-0000-4000-8000-0000000099ff');
    raise exception '11b BAŞARISIZ: anon revoke_caregiver_link çağırabildi';
  exception when insufficient_privilege then null;
  end;
end $$;

-- ---------------------------------------------------------------------------
-- 12) Son durum (postgres)
-- ---------------------------------------------------------------------------
reset role;
do $$ begin
  assert (select array_agg(caregiver_id::text || ':' || status order by caregiver_id)
          from public.caregiver_links
          where patient_id = '00000000-0000-4000-8000-0000000099a1')
         = array['00000000-0000-4000-8000-0000000099c1:active',
                 '00000000-0000-4000-8000-0000000099d1:active'],
    '12a: hasta A''nın iki aktif bağlantısı (Y, Z) olmalı';
  assert not exists (select 1 from public.caregiver_links
                     where status = 'active' and accepted_at is null
                       and patient_id in ('00000000-0000-4000-8000-0000000099a1',
                                          '00000000-0000-4000-8000-0000000099b1')),
    '12b: davetle açılan aktif bağlantılarda accepted_at dolu olmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 13) list_my_caregivers(): hasta yalnızca kendi yakınlarının adını görür
-- ---------------------------------------------------------------------------
-- Ek durum: B, A'nın eski (iptal edilmiş) yakını. A'nın listesinde iptal edilmiş
-- satır da görünmeli; B'nin listesinde A'ya dair hiçbir şey olmamalı.
insert into public.caregiver_links (patient_id, caregiver_id, status, revoked_at) values
  ('00000000-0000-4000-8000-0000000099a1', '00000000-0000-4000-8000-0000000099b1', 'revoked', now());

do $$ begin
  assert (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'list_my_caregivers') = 1,
    '13a: list_my_caregivers tek bir sürüm olmalı';
  assert (select p.prosecdef and p.provolatile = 's'
                 and pg_get_function_identity_arguments(p.oid) = ''
                 and exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')
          from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'list_my_caregivers'),
    '13a: list_my_caregivers parametresiz, security definer, stable ve search_path sabit olmalı';
  -- Yalnızca beklenen sütunlar; profilden yalnızca görünen ad
  assert (select pg_get_function_result('public.list_my_caregivers()'::regprocedure))
         = 'TABLE(link_id uuid, caregiver_id uuid, caregiver_display_name text, status text, '
           'created_at timestamp with time zone, accepted_at timestamp with time zone, '
           'revoked_at timestamp with time zone)',
    format('13b: list_my_caregivers dönüş sütunları beklenenden farklı: %s',
           pg_get_function_result('public.list_my_caregivers()'::regprocedure));
  assert has_function_privilege('authenticated', 'public.list_my_caregivers()', 'EXECUTE'),
    '13c: authenticated list_my_caregivers çalıştırabilmeli';
  assert not has_function_privilege('anon', 'public.list_my_caregivers()', 'EXECUTE'),
    '13c: anon list_my_caregivers çalıştıramamalı';
end $$;

set local role authenticated;

-- 13d) Hasta A: üç bağlantısı (Y ve Z aktif, B iptal), adlarıyla; aktifler önce
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099a1","role":"authenticated"}', true);
do $$ begin
  assert (select array_agg(caregiver_display_name || ':' || status order by caregiver_display_name)
          from public.list_my_caregivers())
         = array['TEST Davet Hasta B:revoked', 'TEST Davet Kişi Z:active', 'TEST Davet Yakın Y:active'],
    format('13d: A kendi üç yakınını adıyla görmeli; gelen %s',
           (select array_agg(caregiver_display_name || ':' || status) from public.list_my_caregivers()));
  assert (select array_agg(status) from public.list_my_caregivers())
         = array['active', 'active', 'revoked'],
    '13d: aktif bağlantılar listenin başında olmalı';
  assert (select link_id from public.list_my_caregivers()
          where caregiver_id = '00000000-0000-4000-8000-0000000099c1') = current_setting('test.link_y')::uuid
     and (select accepted_at is not null and revoked_at is null from public.list_my_caregivers()
          where caregiver_id = '00000000-0000-4000-8000-0000000099c1'),
    '13d: Y satırında doğru link_id, dolu accepted_at, boş revoked_at olmalı';
  assert (select revoked_at is not null from public.list_my_caregivers()
          where caregiver_id = '00000000-0000-4000-8000-0000000099b1'),
    '13d: iptal edilen satırda revoked_at dolu olmalı';
  -- Satırın JSON hâlinde de yalnızca yedi alan var
  assert (select array_agg(k order by k) from (
            select jsonb_object_keys(to_jsonb(l)) as k
            from (select * from public.list_my_caregivers() limit 1) l) s)
         = array['accepted_at', 'caregiver_display_name', 'caregiver_id', 'created_at',
                 'link_id', 'revoked_at', 'status'],
    '13d: satırda yalnızca beklenen yedi alan olmalı';

  -- 13e) RLS genişlemedi: A, yakını Y'nin profilini doğrudan hâlâ okuyamaz
  assert (select count(*) from public.profiles
          where id in ('00000000-0000-4000-8000-0000000099c1',
                       '00000000-0000-4000-8000-0000000099d1')) = 0,
    '13e: hasta, yakınlarının profilini doğrudan select ile görmemeli (RLS genişletilmedi)';
end $$;

-- 13f) Hasta B: yalnızca kendi yakını Y; A'nın yakınları (Z) ve A ile ilişkisi yok
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099b1","role":"authenticated"}', true);
do $$ begin
  assert (select array_agg(caregiver_id) from public.list_my_caregivers())
         = array['00000000-0000-4000-8000-0000000099c1'::uuid],
    format('13f: B yalnızca kendi yakını Y''yi görmeli; gelen %s',
           (select array_agg(caregiver_display_name) from public.list_my_caregivers()));
end $$;

-- 13g) Yakın Y (A ve B'nin yakını): kendisi kimsenin hastası değil, liste boş;
--      hastalarının diğer yakınlarını (Z) göremez
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000099c1","role":"authenticated"}', true);
do $$ begin
  assert (select count(*) from public.list_my_caregivers()) = 0,
    '13g: yakın, hastasının diğer yakınlarını görmemeli (liste boş olmalı)';
end $$;

-- 13h) Oturumsuz authenticated -> oturum_yok
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
do $$ declare v_state text; v_msg text; begin
  begin
    perform * from public.list_my_caregivers();
    raise exception '13h BAŞARISIZ: kimliksiz liste döndü';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '28000' and v_msg = 'oturum_yok',
      format('13h: 28000/oturum_yok beklendi; gelen %s/%s', v_state, v_msg);
  end;
end $$;

-- 13i) anon çalıştıramaz
reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$ begin
  begin
    perform * from public.list_my_caregivers();
    raise exception '13i BAŞARISIZ: anon list_my_caregivers çağırabildi';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

select 'YAKIN DAVETİ SENARYOLARI GEÇTİ' as sonuc;

rollback;
