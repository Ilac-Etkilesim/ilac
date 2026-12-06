-- 007 — Yakına bildirilecek sunucu olayları (Issue #71, S7-02)
--
-- alerts tablosuna iki tür olay yazılır:
--   major_interaction : hasta listesine bir ilaç ekleyince (ya da pasif ilacı yeniden etkin
--                       yapınca), listedeki başka bir ilaçla doğrulanmış, kaynaklı ve
--                       şiddeti 'major' olan bir kural varsa
--   unconfirmed_dose  : planlanan saatten bekleme süresi kadar sonra o günün dozu için
--                       'taken' kaydı yoksa (doz onayı henüz kaydedilmedi)
--
-- * Olay, hastanın AKTİF bağlantılı her yakını için ayrı satırdır (alerts.caregiver_id
--   zorunlu, okuma politikası alerts_read buna göre). Aktif yakını olmayan hasta için
--   satır yazılmaz. Bekleyen ya da iptal edilmiş bağlantıya olay gitmez.
-- * Tekillik: yeni event_key sütunu + unique (caregiver_id, event_key). Aynı olay aynı
--   yakına ikinci kez yazılmaz; fonksiyonlar tekrar tekrar çalıştırılabilir.
--     major_interaction:<küçük ilaç satırı id>:<büyük ilaç satırı id>
--     unconfirmed_dose:<ilaç satırı id>:<gün>
-- * Metinler DEMO etiketli; tedavi talimatı yok. Doz onayının yokluğu ilacın alınıp
--   alınmadığına dair bir sonuç olarak yazılmaz (CLAUDE.md).
-- * Onaylanmayan doz kontrolünün zamanlanması ve olay erişim yetkileri #72'de (Metehan);
--   bu dosya yalnızca kontrol fonksiyonunu ekler, zamanlamaz.
--
-- Olay sözleşmesi, kararlar ve geri alma: docs/27_SUNUCU_OLAY_KAYDI.md
-- Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır. 001, 002 ve confirm_dose'dan sonra.

-- ---------------------------------------------------------------------------
-- 1) alerts: olay anahtarı ve tekillik
-- ---------------------------------------------------------------------------
-- Varsayılan değer: anahtarsız yazılan satır (önceden var olan ya da elle eklenen deneme
-- olayı) kendine özgü bir anahtar alır, tekilleştirmeye girmez.
alter table public.alerts
  add column if not exists event_key text not null default ('elle:' || gen_random_uuid()::text);

create unique index if not exists alerts_caregiver_event_unique
  on public.alerts(caregiver_id, event_key);

comment on column public.alerts.event_key is
  '#71: olayın kimliği; aynı olay her yakın için aynı anahtarla bir kez yazılır';

-- ---------------------------------------------------------------------------
-- 2) Ciddi etkileşim olayı: patient_medications ekleme / yeniden etkinleştirme
-- ---------------------------------------------------------------------------
-- check_drug_risk() ile aynı eşleşme: ürünlerin bütün etken maddeleri, yalnız
-- is_verified ve demo olmayan kurallar, demo ürünler hariç. Şiddet: yalnız 'major'.
-- security definer: hasta alerts'e yazamaz ve interaction_rules'u okuyamaz; olayı
-- tetikleyici sunucu adına yazar. Çağıranın verisiyle değil, NEW satırıyla çalışır.
create or replace function public.record_major_interaction_alerts()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not new.active then
    return null;
  end if;
  -- Güncellemede yalnız pasif → aktif geçişi yeni bir ekleme sayılır
  if tg_op = 'UPDATE' and old.active then
    return null;
  end if;

  insert into public.alerts (patient_id, caregiver_id, kind, safe_message, event_key)
  select distinct on (cl.caregiver_id, diger.id)
    new.patient_id,
    cl.caregiver_id,
    'major_interaction',
    format('DEMO · Ciddi etkileşim kaydı: %s listeye eklendi. Listedeki %s ile birlikte '
           'kullanımı kaynakta ciddi etkileşim olarak geçiyor. Eczacınıza veya hekiminize danışın.',
           p_yeni.display_name, p_diger.display_name),
    'major_interaction:' || least(new.id, diger.id)::text || ':' || greatest(new.id, diger.id)::text
  from public.products p_yeni
  join public.product_ingredients pi_yeni on pi_yeni.product_gtin = p_yeni.gtin
  join public.patient_medications diger
    on diger.patient_id = new.patient_id and diger.active and diger.id <> new.id
  join public.products p_diger on p_diger.gtin = diger.product_gtin and not p_diger.is_demo
  join public.product_ingredients pi_diger on pi_diger.product_gtin = diger.product_gtin
  join public.interaction_rules r
    on r.ingredient_a_id = least(pi_yeni.ingredient_id, pi_diger.ingredient_id)
   and r.ingredient_b_id = greatest(pi_yeni.ingredient_id, pi_diger.ingredient_id)
  join public.caregiver_links cl
    on cl.patient_id = new.patient_id and cl.status = 'active'
  where p_yeni.gtin = new.product_gtin
    and not p_yeni.is_demo
    and r.severity = 'major' and r.is_verified and not r.is_demo
  order by cl.caregiver_id, diger.id
  on conflict (caregiver_id, event_key) do nothing;

  return null;
