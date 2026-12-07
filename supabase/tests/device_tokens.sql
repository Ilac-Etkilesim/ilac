-- =============================================================================
-- device_tokens VE register_device_token() SENARYOLARI (Issue #74, docs/26)
-- =============================================================================
-- * Yalnızca GELİŞTİRME Supabase projesinde, SQL Editor'de (postgres rolüyle)
--   001 ve 008 migration'ları uygulandıktan SONRA çalıştırılır. Diğer
--   migration'lara bağımlı değildir.
-- * Her şey tek transaction içinde yapılır ve sonda ROLLBACK edilir:
--   veritabanında hiçbir test kullanıcısı / veri KALMAZ.
-- * Bir kontrol başarısız olursa betik o noktada hata mesajıyla durur.
--   Sonda "DEVICE_TOKENS SENARYOLARI GEÇTİ" görünüyorsa hepsi geçmiştir.
-- * Tüm adlar/UUID'ler/token'lar kurgusaldır (TEST); gerçek cihaz verisi yoktur.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0) Kurulum (postgres olarak). A ve B: aynı telefonu sırayla kullanan iki hesap.
-- ---------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000074a1', 'test-cihaz-a@example.invalid'),
  ('00000000-0000-4000-8000-0000000074b1', 'test-cihaz-b@example.invalid');

-- ---------------------------------------------------------------------------
-- 1) Yapı: RLS açık, yetkiler dar, fonksiyon security definer ve search_path sabit
-- ---------------------------------------------------------------------------
do $$ begin
  assert (select relrowsecurity from pg_class where oid = 'public.device_tokens'::regclass),
    '1a: device_tokens üzerinde RLS açık olmalı';

  assert not has_table_privilege('authenticated', 'public.device_tokens', 'insert'),
    '1b: authenticated doğrudan insert yapamamalı';
  assert not has_table_privilege('authenticated', 'public.device_tokens', 'update'),
    '1c: authenticated doğrudan update yapamamalı';
  assert has_table_privilege('authenticated', 'public.device_tokens', 'select'),
    '1d: authenticated select yetkisi olmalı (kendi satırı, RLS ile)';
  assert has_table_privilege('authenticated', 'public.device_tokens', 'delete'),
    '1e: authenticated delete yetkisi olmalı (kendi satırı, RLS ile)';
  assert not has_table_privilege('anon', 'public.device_tokens', 'select'),
    '1f: anon tabloyu okuyamamalı';

  assert (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'register_device_token') = 1,
    '1g: register_device_token tek sürüm olmalı';
  assert (select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'register_device_token'),
    '1h: register_device_token security definer olmalı';
  assert (select 'search_path=public, pg_temp' = any(p.proconfig)
          from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'register_device_token'),
    '1i: search_path sabitlenmiş olmalı';
  assert has_function_privilege('authenticated', 'public.register_device_token(text, text)', 'execute'),
    '1j: authenticated fonksiyonu çağırabilmeli';
  assert not has_function_privilege('anon', 'public.register_device_token(text, text)', 'execute'),
    '1k: anon fonksiyonu çağıramamalı';
end $$;

-- ---------------------------------------------------------------------------
-- 2) A olarak: kayıt, tazeleme, doğrulama hataları, doğrudan yazma engeli
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000074a1","role":"authenticated"}', true);

do $$
declare
  v_sonuc jsonb;
  v_state text;
  v_msg text;
