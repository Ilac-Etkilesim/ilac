-- Etken madde adlarını tek biçime getirme: canlı veritabanı geçişi (Issue #63)
-- tools/build_catalog.py'deki ESANLAM / BOLUNECEK / TEK_BICIM listelerinin canlıdaki karşılığı.
-- Kapsam yalnızca etkileşim kurallarındaki (K01–K24) maddeler ve denenen kutular.
-- Bu dosya, 16.10.2026 TİTCK listesinden eski ve yeni betikle üretilen CSV'lerin farkıdır:
-- bu dosyadan sonra veritabanı, yeni CSV'lerle sıfırdan yüklenmiş haliyle aynıdır.
--
-- Ne değişir:
--   * 20 ikiz/birleşik kayıt silinir, 6 kanonik kayıt eklenir, 10 kaydın adı tek biçime gelir
--   * 197 ürünün etken madde bağlantısı kanonik kayda taşınır (ürünler ve barkodlar değişmez)
--   * patient_medications ürüne (GTIN) bağlı olduğu için hasta listeleri etkilenmez
--
-- Sıra: önce bu dosya, sonra interaction_rules_kaynakli.sql (#53) ve interaction_rules_kaynakli_2.sql (#63).
-- Bu iki kural dosyası daha önce çalıştırıldıysa silinecek kayıtlara bağlı satırları burada silinir;
-- dosya sonunda onları yeniden çalıştırmak gerekir. Başka bir kaynaktan gelen kural silinecek bir
-- kayda bağlıysa betik hiçbir şey değiştirmeden durur.
-- Tekrar çalıştırılabilir. Canlıya (ilac-dev) yalnızca ekip onayıyla uygulanır.

begin;

create temp table _silinecek (id uuid primary key) on commit drop;
insert into _silinecek (id) values
  ('5b1c2987-1baf-59d2-a1dc-43ef0afc5346'),  -- azathioprine
  ('b6227341-0cde-5596-925b-ed58004b4940'),  -- ciclosporin
  ('a7b62c12-7fc2-5956-ae21-c021738ee0d7'),  -- clarithromycin
  ('4c909157-fec5-5a9e-b5f9-27987417cfec'),  -- colchicine
  ('e861b66a-3e26-5045-a126-ce8889bf3f81'),  -- esomeprazol sodyu
  ('3e540d37-78f7-5268-9ef7-477eb325c012'),  -- isosorbide dinitrate
  ('89bb8a9e-87db-57be-9bfd-71a7af17f344'),  -- isosorbide mononitrate
  ('b29ce926-5a22-5925-9e25-20c433a68bfa'),  -- isosorbitdinitrat
  ('79d71f0f-34cc-50f4-a632-ba8f6c1240c6'),  -- klaritromisilin
  ('2ad49223-ddd9-50d6-866d-ed33d4495c99'),  -- klaritromisin laktobiyonat
  ('4781cf7c-8ece-5f21-a97b-0db8b035d8aa'),  -- klopidogrel bisulfat
  ('ebdb5e2b-6c82-52e6-aac9-2c59e20c409e'),  -- moclobemid
  ('960ab329-2cd7-52e6-830b-867617d6401d'),  -- nitrogliserin
  ('a887978b-07a0-5aff-b742-8788c7e1e1f7'),  -- ornidazol siprofloksasin
  ('9233a241-587a-56b2-9674-ef2ab90a5ca0'),  -- riociguat
  ('00a92129-9c9b-5083-8295-392bdf2003f4'),  -- sulfamethoxazole
  ('40e8fe19-28fa-56ac-9210-9f29180dd77b'),  -- sulfametoksazol trimetoprim
  ('3e9e6f69-722b-5732-83f6-e2870e3fcfca'),  -- teofilin anhidrat
  ('c8a0f80b-24c5-53cb-8894-9acc3cb26dfe'),  -- theophylline
  ('a502b5e9-4bde-50cc-bfd3-011fd5fb3a5c');  -- tramadolhidroklorur

-- 0) Kural kontrolü: silinecek kayıtlara bağlı kural var mı?
do $$ begin
  if exists (select 1 from public.interaction_rules r join _silinecek s on s.id in (r.ingredient_a_id, r.ingredient_b_id)
             where r.source_reference not like '[#53 K%' and r.source_reference not like '[#63 K%') then
    raise exception 'Silinecek bir etken madde kaydına #53/#63 dışından bir kural bağlı; geçiş durduruldu.';
  end if;
end $$;

-- #53/#63 kurallarından silinecek kayıtlara bağlı olanlar: kural dosyaları yeniden çalıştırılınca geri gelir
delete from public.interaction_rules r using _silinecek s
where s.id in (r.ingredient_a_id, r.ingredient_b_id)
  and (r.source_reference like '[#53 K%' or r.source_reference like '[#63 K%');

-- 1) Kanonik kayıtlar: ekle ya da tek biçime getir
insert into public.ingredients (id, normalized_name, display_name, atc_codes, needs_review, review_reason) values
  ('ed3fc804-f568-546b-815d-2a47cf1d7811', 'azatioprin', 'azatioprin', '{L04AX01}'::text[], false, null),
  ('41f63a6b-e16d-50ec-a834-d775f88f2656', 'esomeprazol', 'esomeprazol', '{A02BC05,N03AX16}'::text[], false, null),
  ('1bce4bda-07ae-566c-acfb-5d849c76e7a9', 'essitalopram', 'essitalopram', '{N06AB10}'::text[], false, null),
  ('5a9db7fc-e150-5c1e-b62e-a96ac53a22ea', 'fluvoksamin', 'fluvoksamin', '{N06AB08}'::text[], false, null),
  ('ba6ba148-6d1a-5d3d-a071-cc5186f856d4', 'izosorbid dinitrat', 'izosorbid dinitrat', '{C01DA08}'::text[], false, null),
  ('e75ba321-b563-5423-81bd-f574dc6e5275', 'izosorbid mononitrat', 'izosorbid mononitrat', '{C01DA14}'::text[], false, null),
  ('9ff46087-56a4-5f4a-a871-baa0969979ad', 'klorheksidin', 'klorheksidin', '{}'::text[], false, null),
  ('d3e51c67-4946-55a2-a0e7-b8bee2f5d5a9', 'metotreksat', 'metotreksat', '{L01BA01,L04AX03}'::text[], false, null),
  ('b58bc180-0eee-50b2-8ef2-9ec77eb1f7f0', 'moklobemid', 'moklobemid', '{N06AG02}'::text[], false, null),
  ('a7d16dcd-a6ff-52e6-a27c-c2e36cff109b', 'rasajilin', 'rasajilin', '{N04BD02}'::text[], false, null),
  ('96276f33-feae-554b-a657-9832eda23dd2', 'riosiguat', 'riosiguat', '{C02KX05}'::text[], false, null),
  ('33407345-8ad8-5fac-a362-282ceb83a2cd', 'sildenafil', 'sildenafil', '{G04BE03}'::text[], false, null),
  ('4426f570-e226-5ae7-a8a7-94d885a48af9', 'tamoksifen', 'tamoksifen', '{L02BA01}'::text[], false, null),
  ('bb275269-c164-5c1f-a584-52ef90a32344', 'teofilin', 'teofilin', '{R03DA04}'::text[], false, null),
  ('24fbeffb-4cc5-5034-bb5f-ec213dadca31', 'trimetoprim', 'trimetoprim', '{}'::text[], false, null),
  ('f53b040b-b420-5ff6-a38a-d8c8049aa953', 'vardenafil', 'vardenafil', '{G04BE09}'::text[], false, null)
