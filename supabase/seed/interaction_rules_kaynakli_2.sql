-- Kaynaklı etkileşim kuralları, ikinci set (Issue #63)
-- interaction_rules_kaynakli.sql'in (#53, K01–K10) devamı: 14 yeni çift, K11–K24.
-- İlk sete dokunmaz; yalnız "[#63 K..]" ile başlayan satırları ekler/günceller.
-- 001 + 002 uygulanmış ve gerçek TİTCK kataloğu yüklü bir veritabanında çalışır.
-- Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır. Tekrar çalıştırılabilir.
--
-- İlk setten farkı: etken maddeler ATC koduyla değil, katalogdaki adların açık
-- listesiyle bulunuyor. Sebep: bazı kayıtlarda ATC kodu yanlış madde üzerinde
-- (ör. tramadol ATC'si N02AX02 "mefenamic acid" kaydında da var). Ad listesi
-- incelemede tek tek görülebiliyor; katalogda adı değişen bir madde olursa
-- sondaki rapor ve test bunu gösteriyor.
--
-- Kaynak politikası ve eksik veri kuralları ilk setle aynı (docs/12, bölüm 5).

begin;

create temp table _kural (
  kod              text primary key,
  a_ad             text[] not null,
  b_ad             text[] not null,
  severity         text   not null,
  explanation      text   not null,
  source_name      text   not null,
  source_reference text   not null
) on commit drop;

insert into _kural (kod, a_ad, b_ad, severity, explanation, source_name, source_reference) values
('K11', '{klopidogrel,"klopidogrel bisulfat"}', '{omeprazol}', 'moderate',
 'Omeprazol klopidogrelin vücutta etkin hâle geçmesini azaltır; klopidogrelin pıhtı önleyici etkisi belirgin düşebilir. Kaynak prospektüste bu birlikte kullanımdan kaçınılması önerilir. Hekiminize veya eczacınıza danışın.',
 'PLAVIX (klopidogrel) ABD prospektüsü, FDA, rev. 05/2019',
 '[#63 K11] https://www.accessdata.fda.gov/drugsatfda_docs/label/2019/020839s072lbl.pdf · Bölüm 5.1, 7.1'),

('K12', '{klopidogrel,"klopidogrel bisulfat"}', '{esomeprazol,"esomeprazol sodyu"}', 'moderate',
 'Esomeprazol klopidogrelin vücutta etkin hâle geçmesini azaltır; klopidogrelin pıhtı önleyici etkisi belirgin düşebilir. Kaynak prospektüste bu birlikte kullanımdan kaçınılması önerilir. Hekiminize veya eczacınıza danışın.',
 'PLAVIX (klopidogrel) ABD prospektüsü, FDA, rev. 05/2019',
 '[#63 K12] https://www.accessdata.fda.gov/drugsatfda_docs/label/2019/020839s072lbl.pdf · Bölüm 5.1, 7.1'),

('K13', '{fluoksetin}', '{moclobemid}', 'major',
 'Fluoksetin ile moklobemid (bir MAO inhibitörü) birlikte kullanıldığında serotonin sendromu riski artar. Kaynak prospektüste bu birlikte kullanım, fluoksetin bırakıldıktan sonraki 5 hafta da dahil, kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'PROZAC (fluoksetin) ABD prospektüsü, FDA, rev. 08/2023',
 '[#63 K13] https://www.accessdata.fda.gov/drugsatfda_docs/label/2023/018936%20s112lbl.pdf · Bölüm 4.1'),

('K14', '{fluoksetin}', '{linezolid}', 'major',
 'Linezolid MAO inhibitörü gibi de etki eder; fluoksetinle birlikte serotonin sendromu riski artar. Kaynak prospektüste linezolid kullanan hastada fluoksetine başlanması kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'PROZAC (fluoksetin) ABD prospektüsü, FDA, rev. 08/2023',
 '[#63 K14] https://www.accessdata.fda.gov/drugsatfda_docs/label/2023/018936%20s112lbl.pdf · Bölüm 4.1'),

('K15', '{rasajilin}', '{tramadol,tramadolhidroklorur}', 'major',
 'Rasajilin ile tramadol birlikte kullanıldığında serotonin sendromu riski vardır. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer; rasajilin bırakıldıktan sonra da en az 14 gün beklenmesi istenir. Hekiminize veya eczacınıza danışın.',
 'Rasajilin tablet ABD prospektüsü (Mylan), DailyMed, rev. 04/2022',
 '[#63 K15] https://dailymed.nlm.nih.gov/dailymed/drugInfo.cfm?setid=212ec349-2fbb-43dc-9dd1-745efddb52fa · Bölüm 4'),

('K16', '{azathioprine}', '{allopurinol}', 'major',
 'Allopurinol azatioprinin vücutta parçalanmasını engeller; azatioprin düzeyi yükselir ve kemik iliği baskılanması gibi ciddi yan etki riski artar. Kaynak prospektüste doz ayarı gerektiren bir birlikte kullanım olarak geçer. Hekiminize veya eczacınıza danışın.',
 'IMURAN (azatioprin) ABD prospektüsü, FDA, rev. 07/2024',
 '[#63 K16] https://www.accessdata.fda.gov/drugsatfda_docs/label/2024/017391s018lbl.pdf · Precautions: Drug Interactions'),

('K17', '{simvastatin}', '{ciclosporin,siklosporin}', 'major',
 'Siklosporin simvastatinin kandaki düzeyini yükseltir; ciddi kas hasarı (rabdomiyoliz) riski artar. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ZOCOR (simvastatin) ABD prospektüsü, FDA, rev. 08/2023',
 '[#63 K17] https://www.accessdata.fda.gov/drugsatfda_docs/label/2023/019766s104lbl.pdf · Bölüm 4 (Kontrendikasyonlar)'),

('K18', '{simvastatin}', '{gemfibrozil}', 'major',
 'Gemfibrozil ile simvastatin birlikte kullanıldığında ciddi kas hasarı (miyopati, rabdomiyoliz) riski artar. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ZOCOR (simvastatin) ABD prospektüsü, FDA, rev. 08/2023',
 '[#63 K18] https://www.accessdata.fda.gov/drugsatfda_docs/label/2023/019766s104lbl.pdf · Bölüm 4 (Kontrendikasyonlar)'),

('K19', '{lovastatin}', '{klaritromisin,clarithromycin,"klaritromisin laktobiyonat",klaritromisilin}', 'major',
 'Klaritromisin lovastatinin vücuttan atılmasını yavaşlatır; kandaki lovastatin düzeyi yükselir ve ciddi kas hasarı (rabdomiyoliz) riski artar. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'Lovastatin tablet ABD prospektüsü, DailyMed, rev. 10/2025',
 '[#63 K19] https://dailymed.nlm.nih.gov/dailymed/drugInfo.cfm?setid=06b8c398-ce2e-42c1-b1a8-73cc59a080db · Bölüm 4'),

('K20', '{lovastatin}', '{itrakonazol}', 'major',
 'İtrakonazol lovastatinin vücuttan atılmasını yavaşlatır; kandaki lovastatin düzeyi yükselir ve ciddi kas hasarı (rabdomiyoliz) riski artar. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'Lovastatin tablet ABD prospektüsü, DailyMed, rev. 10/2025',
 '[#63 K20] https://dailymed.nlm.nih.gov/dailymed/drugInfo.cfm?setid=06b8c398-ce2e-42c1-b1a8-73cc59a080db · Bölüm 4'),

('K21', '{siprofloksasin,"ornidazol siprofloksasin"}', '{theophylline,"teofilin anhidrat"}', 'major',
 'Siprofloksasin teofilinin kandaki düzeyini yükseltir; ciddi ve ölümcül tepkiler bildirilmiştir. Kaynak prospektüste bu birlikte kullanımdan kaçınılması önerilir. Hekiminize veya eczacınıza danışın.',
 'CIPRO (siprofloksasin) ABD prospektüsü, FDA, rev. 07/2016',
 '[#63 K21] https://www.accessdata.fda.gov/drugsatfda_docs/Label/2016/019537s086lbl.pdf · Bölüm 5.9, 7'),

('K22', '{kolsisin,colchicine}', '{ciclosporin,siklosporin}', 'major',
 'Siklosporin kolşisinin vücuttan atılmasını azaltır; kolşisin zehirlenmesi gelişebilir. Kaynak prospektüste böbrek veya karaciğer yetmezliği olanlarda kontrendike, diğer hastalarda doz ayarı gerektiren bir birlikte kullanım olarak geçer. Hekiminize veya eczacınıza danışın.',
 'COLCRYS (kolşisin) ABD prospektüsü, FDA, rev. 12/2015',
 '[#63 K22] https://www.accessdata.fda.gov/drugsatfda_docs/label/2019/022352s022lbl.pdf · Bölüm 4 (Kontrendikasyonlar), Bölüm 7'),

('K23', '{riociguat}', '{sildenafil}', 'major',
 'Riosiguat ile sildenafil birlikte kullanıldığında tansiyon tehlikeli düzeyde düşebilir. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ADEMPAS (riosiguat) ABD prospektüsü, FDA, rev. 09/2021',
 '[#63 K23] https://www.accessdata.fda.gov/drugsatfda_docs/label/2021/204819s015lbl.pdf · Bölüm 4.3, 7.1'),

('K24', '{riociguat}', '{tadalafil}', 'major',
 'Riosiguat ile tadalafil birlikte kullanıldığında tansiyon tehlikeli düzeyde düşebilir. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ADEMPAS (riosiguat) ABD prospektüsü, FDA, rev. 09/2021',
 '[#63 K24] https://www.accessdata.fda.gov/drugsatfda_docs/label/2021/204819s015lbl.pdf · Bölüm 4.3, 7.1');

-- Her kuralın iki tarafı için katalogdaki etken madde kayıtları (yalnız ad listesi)
create temp table _eslesme on commit drop as
select k.kod, t.taraf, i.id as ingredient_id
from _kural k
cross join lateral (values ('a', k.a_ad), ('b', k.b_ad)) as t(taraf, ad)
join public.ingredients i on i.normalized_name = any (t.ad)
where not i.needs_review
  and not exists (
    select 1
    from public.products p
    left join public.product_ingredients pi on pi.product_gtin = p.gtin
    where p.is_demo and (p.ingredient_id = i.id or pi.ingredient_id = i.id)
  );

insert into public.interaction_rules
  (ingredient_a_id, ingredient_b_id, severity, explanation,
   source_name, source_reference, verified_on, is_verified, is_demo)
select distinct on (least(a.ingredient_id, b.ingredient_id), greatest(a.ingredient_id, b.ingredient_id))
  least(a.ingredient_id, b.ingredient_id),
  greatest(a.ingredient_id, b.ingredient_id),
  k.severity, k.explanation, k.source_name, k.source_reference,
  date '2026-12-04', true, false
from _kural k
join _eslesme a on a.kod = k.kod and a.taraf = 'a'
join _eslesme b on b.kod = k.kod and b.taraf = 'b'
where a.ingredient_id <> b.ingredient_id
order by least(a.ingredient_id, b.ingredient_id), greatest(a.ingredient_id, b.ingredient_id), k.kod
on conflict (ingredient_a_id, ingredient_b_id) do update set
  severity         = excluded.severity,
  explanation      = excluded.explanation,
  source_name      = excluded.source_name,
  source_reference = excluded.source_reference,
  verified_on      = excluded.verified_on,
  is_verified      = excluded.is_verified,
  is_demo          = false
-- İlk sete (#53) ve başka kaynaklara dokunma; yalnız bu dosyanın satırlarını güncelle
where public.interaction_rules.source_reference like '[#63 K%';

-- Rapor: her kodun iki tarafında kaç ad bulundu, kaç kural satırı oluştu.
-- Bir tarafta bulunan ad sayısı listedekinden azsa katalogda o ad değişmiş demektir.
select k.kod,
       (select count(*) from _eslesme e where e.kod = k.kod and e.taraf = 'a') || '/' || cardinality(k.a_ad) as a_bulunan,
       (select count(*) from _eslesme e where e.kod = k.kod and e.taraf = 'b') || '/' || cardinality(k.b_ad) as b_bulunan,
       (select count(*) from public.interaction_rules r
         where r.source_reference like '[#63 ' || k.kod || ']%') as kural_satiri,
       k.source_name as kaynak
from _kural k
order by k.kod;

commit;
