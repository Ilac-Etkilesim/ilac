-- Kaynaklı ilk etkileşim kuralları (Issue #53)
-- 001 + 002 uygulanmış ve gerçek TİTCK kataloğu yüklü bir veritabanında çalışır.
-- Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır. Tekrar çalıştırılabilir:
-- aynı çift zaten varsa günceller, ikinci kez eklemez.
--
-- 10 ilaç çifti (K01–K10), hepsi ABD FDA onaylı prospektüslerde açıkça yazan
-- birlikte kullanım uyarılarına dayanıyor. Prospektüs metni kopyalanmadı;
-- açıklamalar bizim kısa Türkçe özetimiz, link ve bölüm source_reference'ta.
-- Ayrıntı ve eksik veri kuralları: docs/12, "5. İlk kaynaklı kural seti".
--
-- Etken maddeler katalogdan ATC koduyla bulunuyor. ATC'si boş olan kayıtlar
-- (ör. "trimetoprim") ad listesiyle ekleniyor. Listede tek biçim (#63) öncesi adlar da
-- duruyor, böylece dosya etken_madde_tek_bicim.sql uygulanmış ya da uygulanmamış
-- veritabanında aynı kuralları üretir. Bir çift, katalogdaki yazım
-- farkları kadar satır üretir (ör. "klaritromisin" ve "clarithromycin").
--   * needs_review kayıtları (kategori adları) ve demo maddeler bağlanmaz.
--   * Bir tarafın katalogda karşılığı yoksa o çift için satır oluşmaz;
--     dosyanın sonundaki rapor o kodu 0 satırla gösterir.
--   * is_verified = true burada "kaynakta birebir yazıyor, kaynak ve kontrol
--     tarihi kayıtlı" demek; klinik onay değil. Açıklamalar tedavi önerisi
--     vermez, hepsi hekime/eczacıya yönlendirir.

begin;

create temp table _kural (
  kod              text primary key,
  a_atc            text[] not null default '{}',
  a_ad             text[] not null default '{}',
  b_atc            text[] not null default '{}',
  b_ad             text[] not null default '{}',
  severity         text   not null,
  explanation      text   not null,
  source_name      text   not null,
  source_reference text   not null
) on commit drop;

insert into _kural (kod, a_atc, a_ad, b_atc, b_ad, severity, explanation, source_name, source_reference) values
('K01', '{C10AA01}', '{}', '{J01FA09}', '{klaritromisilin}', 'major',
 'Klaritromisin simvastatinin vücuttan atılmasını yavaşlatır; kandaki simvastatin düzeyi yükselir ve ciddi kas hasarı (rabdomiyoliz) riski artar. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ZOCOR (simvastatin) ABD prospektüsü, FDA, rev. 08/2023',
 '[#53 K01] https://www.accessdata.fda.gov/drugsatfda_docs/label/2023/019766s104lbl.pdf · Bölüm 4 (Kontrendikasyonlar), Bölüm 7.1 Tablo 2'),

('K02', '{C10AA01}', '{}', '{J02AC02}', '{}', 'major',
 'İtrakonazol simvastatinin vücuttan atılmasını yavaşlatır; kandaki simvastatin düzeyi yükselir ve ciddi kas hasarı (rabdomiyoliz) riski artar. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ZOCOR (simvastatin) ABD prospektüsü, FDA, rev. 08/2023',
 '[#53 K02] https://www.accessdata.fda.gov/drugsatfda_docs/label/2023/019766s104lbl.pdf · Bölüm 4 (Kontrendikasyonlar), Bölüm 7.1 Tablo 2'),

('K03', '{G04BE03}', '{}', '{C01DA02,C01DA08,C01DA14}', '{}', 'major',
 'Sildenafil, nitrat grubu ilaçların (nitrogliserin, izosorbid) tansiyon düşürücü etkisini artırır; tansiyon tehlikeli düzeyde düşebilir. Kaynak prospektüste nitratlarla her türlü birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'VIAGRA (sildenafil) ABD prospektüsü, FDA, rev. 12/2017',
 '[#53 K03] https://www.accessdata.fda.gov/drugsatfda_docs/label/2017/020895s048lbl.pdf · Bölüm 4.1 (Nitratlar)'),

('K04', '{G04BE08}', '{}', '{C01DA02,C01DA08,C01DA14}', '{}', 'major',
 'Tadalafil, nitrat grubu ilaçların (nitrogliserin, izosorbid) tansiyon düşürücü etkisini artırır; tansiyon tehlikeli düzeyde düşebilir. Kaynak prospektüste nitratlarla her türlü birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'CIALIS (tadalafil) ABD prospektüsü, FDA (2016 sürümü)',
 '[#53 K04] https://www.accessdata.fda.gov/drugsatfda_docs/label/2016/021368s027lbl.pdf · Bölüm 4.1 (Nitratlar)'),

('K05', '{G04BE09}', '{}', '{C01DA02,C01DA08,C01DA14}', '{}', 'major',
 'Vardenafil, nitrat grubu ilaçların (nitrogliserin, izosorbid) tansiyon düşürücü etkisini artırır; tansiyon tehlikeli düzeyde düşebilir. Kaynak prospektüste nitratlarla birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'LEVITRA (vardenafil) ABD prospektüsü, DailyMed, rev. 11/2018',
 '[#53 K05] https://dailymed.nlm.nih.gov/dailymed/drugInfo.cfm?setid=a01def95-c0ef-43b9-bd9e-5565b2385ad3 · Bölüm 4.1 (Nitratlar)'),

('K06', '{G04BE10}', '{}', '{C01DA02,C01DA08,C01DA14}', '{}', 'major',
 'Avanafil, nitrat grubu ilaçların (nitrogliserin, izosorbid) tansiyon düşürücü etkisini artırır; tansiyon tehlikeli düzeyde düşebilir. Kaynak prospektüste nitratlarla her türlü birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'STENDRA (avanafil) ABD prospektüsü, FDA, rev. 09/2015',
 '[#53 K06] https://www.accessdata.fda.gov/drugsatfda_docs/label/2015/202276s013lbl.pdf · Bölüm 4.1 (Nitratlar)'),

('K07', '{M03BX02}', '{}', '{J01MA02}', '{ornidazol siprofloksasin}', 'major',
 'Siprofloksasin tizanidinin kandaki düzeyini birkaç kat artırır; belirgin tansiyon düşüklüğü ve aşırı uyku hali görülebilir. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ZANAFLEX (tizanidin) ABD prospektüsü, FDA, rev. 11/2024',
 '[#53 K07] https://www.accessdata.fda.gov/drugsatfda_docs/label/2025/020397Orig1s029%2C021447Orig1s017lbl.pdf · Bölüm 4, 7.1, 12.3'),

('K08', '{M03BX02}', '{}', '{N06AB08}', '{}', 'major',
 'Fluvoksamin tizanidinin kandaki düzeyini çok belirgin artırır; belirgin tansiyon düşüklüğü ve aşırı uyku hali görülebilir. Kaynak prospektüste bu birlikte kullanım kontrendike olarak geçer. Hekiminize veya eczacınıza danışın.',
 'ZANAFLEX (tizanidin) ABD prospektüsü, FDA, rev. 11/2024',
 '[#53 K08] https://www.accessdata.fda.gov/drugsatfda_docs/label/2025/020397Orig1s029%2C021447Orig1s017lbl.pdf · Bölüm 4, 7.1, 12.3'),

('K09', '{M04AC01}', '{}', '{J01FA09}', '{klaritromisilin}', 'major',
 'Klaritromisin kolşisinin vücuttan atılmasını azaltır; kolşisin zehirlenmesi gelişebilir, ölümle sonuçlanan vakalar bildirilmiştir. Kaynak prospektüste böbrek veya karaciğer yetmezliği olanlarda kontrendike, diğer hastalarda doz ayarı gerektiren bir birlikte kullanım olarak geçer. Hekiminize veya eczacınıza danışın.',
 'COLCRYS (kolşisin) ABD prospektüsü, FDA, rev. 12/2015',
 '[#53 K09] https://www.accessdata.fda.gov/drugsatfda_docs/label/2019/022352s022lbl.pdf · Bölüm 4 (Kontrendikasyonlar), Bölüm 7 Tablo 1'),

('K10', '{L01BA01,L04AX03}', '{}', '{J01EE01}', '{trimethoprim,trimetoprim}', 'major',
 'Trimetoprim (sülfametoksazol-trimetoprim kombinasyonları dahil) metotreksatın kemik iliğini baskılayıcı etkisini artırabilir; ciddi ve ölümcül olabilen kan hücresi düşüklüğü bildirilmiştir. Kaynakta bu birlikte kullanımdan kaçınılması önerilir. Hekiminize veya eczacınıza danışın.',
 'BACTRIM (sülfametoksazol-trimetoprim) ABD prospektüsü, FDA, rev. 02/2025; Medsafe Prescriber Update 43(1), Mart 2022',
 '[#53 K10] https://www.accessdata.fda.gov/drugsatfda_docs/label/2025/017560s047lbl.pdf · İlaç etkileşimleri Tablo 1 (Methotrexate) · ek: https://www.medsafe.govt.nz/profs/PUArticles/March2022/Bone-marrow-suppression-methotrexate-and-trimethoprim-or-co-trimoxazole.html');

-- Her kuralın iki tarafı için katalogdaki etken madde kayıtları
create temp table _eslesme on commit drop as
select k.kod, t.taraf, i.id as ingredient_id
from _kural k
cross join lateral (values ('a', k.a_atc, k.a_ad), ('b', k.b_atc, k.b_ad)) as t(taraf, atc, ad)
join public.ingredients i
  on i.atc_codes && t.atc or i.normalized_name = any (t.ad)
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
-- Başka bir kaynaktan gelmiş aynı çifte dokunma; yalnız bu dosyanın satırlarını güncelle
where public.interaction_rules.source_reference like '[#53 K%';

commit;

-- Rapor: her kod için kaç kural satırı var? 0 ise o çiftin bir tarafı katalogda yok.
select k.kod, count(r.id) as kural_satiri, min(r.source_name) as kaynak
from (values ('K01'), ('K02'), ('K03'), ('K04'), ('K05'),
             ('K06'), ('K07'), ('K08'), ('K09'), ('K10')) as k(kod)
left join public.interaction_rules r
  on r.source_reference like '[#53 ' || k.kod || ']%'
group by k.kod
order by k.kod;
