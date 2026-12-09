-- =============================================================================
-- YAKIN UYARISI GÖNDERİM KAYDI SENARYOLARI (Issue #73, docs/37)
-- =============================================================================
-- * 001 … 014 uygulanmış bir veritabanında (postgres rolüyle) çalıştırılır.
--   Katalog ya da kural seed'i gerekmez: uyarılar doğrudan alerts'e yazılır.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir.
-- * Gerçek bildirim GÖNDERİLMEZ: yalnızca veritabanı tarafı (ayırma, sonuç yazma,
--   izin ve tekillik denetimi) denenir. FCM'e giden kısım Edge Function'ın kendi
--   testlerindedir (supabase/functions/send-alert-push/gonderim_test.ts).
-- * Tüm adlar/UUID'ler/token'lar kurgusaldır (TEST). Sonda
--   "GÖNDERİM KAYDI SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak)
-- ---------------------------------------------------------------------------
-- P: hasta · C1: aktif yakın, iki telefon · C2: aktif yakın, bir telefon
-- C3: bağlantısı iptal edilmiş yakın · C4: daveti bekleyen yakın · X: ilgisiz kullanıcı
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-000000073001', 'test-73-hasta@example.invalid'),
  ('00000000-0000-4000-8000-000000073011', 'test-73-yakin1@example.invalid'),
  ('00000000-0000-4000-8000-000000073012', 'test-73-yakin2@example.invalid'),
  ('00000000-0000-4000-8000-000000073013', 'test-73-yakin-iptal@example.invalid'),
  ('00000000-0000-4000-8000-000000073014', 'test-73-yakin-bekleyen@example.invalid'),
  ('00000000-0000-4000-8000-000000073099', 'test-73-ilgisiz@example.invalid');

insert into public.profiles (id, display_name)
select id, 'TEST #73' from auth.users where email like 'test-73-%@example.invalid'
on conflict (id) do update set display_name = excluded.display_name;

insert into public.caregiver_links (patient_id, caregiver_id, status) values
  ('00000000-0000-4000-8000-000000073001', '00000000-0000-4000-8000-000000073011', 'active'),
  ('00000000-0000-4000-8000-000000073001', '00000000-0000-4000-8000-000000073012', 'active'),
  ('00000000-0000-4000-8000-000000073001', '00000000-0000-4000-8000-000000073013', 'revoked'),
  ('00000000-0000-4000-8000-000000073001', '00000000-0000-4000-8000-000000073014', 'pending');

insert into public.device_tokens (user_id, token, platform) values
  ('00000000-0000-4000-8000-000000073011', 'TEST-073-c1-telefon-a', 'android'),
  ('00000000-0000-4000-8000-000000073011', 'TEST-073-c1-telefon-b', 'android'),
  ('00000000-0000-4000-8000-000000073012', 'TEST-073-c2-telefon',   'android'),
  ('00000000-0000-4000-8000-000000073013', 'TEST-073-c3-telefon',   'android'),
  ('00000000-0000-4000-8000-000000073014', 'TEST-073-c4-telefon',   'android'),
  ('00000000-0000-4000-8000-000000073099', 'TEST-073-x-telefon',    'android');

-- U1: C1'e 5 dk önce · U2: C2'ye 5 dk önce · U3: C3'e (uyarıdan sonra iptal edildi)
-- U4: C1'e 2 saat önce (pencere dışı) · U5: C4'e (bağlantı beklemede)
insert into public.alerts (id, patient_id, caregiver_id, kind, safe_message, event_key, created_at) values
  ('00000000-0000-4000-8000-0000000730a1', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073011', 'major_interaction', 'DEMO · TEST', 'test73:u1', now() - interval '5 minutes'),
  ('00000000-0000-4000-8000-0000000730a2', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073012', 'unconfirmed_dose', 'DEMO · TEST', 'test73:u2', now() - interval '5 minutes'),
  ('00000000-0000-4000-8000-0000000730a3', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073013', 'major_interaction', 'DEMO · TEST', 'test73:u3', now() - interval '5 minutes'),
  ('00000000-0000-4000-8000-0000000730a4', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073011', 'major_interaction', 'DEMO · TEST', 'test73:u4', now() - interval '2 hours'),
  ('00000000-0000-4000-8000-0000000730a5', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073014', 'major_interaction', 'DEMO · TEST', 'test73:u5', now() - interval '5 minutes');

-- ---------------------------------------------------------------------------
-- 1) Yapı: RLS açık, istemciye yetki yok, fonksiyonlar yalnızca service_role'de
-- ---------------------------------------------------------------------------
do $$ begin
  assert (select relrowsecurity from pg_class where oid = 'public.alert_deliveries'::regclass),
    '1a: alert_deliveries üzerinde RLS açık olmalı';
  assert not has_table_privilege('authenticated', 'public.alert_deliveries', 'select'),
    '1b: authenticated tabloyu okuyamamalı';
  assert not has_table_privilege('authenticated', 'public.alert_deliveries', 'insert'),
    '1c: authenticated tabloya yazamamalı';
  assert not has_table_privilege('anon', 'public.alert_deliveries', 'select'),
    '1d: anon tabloyu okuyamamalı';
  assert has_table_privilege('service_role', 'public.alert_deliveries', 'update'),
    '1e: service_role tabloyu güncelleyebilmeli';

  assert not has_function_privilege('authenticated',
    'public.claim_alert_pushes(integer, interval, timestamptz)', 'execute'),
    '1f: authenticated claim_alert_pushes çağıramamalı';
  assert not has_function_privilege('anon',
    'public.claim_alert_pushes(integer, interval, timestamptz)', 'execute'),
    '1g: anon claim_alert_pushes çağıramamalı';
  assert not has_function_privilege('authenticated',
    'public.finish_alert_push(uuid, text, text, text)', 'execute'),
    '1h: authenticated finish_alert_push çağıramamalı';
  assert has_function_privilege('service_role',
    'public.claim_alert_pushes(integer, interval, timestamptz)', 'execute'),
    '1i: service_role claim_alert_pushes çağırabilmeli';
  assert has_function_privilege('service_role',
    'public.finish_alert_push(uuid, text, text, text)', 'execute'),
    '1j: service_role finish_alert_push çağırabilmeli';

  assert (select bool_and(not p.prosecdef and 'search_path=public, pg_temp' = any(p.proconfig))
          from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname in ('claim_alert_pushes', 'finish_alert_push')),
    '1k: iki fonksiyon da security invoker olmalı ve search_path sabitlenmiş olmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 2) Giriş yapmış bir kullanıcı (C1) ayırma yapamaz, kaydı okuyamaz
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000073011","role":"authenticated"}', true);

do $$ begin
  begin
    perform * from public.claim_alert_pushes();
    raise exception '2a BAŞARISIZ: authenticated claim_alert_pushes çağırabildi';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.alert_deliveries;
    raise exception '2b BAŞARISIZ: authenticated alert_deliveries okuyabildi';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;

-- ---------------------------------------------------------------------------
-- 3) İlk ayırma (service_role): yalnızca aktif yakınların telefonları, pencere içi
-- ---------------------------------------------------------------------------
set local role service_role;

do $$
declare
  v_satirlar jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('alert', c.alert_id, 'token', c.token,
           'kind', c.kind, 'patient', c.patient_id, 'attempts', c.attempts) order by c.token), '[]')
    into v_satirlar
    from public.claim_alert_pushes() c;

  assert jsonb_array_length(v_satirlar) = 3,
    format('3a: 3 gönderim beklendi (C1 iki telefon + C2); gelen %s', v_satirlar);
  assert v_satirlar @> '[{"alert":"00000000-0000-4000-8000-0000000730a1","token":"TEST-073-c1-telefon-a","kind":"major_interaction","attempts":1}]'
     and v_satirlar @> '[{"alert":"00000000-0000-4000-8000-0000000730a1","token":"TEST-073-c1-telefon-b"}]'
     and v_satirlar @> '[{"alert":"00000000-0000-4000-8000-0000000730a2","token":"TEST-073-c2-telefon","kind":"unconfirmed_dose","patient":"00000000-0000-4000-8000-000000073001"}]',
    format('3b: beklenen uyarı/telefon çiftleri gelmedi: %s', v_satirlar);
  assert not v_satirlar @> '[{"token":"TEST-073-c3-telefon"}]',
    '3c: bağlantısı iptal edilmiş yakına (C3) gönderim ayrılmamalı';
  assert not v_satirlar @> '[{"token":"TEST-073-c4-telefon"}]',
    '3d: daveti bekleyen yakına (C4) gönderim ayrılmamalı';
  assert not v_satirlar @> '[{"alert":"00000000-0000-4000-8000-0000000730a4"}]',
    '3e: 60 dakikadan eski uyarı (U4) gönderilmemeli';
  assert not v_satirlar @> '[{"token":"TEST-073-x-telefon"}]',
    '3f: ilgisiz kullanıcının telefonuna gönderim ayrılmamalı';

  assert (select count(*) from public.alert_deliveries where status = 'sending' and attempts = 1) = 3,
    '3g: ayrılan 3 satır sending/1 durumunda olmalı';
  assert (select count(*) from public.alert_deliveries
          where token_hash like 'TEST%' or length(token_hash) <> 64) = 0,
    '3h: tabloda token değil yalnızca 64 karakterlik özet olmalı';

  -- 3i) ikinci çağrı aynı çiftleri yeniden vermez (tekillik)
  assert (select count(*) from public.claim_alert_pushes()) = 0,
    '3i: aynı uyarı+telefon ikinci kez ayrılmamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 4) Sonuç yazma: sent, hatalı girişler, çifte sonuç
-- ---------------------------------------------------------------------------
do $$
declare
  v_id uuid;
  v_state text;
  v_msg text;
begin
  select id into v_id from public.alert_deliveries
   where alert_id = '00000000-0000-4000-8000-0000000730a1'
     and token_hash = encode(sha256(convert_to('TEST-073-c1-telefon-a', 'UTF8')), 'hex');

  -- 4a) sent ama mesaj adı yok → reddedilir
  begin
    perform public.finish_alert_push(v_id, 'sent', null, null);
    raise exception '4a BAŞARISIZ: mesaj adı olmadan sent kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22023' and v_msg = 'mesaj_kimligi_gerekli',
      format('4a: 22023/mesaj_kimligi_gerekli beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 4b) bilinmeyen durum → reddedilir
  begin
    perform public.finish_alert_push(v_id, 'delivered', 'x', null);
    raise exception '4b BAŞARISIZ: bilinmeyen durum kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22023' and v_msg = 'durum_gecersiz',
      format('4b: 22023/durum_gecersiz beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 4c) doğru sent
  assert public.finish_alert_push(v_id, 'sent', 'projects/test/messages/0:1', null),
    '4c: sent yazılabilmeli';
  assert (select status = 'sent' and fcm_message_id = 'projects/test/messages/0:1' and last_error is null
          from public.alert_deliveries where id = v_id),
    '4c: satır sent ve mesaj adıyla kaydedilmeli';

  -- 4d) aynı satıra ikinci sonuç → değişiklik yok, false
  assert not public.finish_alert_push(v_id, 'failed', null, 'geç gelen hata'),
    '4d: sonuçlanmış satır yeniden yazılmamalı';
  assert (select status from public.alert_deliveries where id = v_id) = 'sent',
    '4d: satır sent kalmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 5) Geçici hata: en fazla 3 deneme
-- ---------------------------------------------------------------------------
do $$
declare
  v_id uuid;
  v_deneme integer;
begin
  select id into v_id from public.alert_deliveries
   where alert_id = '00000000-0000-4000-8000-0000000730a1'
     and token_hash = encode(sha256(convert_to('TEST-073-c1-telefon-b', 'UTF8')), 'hex');

  assert public.finish_alert_push(v_id, 'failed', null, 'UNAVAILABLE'), '5a: failed yazılabilmeli';

  select c.attempts into v_deneme from public.claim_alert_pushes() c where c.delivery_id = v_id;
  assert v_deneme = 2, format('5b: ikinci deneme beklendi; gelen %s', v_deneme);
  perform public.finish_alert_push(v_id, 'failed', null, 'UNAVAILABLE');

  select c.attempts into v_deneme from public.claim_alert_pushes() c where c.delivery_id = v_id;
  assert v_deneme = 3, format('5c: üçüncü deneme beklendi; gelen %s', v_deneme);
  perform public.finish_alert_push(v_id, 'failed', null, repeat('x', 900));

  assert (select count(*) from public.claim_alert_pushes()) = 0,
    '5d: 3 denemeden sonra yeniden ayrılmamalı';
  assert (select status = 'failed' and attempts = 3 and length(last_error) = 500
          from public.alert_deliveries where id = v_id),
    '5e: satır failed/3 kalmalı, hata metni 500 karakterle sınırlanmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 6) Geçersiz token: token silinir, kayıt kalır
-- ---------------------------------------------------------------------------
do $$
declare
  v_id uuid;
begin
  select id into v_id from public.alert_deliveries
   where alert_id = '00000000-0000-4000-8000-0000000730a2';

  assert public.finish_alert_push(v_id, 'invalid_token', null, 'UNREGISTERED'),
    '6a: invalid_token yazılabilmeli';
  assert not exists (select 1 from public.device_tokens where token = 'TEST-073-c2-telefon'),
    '6b: geçersiz token device_tokens''tan silinmeli';
  assert (select status = 'invalid_token' and device_token_id is null and last_error = 'UNREGISTERED'
          from public.alert_deliveries where id = v_id),
    '6c: kayıt invalid_token olarak kalmalı, cihaz bağlantısı boşalmalı';
  assert (select count(*) from public.claim_alert_pushes()) = 0,
    '6d: geçersiz token için yeniden gönderim ayrılmamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 7) Yarıda kalan gönderim (sending'de 5 dakikadan uzun) yeniden alınır
