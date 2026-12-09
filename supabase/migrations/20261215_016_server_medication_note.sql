-- 016 — İlaç notunu sunucu üretir (#131), ciddi etkileşimde de kalıcı not (#130)
--
-- Neden?
--   012'den beri patient_medications.pharmacist_note'u istemci yazıyordu ve UPDATE yetkisi
--   olmadığı için yanlış bir not bir daha düzeltilemiyordu (#131). Not, hastaya ve aktif
--   yakınlara gösterildiği hâlde kaynağı uygulamanın o anki sürümüydü.
--   Ayrıca istemci notu "risk değerlendirilemedi" durumunda yazıp ciddi etkileşimde
--   yazmıyordu (#130). check_drug_risk() kural bulamadığında not_evaluated döndüğü için
--   kuralı olmayan sıradan her ilaçta kalıcı not çıkıyor, ciddi etkileşimde hiç kalmıyordu.
--
-- Ne değişti?
--   * BEFORE INSERT tetikleyicisi (trg_server_medication_note) notu her yeni satırda
--     sunucuda yeniden hesaplar. İstemcinin gönderdiği pharmacist_note yok sayılır; bu
--     yüzden yanlış bir not artık hiç oluşamaz. Eski APK'lar sütunu göndermeye devam
--     edebilsin diye 012'deki INSERT yetkisi kaldırılmadı.
--   * Not, check_drug_risk() ile aynı kurallarla, hasta id'si satırdan alınarak üretilir:
--       1. DEMO ürün, etken maddesi kayıtlı olmayan ürün
--          → "Etkileşim kontrolü tamamlanamadı" notu
--       2. Hastanın aktif, DEMO olmayan başka bir ürünüyle doğrulanmış, DEMO olmayan
--          major kural → "Ciddi etkileşim kaydı" notu (diğer ürünün adıyla)
--       3. Aynı etken madde (needs_review maddeler hariç) → "Aynı etken madde" notu
--       4. Ürünün etken maddelerinden biri needs_review → "tamamlanamadı" notu
--       5. Hiçbiri → not yok (NULL). Kural bulunmaması güvenlik kanıtı değildir; bunu
--          ekleme anındaki diyalog söylemeye devam eder, ama her sıradan ilaçta kalıcı
--          uyarı bırakılmaz.
--     moderate ve minor kurallar kalıcı not üretmez; yalnızca ekleme diyaloğunda görünür.
--   * Aynı ürünün satırları birbirine karşı denenmez (product_gtin <> yeni ürün). Çoklu
--     doz saatinde (#112) aynı INSERT'in önceki satırları BEFORE tetikleyicisine görünür;
--     bu koşul olmasa 2. ve 3. satır kendi kardeşleriyle "aynı etken madde" notu alırdı.
--     015'teki ciddi etkileşim olayı da aynı kuralı kullanıyor.
--   * Not üretimi hata verirse ilaç ekleme engellenmez; satır "tamamlanamadı" notuyla
--     yazılır ve hata WARNING olarak Postgres loguna düşer.
--
-- Mevcut satırlar değişmez: 016'dan önce istemcinin yazdığı notlar olduğu gibi kalır.
-- ilac-dev'de yeniden hesaplamak ayrı bir karar ve ayrı bir betiktir (docs/39).
--
-- Tekrar çalıştırılabilir (create or replace, drop trigger if exists).
-- Önkoşul: 001, 002, 012. Sözleşme ve geri alma: docs/39_SUNUCU_ILAC_NOTU.md

create or replace function public.medication_note_for(p_patient_id uuid, p_gtin text)
returns text
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_tamamlanamadi constant text :=
    'DEMO · Etkileşim kontrolü tamamlanamadı. Eczacınıza danışın. '
    'Bu kayıt, ilacın güvenli olduğu anlamına gelmez.';
  v_urun public.products%rowtype;
  v_maddeler uuid[];
  v_inceleme boolean;
  v_ciddi_urun text;
  v_ayni record;
begin
  select * into v_urun from public.products where gtin = p_gtin;
  if not found or v_urun.is_demo then
    return v_tamamlanamadi;
  end if;

  select array_agg(pi.ingredient_id), coalesce(bool_or(i.needs_review), false)
    into v_maddeler, v_inceleme
    from public.product_ingredients pi
    join public.ingredients i on i.id = pi.ingredient_id
   where pi.product_gtin = p_gtin;

  if v_maddeler is null then
    return v_tamamlanamadi;
  end if;

  -- Ciddi etkileşim: aday ürünün her etken maddesi × listedeki diğer ürünlerin her etken maddesi
  select p.display_name
    into v_ciddi_urun
    from public.patient_medications pm
    join public.products p on p.gtin = pm.product_gtin
    join public.product_ingredients pi on pi.product_gtin = pm.product_gtin
    join public.interaction_rules r
      on (r.ingredient_a_id = pi.ingredient_id and r.ingredient_b_id = any(v_maddeler))
      or (r.ingredient_b_id = pi.ingredient_id and r.ingredient_a_id = any(v_maddeler))
   where pm.patient_id = p_patient_id
     and pm.active
     and pm.product_gtin <> p_gtin
     and not p.is_demo
     and r.severity = 'major'
     and r.is_verified
     and not r.is_demo
   order by p.display_name
   limit 1;

  if v_ciddi_urun is not null then
    return left(format(
      'DEMO · Ciddi etkileşim kaydı: listedeki %s ile birlikte kullanımı kaynakta ciddi '
      'etkileşim olarak geçiyor. Eczacınıza veya hekiminize danışın.',
      v_ciddi_urun), 500);
  end if;

  -- Aynı etken madde (needs_review maddeler hariç; check_drug_risk ile aynı)
  select coalesce(i.display_name, i.normalized_name) as madde, p.display_name as urun
    into v_ayni
    from public.patient_medications pm
    join public.products p on p.gtin = pm.product_gtin
    join public.product_ingredients pi on pi.product_gtin = pm.product_gtin
    join public.ingredients i on i.id = pi.ingredient_id
   where pm.patient_id = p_patient_id
     and pm.active
     and pm.product_gtin <> p_gtin
     and not p.is_demo
     and pi.ingredient_id = any(v_maddeler)
     and not i.needs_review
   order by p.display_name
   limit 1;

  if v_ayni.urun is not null then
    return left(format(
      'DEMO · Aynı etken madde: %s, listedeki %s içinde de var. Eczacınıza danışın.',
      v_ayni.madde, v_ayni.urun), 500);
  end if;

  if v_inceleme then
    return v_tamamlanamadi;
  end if;

  return null;
end;
$$;

comment on function public.medication_note_for(uuid, text) is
  'İlaç eklenirken kalıcı notu üretir (016). check_drug_risk ile aynı kurallar; '
  'yalnızca tetikleyici ve sunucu kullanır.';

create or replace function public.set_server_medication_note()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    new.pharmacist_note := public.medication_note_for(new.patient_id, new.product_gtin);
  exception when others then
    -- Not üretilemedi diye ilaç eklemesi engellenmez; hata loga düşer.
    raise warning 'medication_note_for hata verdi (urun %): % %',
      new.product_gtin, sqlstate, sqlerrm;
    new.pharmacist_note :=
      'DEMO · Etkileşim kontrolü tamamlanamadı. Eczacınıza danışın. '
      'Bu kayıt, ilacın güvenli olduğu anlamına gelmez.';
  end;
  return new;
end;
$$;

drop trigger if exists trg_server_medication_note on public.patient_medications;
create trigger trg_server_medication_note
  before insert on public.patient_medications
  for each row
  execute function public.set_server_medication_note();

revoke all on function public.medication_note_for(uuid, text) from public, anon, authenticated;
revoke all on function public.set_server_medication_note() from public, anon, authenticated;

comment on column public.patient_medications.pharmacist_note is
  'Sunucunun ilaç eklenirken ürettiği kalıcı not (016): ciddi etkileşim, aynı etken madde '
  'veya tamamlanamayan kontrol. Kural bulunmayan ilaçta boştur. İstemcinin gönderdiği '
  'değer yok sayılır; eski sürümler için INSERT yetkisi korunur.';
