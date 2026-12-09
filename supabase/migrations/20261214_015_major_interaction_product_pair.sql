-- 015 — Ciddi etkileşim olayı: hasta + ürün çifti başına tek kayıt (#62 çoklu doz, #112)
--
-- Neden?
--   007'deki record_major_interaction_alerts() olayı İLAÇ SATIRI çifti başına yazıyordu:
--     major_interaction:<küçük ilaç satırı id>:<büyük ilaç satırı id>
--   #112 ile aynı ürünün 1–3 doz saati ayrı patient_medications satırları olarak (aynı hasta,
--   aynı product_gtin, farklı scheduled_time) tek bir çok satırlı INSERT ile eklenir. Eski
--   anahtarla:
--   1) Listede Y varken X üç doz saatiyle eklenince aynı ürün çifti için her yakına 3 olay
--      (Y'nin de 3 satırı varsa 9) yazılıyordu; her olay 014 ile ayrı bir FCM bildirimi olur.
--   2) "diger" aynı ürünün kardeş satırı olabiliyordu (yalnız diger.id <> new.id). İki etken
--      maddesi arasında major kural olan bir ürün kendisiyle olay üretebilirdi.
--
-- Ne değişti? (yalnız bu fonksiyon; tetikleyici trg_major_interaction_alerts aynen kalır)
--   * Anahtar hasta + ürün çifti:
--       major_interaction:<hasta id>:<küçük GTIN>:<büyük GTIN>
--   * Aynı ürünün satırları birbirine karşı denenmez: diger.product_gtin <> new.product_gtin
--   * distinct on (cl.caregiver_id, diger.product_gtin): bir çalıştırmada new.patient_id ve
--     new.product_gtin sabit olduğundan anahtarı yalnız diger.product_gtin belirler; böylece
--     tek bir INSERT aynı (yakın, anahtar) çiftini iki kez önermez ve ON CONFLICT "cannot
--     affect row a second time" hatası vermez.
--   * Eşleşme kuralları değişmedi (check_drug_risk() ile aynı): ürünlerin bütün etken
--     maddeleri, yalnız is_verified ve demo olmayan kurallar, şiddet yalnız 'major', demo
--     ürünler hariç, yalnız aktif yakın bağlantıları; metin DEMO etiketli ve aynı.
--
-- Davranış değişikliği (ekip onayı gerekiyor):
--   Eskiden bir ürün pasif yapılıp listeye YENİ bir satır olarak yeniden eklenince aynı çift
--   için yeni olay yazılıyordu. Artık yazılmaz: yakına aynı hasta için aynı ürün çifti bir kez
--   bildirilir. (Pasif satırı yeniden etkin yapmak zaten 007'de de tekrar yazmıyordu.)
--
-- Bilinen sınır (eski satırlar):
--   Bu migration'dan önce yazılmış olaylar eski satır çifti anahtarlarını korur, yeniden
--   yazılmaz. Bu yüzden 015'ten önce olay yazılmış bir çift için, sonradan bir satır eklenir
--   ya da pasif satır yeniden etkin yapılırsa yeni anahtarla BİR KEZ daha olay yazılabilir.
--
-- event_key'i ayrıştıran yer yok: Flutter (lib/services/alert_service.dart) anahtarı yalnız
-- hasta + event_key eşitliğiyle tekilleştirmek için kullanır; 014 (alert_deliveries) ve
-- send-alert-push anahtara bakmaz. unconfirmed_dose anahtarı değişmedi.
--
-- Tekrar çalıştırılabilir (create or replace). Önkoşul: 007 uygulanmış olmalı.
-- Olay sözleşmesi ve geri alma: docs/27_SUNUCU_OLAY_KAYDI.md
-- Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır.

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
  select distinct on (cl.caregiver_id, diger.product_gtin)
    new.patient_id,
    cl.caregiver_id,
    'major_interaction',
    format('DEMO · Ciddi etkileşim kaydı: %s listeye eklendi. Listedeki %s ile birlikte '
           'kullanımı kaynakta ciddi etkileşim olarak geçiyor. Eczacınıza veya hekiminize danışın.',
           p_yeni.display_name, p_diger.display_name),
    'major_interaction:' || new.patient_id::text
      || ':' || least(new.product_gtin, diger.product_gtin)
      || ':' || greatest(new.product_gtin, diger.product_gtin)
  from public.products p_yeni
  join public.product_ingredients pi_yeni on pi_yeni.product_gtin = p_yeni.gtin
  join public.patient_medications diger
    on diger.patient_id = new.patient_id and diger.active and diger.id <> new.id
   and diger.product_gtin <> new.product_gtin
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
  order by cl.caregiver_id, diger.product_gtin, diger.id
  on conflict (caregiver_id, event_key) do nothing;

  return null;
end;
$$;

revoke all on function public.record_major_interaction_alerts() from public, anon, authenticated;
