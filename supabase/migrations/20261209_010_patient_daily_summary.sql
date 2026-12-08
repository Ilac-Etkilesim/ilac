-- 010 — Yakının göreceği günlük doz özeti (Issue #102, S6-05)
--
-- public.patient_daily_summary(p_patient_id uuid, p_date date default bugün)
-- Hastanın o günkü dozlarını tek sorguda döndürür: ilaç adı, doz etiketi, saat,
-- durum kodu, Türkçe durum metni ve (varsa) kaydın zamanı. Yakın ekranı (#101) bunu okur.
--
-- * Erişim: can_view_patient(p_patient_id) — hastanın kendisi ya da AKTİF bağlantılı yakın.
--   İzni olmayan (bağlantısı iptal edilmiş/bekleyen ya da ilgisiz) kullanıcı boş liste değil,
--   42501 'hasta_verisine_erisim_yok' hatası alır; arayüz "izniniz yok/kaldırıldı" diyebilir.
--   Bağlantı kurma ve izni geri alma #99'da (S6-02); bu fonksiyon aynı kontrolü kullanır.
-- * security invoker: veriyi çağıranın yetkisiyle (RLS) okur, fazladan erişim açmaz.
-- * Yalnız aktif ilaçlar. İlaç o günün planlanan saatinden sonra eklendiyse o günün
--   dozu listelenmez (007'deki kuralla aynı); o gün için doz kaydı varsa yine listelenir.
-- * Durum (status / status_label):
--     taken          'Doz onaylandı'
--     skipped        'Atlandı olarak işaretlendi'
--     not_confirmed  'Alımı onaylanmadı'     — saati geçti, kayıt yok
--     upcoming       'Henüz saati gelmedi'
--   "Alınmadı" ya da "güvenli" ifadesi yok (CLAUDE.md).
-- * Gün ve saatler Türkiye saatiyle (Europe/Istanbul).
--
-- Sözleşme ve örnek sorgular: docs/30_YAKIN_GUNLUK_OZET.md
-- Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır.

create or replace function public.patient_daily_summary(
  p_patient_id uuid,
  p_date date default ((now() at time zone 'Europe/Istanbul')::date)
)
returns table (
  patient_medication_id uuid,
  product_gtin text,
  product_name text,
  dose_label text,
  scheduled_time time,
  status text,
  status_label text,
  recorded_at timestamptz
)
language plpgsql
stable
security invoker
set search_path = public, pg_temp
as $$
begin
  if p_patient_id is null then
    raise exception using
      errcode = '22023',
      message = 'hasta_belirtilmedi',
      detail  = 'Hasta kimliği boş olamaz.';
  end if;

  if not public.can_view_patient(p_patient_id) then
    raise exception using
      errcode = '42501',
      message = 'hasta_verisine_erisim_yok',
      detail  = 'Bu hastanın verisini görme izniniz yok.';
  end if;

  return query
  select
    pm.id,
    pm.product_gtin,
    p.display_name,
    pm.dose_label,
    pm.scheduled_time,
    d.status,
    d.status_label,
    de.confirmed_at
  from public.patient_medications pm
  join public.products p on p.gtin = pm.product_gtin
  cross join lateral (
    select ((p_date + pm.scheduled_time) at time zone 'Europe/Istanbul') as planlanan
  ) z
  left join public.dose_events de
    on de.patient_medication_id = pm.id and de.scheduled_date = p_date
  cross join lateral (
    select
      case
        when de.status = 'taken'   then 'taken'
        when de.status = 'skipped' then 'skipped'
        when z.planlanan <= now()  then 'not_confirmed'
        else 'upcoming'
      end as status,
      case
        when de.status = 'taken'   then 'Doz onaylandı'
        when de.status = 'skipped' then 'Atlandı olarak işaretlendi'
        when z.planlanan <= now()  then 'Alımı onaylanmadı'
        else 'Henüz saati gelmedi'
      end as status_label
  ) d
  where pm.patient_id = p_patient_id
    and pm.active
    and (pm.created_at <= z.planlanan or de.id is not null)
  order by pm.scheduled_time, p.display_name, pm.id;
end;
$$;

comment on function public.patient_daily_summary(uuid, date) is
  '#102: hastanın günlük doz özeti (yalnız hasta ve aktif bağlantılı yakın; izinsize 42501)';

revoke all on function public.patient_daily_summary(uuid, date) from public, anon;
grant execute on function public.patient_daily_summary(uuid, date) to authenticated;