end;
$$;

revoke all on function public.record_major_interaction_alerts() from public, anon, authenticated;

drop trigger if exists trg_major_interaction_alerts on public.patient_medications;
create trigger trg_major_interaction_alerts
after insert or update of active on public.patient_medications
for each row execute function public.record_major_interaction_alerts();

-- ---------------------------------------------------------------------------
-- 3) Onaylanmayan doz olayı: zamanlanmış görevle çağrılacak kontrol (#72)
-- ---------------------------------------------------------------------------
-- Bir doz = (ilaç satırı, gün); planlanan an = o gün scheduled_time, Türkiye saati.
-- Planlanan an + p_grace geçmiş, son tarihi bugüne düşen ve o gün için 'taken' kaydı
-- olmayan dozlar için olay yazar. 'skipped' da onay sayılmaz. Gece yarısını geçen son
-- tarihler (ör. 23:30 dozu) ertesi gün yakalanır; daha eski günlere geri dönülmez.
-- İlaç planlanan andan sonra eklendiyse o günün dozu sayılmaz.
-- p_now yalnızca testlerde zamanı sabitlemek için; normal çağrıda verilmez.
-- Dönüş: yazılan olay satırı sayısı.
create or replace function public.record_unconfirmed_dose_alerts(
  p_grace interval default interval '60 minutes',
  p_now timestamptz default now()
)
returns integer
language plpgsql
volatile
security invoker
set search_path = public, pg_temp
as $$
declare
  v_bugun date := (p_now at time zone 'Europe/Istanbul')::date;
  v_bugun_basi timestamptz := v_bugun::timestamp at time zone 'Europe/Istanbul';
  v_sayi integer;
begin
  if p_grace is null or p_grace < interval '0 minutes' then
    raise exception using
      errcode = '22023',
      message = 'bekleme_suresi_gecersiz',
      detail  = 'Bekleme süresi boş ya da negatif olamaz.';
  end if;

  insert into public.alerts (patient_id, caregiver_id, kind, safe_message, event_key)
  select
    d.patient_id,
    cl.caregiver_id,
    'unconfirmed_dose',
    format('DEMO · Doz onayı henüz kaydedilmedi: %s (%s), planlanan saat %s. '
           'Bu kayıt yalnızca uygulamada onay verilmediğini gösterir.',
           d.urun, d.dose_label, to_char(d.scheduled_time, 'HH24:MI')),
    'unconfirmed_dose:' || d.pm_id::text || ':' || d.gun::text
  from (
    select pm.id as pm_id, pm.patient_id, pm.dose_label, pm.scheduled_time, pm.created_at,
           p.display_name as urun, g.gun,
           (g.gun + pm.scheduled_time) at time zone 'Europe/Istanbul' as planlanan
    from public.patient_medications pm
    join public.products p on p.gtin = pm.product_gtin
    cross join (values (v_bugun - 1), (v_bugun)) as g(gun)
    where pm.active
  ) d
  join public.caregiver_links cl
    on cl.patient_id = d.patient_id and cl.status = 'active'
  where d.planlanan + p_grace <= p_now
    and d.planlanan + p_grace >= v_bugun_basi
    and d.created_at <= d.planlanan
    and not exists (
      select 1 from public.dose_events de
      where de.patient_medication_id = d.pm_id
        and de.scheduled_date = d.gun
        and de.status = 'taken'
    )
  on conflict (caregiver_id, event_key) do nothing;

  get diagnostics v_sayi = row_count;
  return v_sayi;
end;
$$;

comment on function public.record_unconfirmed_dose_alerts(interval, timestamptz) is
  '#71: bekleme süresi dolan ve onayı olmayan dozlar için aktif yakınlara olay yazar (tekrar çalıştırılabilir)';

-- İstemci çağıramaz; zamanlanmış görev (postgres) ya da sunucu tarafı (service_role) çağırır.
revoke all on function public.record_unconfirmed_dose_alerts(interval, timestamptz) from public, anon, authenticated;
grant execute on function public.record_unconfirmed_dose_alerts(interval, timestamptz) to service_role;
