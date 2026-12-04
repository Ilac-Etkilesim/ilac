-- SPRINT 5 / TASLAK. 001 ve 002'den SONRA uygulanır; 003 ve 004 olsa da olmasa da
-- çalışır (yalnızca 001 + 002'deki tablo, politika ve trigger'ları kullanır).
-- Canlı ortamda çalıştırmadan önce Metehan + Eray incelemeli; ekip onayı gerekir.
-- Henüz ilac-dev'e uygulanmadı (bkz. docs/20).
-- Kapsam: #64 hasta verisi için sunucu tarafı
--   1) confirm_dose(): hastanın kendi dozunu tek seferde, mükerrersiz onaylaması
--   2) patient_medications: hasta yalnızca kendi ilacını ekler / pasif yapar
--      (mevcut politikalar kontrol edildi, yalnızca eksik olan sıkılaştırıldı)
-- Yakın tarafına (caregiver_links, alerts, can_view_patient, okuma politikaları)
-- dokunulmadı; o kısım Sprint 6'da.
--
-- ---------------------------------------------------------------------------
-- Parametre seçimi (issue'daki "scheduled_at" yerine p_scheduled_date date):
--   dose_events'te zaman damgası değil scheduled_date (date) sütunu var ve
--   tekillik unique (patient_medication_id, scheduled_date) üzerinden.
--   patient_medications satırı başına tek bir scheduled_time olduğu için
--   "bir doz" = (ilaç satırı, gün). Client'tan timestamptz alsaydık hangi saat
--   dilimine göre güne çevrileceği belirsiz kalırdı; 002'deki politikalar zaten
--   Türkiye saatiyle "bugün"ü kullanıyor. Bu yüzden doğrudan gün alıyoruz.
--   p_scheduled_date verilmezse (null) Türkiye saatiyle bugün kabul edilir.
--
-- security invoker (definer DEĞİL):
--   Gereken her yetki zaten çağıran hastada var:
--     - patient_medications: select (RLS: can_view_patient)
--     - dose_events: insert (politika: kendi + bugün), update (status) (politika:
--       kendi + bugün), select (RLS: can_view_patient)
--   Böylece fonksiyon RLS'i atlayamaz; içindeki kontroller ek bir katmandır.
--   Kontrol bir gün yanlış yazılsa bile politikalar başkası adına veya geçmiş
--   bir güne yazmayı yine engeller. search_path yine de sabitlendi.
--
-- Idempotentlik:
--   insert ... on conflict (patient_medication_id, scheduled_date) do update
--   tek bir ifade olduğu için aynı dozu iki kez (hatta aynı anda) göndermek
--   ikinci bir satır açmaz ve hata vermez; mevcut satır döner.
--   Mevcut satır 'skipped' ise 'taken' yapılır (aynı gün düzeltme, 002 kararı;
--   updated_at trigger'ı değişikliği işaretler). Zaten 'taken' ise hiçbir şey
--   yazılmaz, updated_at değişmez.
--
-- Dönüş (jsonb), hata kodları ve Flutter tarafı kullanımı: docs/20.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- 1) patient_medications — ekleme yetkisini sütun bazına indir
-- ---------------------------------------------------------------------------
-- Mevcut durum (001 + 002) incelendi:
--   * insert politikası:  with check (patient_id = auth.uid())   -> yeterli
--   * update politikası:  using/with check (patient_id = auth.uid()) -> yeterli
--   * update sütunları:   yalnızca active, dose_label, scheduled_time (002)
--   * delete:             ne politika ne yetki var -> sert silme yok, pasif yapılır
-- Eksik olan: insert yetkisi tüm sütunlardaydı; client created_at'i geriye
-- tarihleyebiliyor ve id'yi kendisi seçebiliyordu. created_at yakın tarafında
-- "ilaç ne zaman eklendi" bilgisi olacağı için sunucu belirlesin.
-- Bu yalnızca daraltmadır, yeni bir erişim açılmıyor.
revoke insert on public.patient_medications from authenticated;
grant insert (patient_id, product_gtin, dose_label, scheduled_time, active)
  on public.patient_medications to authenticated;

-- ---------------------------------------------------------------------------
-- 2) confirm_dose()
-- ---------------------------------------------------------------------------
create or replace function public.confirm_dose(
  p_patient_medication_id uuid,
  p_scheduled_date date default null
)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := (now() at time zone 'Europe/Istanbul')::date;
  v_date date := coalesce(p_scheduled_date, (now() at time zone 'Europe/Istanbul')::date);
  v_active boolean;
  v_id uuid;
  v_inserted boolean;
  v_result text;
  v_row public.dose_events%rowtype;