begin
  -- 2a) ilk kayıt
  v_sonuc := public.register_device_token('TEST-token-1', 'android');
  assert v_sonuc->>'result' = 'kaydedildi',
    format('2a: kaydedildi beklendi; gelen %s', v_sonuc);
  assert (select count(*) from public.device_tokens where token = 'TEST-token-1') = 1,
    '2a: tek satır olmalı';

  -- 2b) aynı hesap aynı token'ı yeniden gönderirse ikinci satır açılmaz
  v_sonuc := public.register_device_token('  TEST-token-1  ', 'android');
  assert v_sonuc->>'result' = 'kaydedildi',
    format('2b: kaydedildi beklendi; gelen %s', v_sonuc);
  assert (select count(*) from public.device_tokens) = 1,
    '2b: aynı token ikinci satır açmamalı';

  -- 2c) aynı hesap ikinci cihaz: iki satır, ikisi de A'nın
  v_sonuc := public.register_device_token('TEST-token-2', 'ios');
  assert (select count(*) from public.device_tokens
          where user_id = '00000000-0000-4000-8000-0000000074a1') = 2,
    '2c: A iki cihaz kaydedebilmeli';

  -- 2d) boş token
  begin
    perform public.register_device_token('   ', 'android');
    raise exception '2d BAŞARISIZ: boş token kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22023' and v_msg = 'token_bos',
      format('2d: 22023/token_bos beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 2e) geçersiz platform
  begin
    perform public.register_device_token('TEST-token-3', 'web');
    raise exception '2e BAŞARISIZ: geçersiz platform kabul edildi';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    assert v_state = '22023' and v_msg = 'platform_gecersiz',
      format('2e: 22023/platform_gecersiz beklendi; gelen %s/%s', v_state, v_msg);
  end;

  -- 2f) doğrudan insert reddedilmeli (tek yazma yolu fonksiyon)
  begin
    insert into public.device_tokens (user_id, token, platform)
    values ('00000000-0000-4000-8000-0000000074a1', 'TEST-dogrudan', 'android');
    raise exception '2f BAŞARISIZ: authenticated doğrudan insert yapabildi';
  exception when insufficient_privilege then
    null;
  end;

  -- 2g) doğrudan update reddedilmeli
  begin
    update public.device_tokens set platform = 'ios' where token = 'TEST-token-1';
    raise exception '2g BAŞARISIZ: authenticated doğrudan update yapabildi';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- ---------------------------------------------------------------------------
-- 3) B olarak: aynı telefon (TEST-token-1) B'ye geçiyor — Eray'ın senaryosu
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000074b1","role":"authenticated"}', true);

do $$
declare
  v_sonuc jsonb;
begin
  -- 3a) B, A'nın satırını göremez
  assert (select count(*) from public.device_tokens) = 0,
    '3a: B başka hesabın cihaz kaydını görmemeli';

  -- 3b) B aynı token'ı kaydedince satır B'ye taşınır, A'da kalmaz
  v_sonuc := public.register_device_token('TEST-token-1', 'android');
  assert v_sonuc->>'result' = 'tasindi',
    format('3b: tasindi beklendi; gelen %s', v_sonuc);
  assert (select count(*) from public.device_tokens
          where token = 'TEST-token-1'
            and user_id = '00000000-0000-4000-8000-0000000074b1') = 1,
    '3b: token B''ye taşınmış olmalı';

  -- 3c) B, A'nın diğer cihazını silmeye çalışırsa 0 satır silinir, hata çıkmaz
  delete from public.device_tokens where token = 'TEST-token-2';
  assert (select count(*) from public.device_tokens) = 1,
    '3c: B yalnızca kendi satırını görmeli (TEST-token-1)';

  -- 3d) çıkış: B kendi cihazını siler
  delete from public.device_tokens where token = 'TEST-token-1';
  assert (select count(*) from public.device_tokens) = 0,
    '3d: çıkışta kendi kaydı silinebilmeli';
end $$;

-- ---------------------------------------------------------------------------
-- 4) postgres olarak son durum: A'da yalnızca token-2 kaldı, token-1 yok
-- ---------------------------------------------------------------------------
reset role;
do $$ begin
  assert (select count(*) from public.device_tokens) = 1,
    '4a: toplam bir satır kalmalı (A''nın TEST-token-2 cihazı)';
  assert not exists (select 1 from public.device_tokens where token = 'TEST-token-1'),
    '4b: TEST-token-1 artık hiçbir hesapta olmamalı; A''ya bildirim bu cihaza gitmemeli';
end $$;

-- ---------------------------------------------------------------------------
-- 5) anon olarak: fonksiyon çağrılamaz
-- ---------------------------------------------------------------------------
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$ begin
  begin
    perform public.register_device_token('TEST-anon', 'android');
    raise exception '5a BAŞARISIZ: anon fonksiyonu çağırabildi';
  exception when insufficient_privilege then
    null;
  end;
end $$;

reset role;
select 'DEVICE_TOKENS SENARYOLARI GEÇTİ' as sonuc;

rollback;
