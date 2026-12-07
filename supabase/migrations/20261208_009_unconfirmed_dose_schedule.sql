-- 009 — Onaylanmayan doz kontrolünün zamanlanması (Issue #72, S7-03)
--
-- 007'deki public.record_unconfirmed_dose_alerts() fonksiyonunu pg_cron ile
-- 15 dakikada bir çalışacak şekilde zamanlar. Görev adı: 'onaylanmayan-doz-kontrolu'.
--
-- * Önkoşul: pg_cron uzantısı AÇIK olmalı. Bu dosya uzantıyı kendisi açmaz; uzantıyı
--   açmak proje ayarıdır ve ekip onayıyla Dashboard'dan yapılır (docs/31). Uzantı
--   yoksa dosya açık bir hatayla durur; zamanlama sessizce atlanmaz.
--   CI'da (düz PostgreSQL) cron şeması supabase/ci/supabase_taklit.sql ile taklit edilir.
-- * Tekrar çalıştırılabilir: aynı adlı görev önce kaldırılır, sonra yeniden kurulur.
--   Dosya iki kez uygulansa da tek görev kalır.
-- * Görev, dosyayı çalıştıran kullanıcı adına (SQL Editor'de postgres) kaydedilir ve
--   onun yetkisiyle çalışır. postgres fonksiyonun sahibi olduğu için çağırabilir; istemci
--   (anon, authenticated) çağıramaz (007'deki revoke'lar değişmedi).
-- * Varsayılan bekleme süresi (60 dk, 007) kullanılır: olay planlanan saatten 60–75 dakika
--   sonra yazılır (görev 15 dakikada bir).
-- * alerts erişimi değişmedi: 001'deki alerts_read politikası ve grant'ler #72'nin
--   kabul kriterini zaten karşılıyor; supabase/tests/unconfirmed_dose_schedule.sql kanıtlar.
--
-- Ayrıntılar, uygulama adımları ve geri alma: docs/31_DOZ_KONTROLU_ZAMANLAMA_VE_OLAY_ERISIMI.md
-- Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır. Sıra: 006 → 007 → 009.

do $$
declare
  v_job record;
  v_jobid bigint;
begin
  if to_regprocedure('cron.schedule(text, text, text)') is null
     or to_regclass('cron.job') is null then
    raise exception using
      errcode = '55000',
      message = 'pg_cron_bulunamadi',
      detail  = 'Onaylanmayan doz kontrolü zamanlanamadı: pg_cron uzantısı açık değil.',
      hint    = 'Önce Dashboard > Database > Extensions bölümünden pg_cron uzantısını açın (docs/31).';
  end if;

  if to_regprocedure('public.record_unconfirmed_dose_alerts(interval, timestamptz)') is null then
    raise exception using
      errcode = '55000',
      message = 'kontrol_fonksiyonu_bulunamadi',
      detail  = 'public.record_unconfirmed_dose_alerts() yok.',
      hint    = 'Önce 20261206_007_alert_events.sql uygulanmalı.';
  end if;

  -- Aynı adlı eski görev(ler)i kaldır: tekrar çalıştırmada çoğalma olmaz
  for v_job in
    select jobid from cron.job
    where jobname = 'onaylanmayan-doz-kontrolu' and username = current_user
  loop
    perform cron.unschedule(v_job.jobid);
  end loop;

  v_jobid := cron.schedule(
    'onaylanmayan-doz-kontrolu',
    '*/15 * * * *',
    'select public.record_unconfirmed_dose_alerts()'
  );

  raise notice 'onaylanmayan-doz-kontrolu zamanlandı (jobid %, her 15 dakikada bir)', v_jobid;
end
$$;