-- ---------------------------------------------------------------------------
reset role;
-- C2 yeni bir telefonla giriş yaptı: U2 o telefona da gitmeli (farklı cihaz)
insert into public.device_tokens (user_id, token, platform) values
  ('00000000-0000-4000-8000-000000073012', 'TEST-073-c2-yeni-telefon', 'android');
set local role service_role;

do $$
declare
  v_id uuid;
  v_deneme integer;
begin
  select c.delivery_id into v_id from public.claim_alert_pushes() c
   where c.token = 'TEST-073-c2-yeni-telefon';
  assert v_id is not null, '7a: yeni telefon için U2 ayrılmalı';

  -- 7b) fonksiyon yarıda kalmış gibi: 4 dakika sonra henüz yeniden alınmaz
  assert (select count(*) from public.claim_alert_pushes(p_now => now() + interval '4 minutes')) = 0,
    '7b: 5 dakika dolmadan sending satırı yeniden alınmamalı';

  -- 7c) 6 dakika sonra yeniden alınır, deneme sayısı artar
  select c.attempts into v_deneme
    from public.claim_alert_pushes(p_now => now() + interval '6 minutes') c
   where c.delivery_id = v_id;
  assert v_deneme = 2, format('7c: yarıda kalan satır ikinci denemeyle alınmalı; gelen %s', v_deneme);
  perform public.finish_alert_push(v_id, 'sent', 'projects/test/messages/0:2', null);

  -- 7d) Hakkı bitmiş (3. deneme) satır yarıda kalırsa 'sending'de asılı kalmaz:
  --     'failed' + yarida_kaldi olur ve yeniden alınmaz (Ali'nin PR #127 notu 2)
  select id into v_id from public.alert_deliveries
   where alert_id = '00000000-0000-4000-8000-0000000730a1'
     and token_hash = encode(sha256(convert_to('TEST-073-c1-telefon-b', 'UTF8')), 'hex');
  update public.alert_deliveries
     set status = 'sending', updated_at = now() - interval '10 minutes'
   where id = v_id;
  assert not exists (select 1 from public.claim_alert_pushes() c where c.delivery_id = v_id),
    '7d: hakkı bitmiş satır yeniden alınmamalı';
  assert (select status = 'failed' and attempts = 3 and last_error like 'yarida_kaldi:%'
          from public.alert_deliveries where id = v_id),
    '7d: yarıda kalan, hakkı bitmiş satır failed/yarida_kaldi olmalı';
end $$;

-- ---------------------------------------------------------------------------
-- 8) İzin gönderim anında yeniden denetlenir: hata sonrası bağlantı iptal edilirse
--    yeniden deneme yapılmaz
-- ---------------------------------------------------------------------------
reset role;
insert into public.alerts (id, patient_id, caregiver_id, kind, safe_message, event_key, created_at) values
  ('00000000-0000-4000-8000-0000000730a7', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073011', 'unconfirmed_dose', 'DEMO · TEST', 'test73:u7', now() - interval '1 minute');
set local role service_role;

do $$ begin
  assert (select count(*) from public.claim_alert_pushes() c
          where c.alert_id = '00000000-0000-4000-8000-0000000730a7') = 2,
    '8a: U7 C1''in iki telefonuna ayrılmalı';
  perform public.finish_alert_push(d.id, 'failed', null, 'UNAVAILABLE')
     from public.alert_deliveries d where d.alert_id = '00000000-0000-4000-8000-0000000730a7';
end $$;

reset role;
update public.caregiver_links set status = 'revoked'
 where patient_id = '00000000-0000-4000-8000-000000073001'
   and caregiver_id = '00000000-0000-4000-8000-000000073011';
set local role service_role;

do $$ begin
  assert (select count(*) from public.claim_alert_pushes()) = 0,
    '8b: bağlantı iptal edildikten sonra yeniden deneme yapılmamalı';

  -- 8c) Bağlantı iptal edilmişken yarıda kalan satır da 'sending'de asılı kalmaz
  update public.alert_deliveries
     set status = 'sending', updated_at = now() - interval '10 minutes'
   where alert_id = '00000000-0000-4000-8000-0000000730a7'
     and token_hash = encode(sha256(convert_to('TEST-073-c1-telefon-a', 'UTF8')), 'hex');
  assert (select count(*) from public.claim_alert_pushes()) = 0,
    '8c: iptal edilmiş bağlantı için yeniden deneme yapılmamalı';
  assert (select status = 'failed' and attempts = 1 and last_error like 'yarida_kaldi:%'
          from public.alert_deliveries
          where alert_id = '00000000-0000-4000-8000-0000000730a7'
            and token_hash = encode(sha256(convert_to('TEST-073-c1-telefon-a', 'UTF8')), 'hex')),
    '8c: yarıda kalan satır failed/yarida_kaldi olmalı, deneme sayısı değişmemeli';