on conflict (id) do update set
  normalized_name = excluded.normalized_name,
  display_name    = excluded.display_name,
  atc_codes       = excluded.atc_codes,
  needs_review    = excluded.needs_review,
  review_reason   = excluded.review_reason;

-- 2) Bağlantısı değişen ürünler: bağlantılarını yeni CSV'deki haliyle yeniden yaz
create temp table _bag (product_gtin text, ingredient_id uuid) on commit drop;
insert into _bag (product_gtin, ingredient_id) values
  ('08680199090499', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08680199090505', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08680222790242', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08680760090309', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08680760090316', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08680760092723', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092730', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092747', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092754', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092761', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092792', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092808', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092815', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092822', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680760092839', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08680859090081', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08680859090098', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08681756071098', '55f00b08-f35c-5aad-9342-26dd34684d37'),
  ('08681756071098', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08681756071104', '55f00b08-f35c-5aad-9342-26dd34684d37'),
  ('08681756071104', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08681756071111', '55f00b08-f35c-5aad-9342-26dd34684d37'),
  ('08681756071111', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08681756071128', '55f00b08-f35c-5aad-9342-26dd34684d37'),
  ('08681756071128', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08682472440014', '41f63a6b-e16d-50ec-a834-d775f88f2656'),
  ('08684020726021', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726038', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726045', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726052', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726069', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726076', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726083', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726090', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726106', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08684020726113', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08697637691750', '49cb59ad-d961-5a62-8db6-8d60c6f76ac8'),
  ('08697637691750', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08697637691767', '49cb59ad-d961-5a62-8db6-8d60c6f76ac8'),
  ('08697637691767', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08697929021838', '62fa7e48-84be-5e5e-b32c-6f66399cc9b4'),
  ('08697929021838', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08697929021845', '62fa7e48-84be-5e5e-b32c-6f66399cc9b4'),
  ('08697929021845', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08697929021852', '62fa7e48-84be-5e5e-b32c-6f66399cc9b4'),
  ('08697929021852', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08697929021869', '62fa7e48-84be-5e5e-b32c-6f66399cc9b4'),
  ('08697929021869', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08697936093347', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08697936093354', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08698778090631', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699504190007', '1ed7baa2-068b-5963-9830-6e12b1b2006f'),
  ('08699504190052', '1ed7baa2-068b-5963-9830-6e12b1b2006f'),
  ('08699504590005', '1ed7baa2-068b-5963-9830-6e12b1b2006f'),
  ('08699504760057', '1ed7baa2-068b-5963-9830-6e12b1b2006f'),
  ('08699508010073', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699508010073', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699508010080', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699508010080', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699508090471', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699508120253', '5d21139a-3fb7-5c24-8404-c7f57224cffb'),
  ('08699508700028', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699508700028', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699517091162', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699517280856', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699517280900', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699525094582', 'b58bc180-0eee-50b2-8ef2-9ec77eb1f7f0'),
  ('08699525094599', 'b58bc180-0eee-50b2-8ef2-9ec77eb1f7f0'),
  ('08699525223630', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699525223630', 'e363e9f8-ac47-57cc-8711-ea8b78f3a979'),
  ('08699525223630', 'f1d489ec-5868-5ccb-93fe-3c679cdf54e1'),
  ('08699525223685', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699525223685', 'e363e9f8-ac47-57cc-8711-ea8b78f3a979'),
  ('08699525223685', 'f1d489ec-5868-5ccb-93fe-3c679cdf54e1'),
  ('08699531010040', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699531010040', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699531700354', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699531700354', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699540013100', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699540013117', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699540013124', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699540050105', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699540050112', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699540050204', '7a67adae-a9d6-585f-b747-861203223b4d'),
  ('08699540050259', '7a67adae-a9d6-585f-b747-861203223b4d'),
  ('08699540060104', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699540060111', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699540094055', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699540170308', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699540170407', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699540170506', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699540170803', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699540170858', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699543090283', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699543091228', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699543170015', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699543170022', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699543170039', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699543170046', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699546090198', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090204', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090211', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090228', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090235', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090242', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090266', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090273', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090280', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699546090297', '96276f33-feae-554b-a657-9832eda23dd2'),
  ('08699548030802', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699548030864', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699548031601', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699548090479', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699548270482', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699548280511', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699548281112', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699555010118', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699555010118', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699555010125', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699555010125', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699559090314', '5d21139a-3fb7-5c24-8404-c7f57224cffb'),
  ('08699559090499', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699569090304', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699569090311', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699569090557', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699569090564', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699569091523', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699569092452', '17e773b2-6605-5cce-9a20-ff7f58270cb5'),
  ('08699569092452', 'f05c6f07-ce13-5eae-9db3-70cbceb39147'),
  ('08699569092513', '17e773b2-6605-5cce-9a20-ff7f58270cb5'),
  ('08699569092513', 'f05c6f07-ce13-5eae-9db3-70cbceb39147'),
  ('08699578011819', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699578011826', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699578090111', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699578090135', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),
  ('08699578092412', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699578282417', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699578282424', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699578282431', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699578702625', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699578702625', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699580090161', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699580090178', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699580280029', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699580280036', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699587011039', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699587011046', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699587031150', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587031167', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587031341', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699587032454', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587032461', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587033550', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699587033802', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699587051134', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587052315', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587052391', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587171054', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699587172280', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699587172297', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699587172303', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699587592378', 'dc2b2bc4-23d3-5d10-9973-ee9f1f4085b6'),
  ('08699587751140', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699587752383', 'dc2b2bc4-23d3-5d10-9973-ee9f1f4085b6'),
  ('08699591010370', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699591010370', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699606693482', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699606693499', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699606693505', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699606693512', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699622090753', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699622090760', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699622280253', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699622280260', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699622280284', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699637171003', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699637171027', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699637171041', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699638012046', 'ed3fc804-f568-546b-815d-2a47cf1d7811'),
  ('08699638014224', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699638054213', 'ba6ba148-6d1a-5d3d-a071-cc5186f856d4'),
  ('08699638224418', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699638224418', 'e363e9f8-ac47-57cc-8711-ea8b78f3a979'),
  ('08699638224418', 'f1d489ec-5868-5ccb-93fe-3c679cdf54e1'),
  ('08699638224425', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699638224425', 'e363e9f8-ac47-57cc-8711-ea8b78f3a979'),
  ('08699638224425', 'f1d489ec-5868-5ccb-93fe-3c679cdf54e1'),
  ('08699671180023', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699694010031', 'ed3fc804-f568-546b-815d-2a47cf1d7811'),
  ('08699702196009', '1ed7baa2-068b-5963-9830-6e12b1b2006f'),
  ('08699702196016', '1ed7baa2-068b-5963-9830-6e12b1b2006f'),
  ('08699702196023', '1ed7baa2-068b-5963-9830-6e12b1b2006f'),
  ('08699717010048', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699717010048', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699717010055', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699717010055', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699717090125', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699717280144', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699717280151', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699717280168', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699717280182', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699717280205', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699717700055', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699717700055', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699788693041', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699788694123', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699788698121', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699788699043', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699788700015', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699788700015', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699804010012', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699804010012', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699804010029', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699804010029', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699804010036', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699804010036', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699804750048', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699804750048', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699809018785', 'e75ba321-b563-5423-81bd-f574dc6e5275'),
  ('08699824010092', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699824010092', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699824700108', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699824700108', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699828090090', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699828280026', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699828280057', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),
  ('08699828691150', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699828691167', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699828691174', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699828691181', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699828750116', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),
  ('08699828750116', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),
  ('08699844697037', '55f00b08-f35c-5aad-9342-26dd34684d37'),
  ('08699844697037', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699844697044', '55f00b08-f35c-5aad-9342-26dd34684d37'),
  ('08699844697044', 'bb275269-c164-5c1f-a584-52ef90a32344'),
  ('08699874080090', 'ed3fc804-f568-546b-815d-2a47cf1d7811'),
  ('08699874080106', 'ed3fc804-f568-546b-815d-2a47cf1d7811'),
  ('08699874080113', 'ed3fc804-f568-546b-815d-2a47cf1d7811');

delete from public.product_ingredients pi
where pi.product_gtin in (select product_gtin from _bag)
  and not exists (select 1 from _bag b where b.product_gtin = pi.product_gtin and b.ingredient_id = pi.ingredient_id);

insert into public.product_ingredients (product_gtin, ingredient_id)
select b.product_gtin, b.ingredient_id
from _bag b
join public.products p on p.gtin = b.product_gtin  -- katalogda olmayan ürün varsa atla
on conflict do nothing;

-- 3) Artık hiçbir ürüne bağlı olmayan ikiz/birleşik kayıtları sil
delete from public.ingredients i using _silinecek s
where i.id = s.id
  and not exists (select 1 from public.product_ingredients pi where pi.ingredient_id = i.id);

-- Rapor: ilk ikisi 0 olmalı. Üçüncüsü gerçek katalogda 0; CI'daki kurgusal test kataloğunda
-- bu ürünlerin hiçbiri olmadığı için hepsini sayar (beklenen durum).
select
  (select count(*) from public.ingredients i join _silinecek s on s.id = i.id) as kalan_ikiz_kayit,
  (select count(*) from _bag b
   where exists (select 1 from public.products p where p.gtin = b.product_gtin)
     and not exists (select 1 from public.product_ingredients pi
                     where pi.product_gtin = b.product_gtin and pi.ingredient_id = b.ingredient_id)) as eksik_baglanti,
  (select count(distinct b.product_gtin) from _bag b
   where not exists (select 1 from public.products p where p.gtin = b.product_gtin)) as katalogda_olmayan_urun;

commit;