begin
  if v_uid is null then
    raise exception using
      errcode = '28000',
      message = 'oturum_yok',
      detail  = 'Doz onayı için giriş yapılmalı.';
  end if;

  if p_patient_medication_id is null then
    raise exception using
      errcode = '22004',
      message = 'ilac_id_bos',
      detail  = 'Hangi ilacın onaylandığı belirtilmedi.';
  end if;

  -- Yalnızca çağıranın kendi ilacı. Aktif yakın RLS ile hastanın ilacını
  -- GÖREBİLİR, bu yüzden patient_id = v_uid koşulu ayrıca yazıldı.
  -- "Yok" ile "başkasının" aynı hatayı verir; başka kayıtların varlığı sızmasın.
  select m.active into v_active
  from public.patient_medications m
  where m.id = p_patient_medication_id
    and m.patient_id = v_uid;

  if not found then
    raise exception using
      errcode = '42501',
      message = 'ilac_bulunamadi',
      detail  = 'Bu ilaç kaydı bulunamadı veya size ait değil.';
  end if;

  if not v_active then
    raise exception using
      errcode = 'P0001',
      message = 'ilac_pasif',
      detail  = 'Bu ilaç listenizde pasif; doz onayı kaydedilmedi.';
  end if;

  -- 002 politikalarıyla aynı kural; burada açık bir hata mesajı için de var.
  if v_date <> v_today then
    raise exception using
      errcode = 'P0001',
      message = 'tarih_bugun_degil',
      detail  = 'Yalnızca bugünün (Türkiye saati) dozu onaylanabilir.';
  end if;

  insert into public.dose_events
    (patient_id, patient_medication_id, scheduled_date, status)
  values
    (v_uid, p_patient_medication_id, v_date, 'taken')
  on conflict (patient_medication_id, scheduled_date) do update
    set status = 'taken'
    where public.dose_events.status is distinct from 'taken'
  returning id, (xmax = 0) into v_id, v_inserted;

  if v_id is null then
    -- Çakışma oldu ve satır zaten 'taken': hiçbir şey yazılmadı.
    v_result := 'zaten_kayitli';
    select * into v_row from public.dose_events
    where patient_medication_id = p_patient_medication_id
      and scheduled_date = v_date;
  else
    v_result := case when v_inserted then 'kaydedildi' else 'guncellendi' end;
    select * into v_row from public.dose_events where id = v_id;
  end if;

  return jsonb_build_object(
    'result', v_result,
    'dose_event_id', v_row.id,
    'patient_medication_id', v_row.patient_medication_id,
    'scheduled_date', v_row.scheduled_date,
    'dose_status', v_row.status,
    'confirmed_at', v_row.confirmed_at,
    'updated_at', v_row.updated_at,
    'message', case v_result
      when 'kaydedildi'    then 'Doz onayınız kaydedildi.'
      when 'guncellendi'   then 'Doz onayınız kaydedildi (bugünkü kayıt güncellendi).'
      else                      'Bu doz bugün zaten onaylanmıştı.'
    end
  );
end;
$$;

comment on function public.confirm_dose(uuid, date) is
  '#64: hastanın kendi ilacı için bugünkü dozu onaylar (idempotent; kaydedildi / zaten_kayitli / guncellendi)';

revoke all on function public.confirm_dose(uuid, date) from public, anon;
grant execute on function public.confirm_dose(uuid, date) to authenticated;