end $$;

-- ---------------------------------------------------------------------------
-- 9) Aynı telefonda çıkış + yeniden giriş: gönderilmiş uyarı ikinci kez gitmez,
--    yarım kalan yeniden deneme yeni satırla sürer
-- ---------------------------------------------------------------------------
reset role;
update public.caregiver_links set status = 'active'
 where patient_id = '00000000-0000-4000-8000-000000073001'
   and caregiver_id = '00000000-0000-4000-8000-000000073011';
-- C1 telefon-a'da çıkış yaptı (satır silindi), sonra aynı telefonda yeniden girdi (yeni satır)
delete from public.device_tokens where token = 'TEST-073-c1-telefon-a';
insert into public.device_tokens (user_id, token, platform) values
  ('00000000-0000-4000-8000-000000073011', 'TEST-073-c1-telefon-a', 'android');
set local role service_role;

do $$
declare
  v_satirlar jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('alert', c.alert_id, 'token', c.token,
           'attempts', c.attempts)), '[]')
    into v_satirlar
    from public.claim_alert_pushes() c;

  assert not v_satirlar @> '[{"alert":"00000000-0000-4000-8000-0000000730a1","token":"TEST-073-c1-telefon-a"}]',
    format('9a: telefon-a''ya gönderilmiş U1 yeniden ayrılmamalı: %s', v_satirlar);
  assert v_satirlar @> '[{"alert":"00000000-0000-4000-8000-0000000730a7","token":"TEST-073-c1-telefon-a","attempts":2}]',
    format('9b: U7''nin telefon-a denemesi yeni satırla sürmeli: %s', v_satirlar);
  assert (select d.device_token_id = dt.id
          from public.alert_deliveries d
          join public.device_tokens dt on dt.token = 'TEST-073-c1-telefon-a'
          where d.alert_id = '00000000-0000-4000-8000-0000000730a7'
            and d.token_hash = encode(sha256(convert_to('TEST-073-c1-telefon-a', 'UTF8')), 'hex')),
    '9c: kayıt yeni token satırına bağlanmalı';
  -- U7'nin telefon-b denemesi de (bağlantı yeniden aktif) bu turda alınmış olmalı
  assert jsonb_array_length(v_satirlar) = 2,
    format('9d: U7 için iki yeniden deneme beklendi; gelen %s', v_satirlar);
  perform public.finish_alert_push(d.id, 'failed', null, 'UNAVAILABLE')
     from public.alert_deliveries d
    where d.alert_id = '00000000-0000-4000-8000-0000000730a7' and d.status = 'sending';
end $$;

-- ---------------------------------------------------------------------------
-- 10) Telefon başka hesaba geçti: eski hesabın uyarısı o telefona gitmez
-- ---------------------------------------------------------------------------
reset role;
-- X, C1'in telefon-b'sinde giriş yaptı (register_device_token satırı X'e taşır)
update public.device_tokens set user_id = '00000000-0000-4000-8000-000000073099'
 where token = 'TEST-073-c1-telefon-b';
set local role service_role;

do $$ begin
  assert not exists (select 1 from public.claim_alert_pushes() c where c.token = 'TEST-073-c1-telefon-b'),
    '10a: başka hesaba geçmiş telefona eski hesabın uyarısı gitmemeli';
end $$;

-- ---------------------------------------------------------------------------
-- 11) Limit ve geçersiz parametreler
-- ---------------------------------------------------------------------------
reset role;
insert into public.alerts (id, patient_id, caregiver_id, kind, safe_message, event_key, created_at) values
  ('00000000-0000-4000-8000-0000000730a8', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073012', 'major_interaction', 'DEMO · TEST', 'test73:u8', now()),
  ('00000000-0000-4000-8000-0000000730a9', '00000000-0000-4000-8000-000000073001',
   '00000000-0000-4000-8000-000000073012', 'unconfirmed_dose', 'DEMO · TEST', 'test73:u9', now());
set local role service_role;

do $$
declare
  v_state text;
  v_msg text;
begin
  assert (select count(*) from public.claim_alert_pushes(p_limit => 1)) = 1, '11a: limit 1 olmalı';
  assert (select count(*) from public.claim_alert_pushes(p_limit => 1)) = 1, '11b: kalan bir tane olmalı';
  assert (select count(*) from public.claim_alert_pushes(p_limit => 1)) = 0, '11c: hepsi ayrılmış olmalı';

  begin
    perform * from public.claim_alert_pushes(p_limit => 0);
    raise exception '11d BAŞARISIZ: limit 0 kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22023' and v_msg = 'limit_gecersiz',
      format('11d: 22023/limit_gecersiz beklendi; gelen %s/%s', v_state, v_msg);
  end;

  begin
    perform * from public.claim_alert_pushes(p_max_age => interval '0');
    raise exception '11e BAŞARISIZ: sıfır pencere kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22023' and v_msg = 'pencere_gecersiz',
      format('11e: 22023/pencere_gecersiz beklendi; gelen %s/%s', v_state, v_msg);
  end;
end $$;

reset role;

select 'GÖNDERİM KAYDI SENARYOLARI GEÇTİ' as sonuc;

rollback;
