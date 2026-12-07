-- =============================================================================
-- CI TEST KATALOĞU — yalnızca CI'daki boş PostgreSQL için
-- =============================================================================
-- Gerçek TİTCK kataloğu repoya girmiyor (lisans, docs/12). Gerçek katalog isteyen
-- kural seed'leri ve testleri CI'da bu küçük katalogla çalışır.
--
-- * Ürünler KURGUSAL: barkodlar 99981 ile başlar, adlar "TEST ... (kurgusal)".
-- * Etken madde kayıtları, tek biçim (#63) sonrası gerçek katalogdaki adları,
--   ATC kodlarını ve id'leri taşır (tools/build_catalog.py çıktısıyla aynı);
--   seed'ler ve testler bu adlarla eşleştiği için gerçek katalogla aynı davranışı görürler.
--   etken_madde_tek_bicim.sql bu katalogda bir şey değiştirmez (silinecek eski kayıt yok).
-- * Kapsam: interaction_rules_kaynakli.sql (#53), interaction_rules_kaynakli_2.sql (#63)
--   ve testlerinin, ayrıca etken_madde_tek_bicim testinin ihtiyaç duyduğu maddeler ve ürünler.
--   Tek biçim testindeki gerçek kutuların kurgusal karşılıkları yanlarında not edildi.
--   Yeni bir kural seti eklenince buraya da eklenmeli.
-- * Tekrar çalıştırılabilir. Gerçek kataloğun yerini tutmaz: gerçek katalogla
--   kontrol ilac-dev'de yapılır.
--
-- !! Bu dosyayı gerçek bir Supabase projesinde çalıştırmayın. !!
-- =============================================================================

begin;

insert into public.ingredients (id, normalized_name, display_name, atc_codes, needs_review, review_reason) values
  ('1b074652-0538-5b99-8eb8-5c921b828650', 'allopurinol', 'allopurinol', '{M04AA01}'::text[], false, null),
  ('5bc7ce1c-5384-59ac-866d-b6a5f7f8482a', 'avanafil', 'avanafil', '{G04BE10}'::text[], false, null),
  ('ed3fc804-f568-546b-815d-2a47cf1d7811', 'azatioprin', 'azatioprin', '{L04AX01}'::text[], false, null),
  ('41f63a6b-e16d-50ec-a834-d775f88f2656', 'esomeprazol', 'esomeprazol', '{A02BC05,N03AX16}'::text[], false, null),
  ('1bce4bda-07ae-566c-acfb-5d849c76e7a9', 'essitalopram', 'essitalopram', '{N06AB10}'::text[], false, null),
  ('bd9b06b5-37c4-5158-8249-e0ae1486b48e', 'fluoksetin', 'fluoksetin', '{N06AB03}'::text[], false, null),
  ('f40edbc1-87b1-529f-8c1a-92ac70c9e8b0', 'flurbiprofen', 'flurbiprofen', '{M01AE09,M02AA19,R02AX01}'::text[], false, null),
  ('5a9db7fc-e150-5c1e-b62e-a96ac53a22ea', 'fluvoksamin', 'fluvoksamin', '{N06AB08}'::text[], false, null),
  ('3ca20bd4-7c15-56e7-82ee-5e7bc6237b82', 'gemfibrozil', 'gemfibrozil', '{C10AB04}'::text[], false, null),
  ('7a67adae-a9d6-585f-b747-861203223b4d', 'gliseril trinitrat', 'gliseril trinitrat', '{C01DA02,C05AE01}'::text[], false, null),
  ('5bbdfea7-0963-5556-81f5-ea0980a83a23', 'itrakonazol', 'itrakonazol', '{J02AC02}'::text[], false, null),
  ('ba6ba148-6d1a-5d3d-a071-cc5186f856d4', 'izosorbid dinitrat', 'izosorbid dinitrat', '{C01DA08}'::text[], false, null),
  ('e75ba321-b563-5423-81bd-f574dc6e5275', 'izosorbid mononitrat', 'izosorbid mononitrat', '{C01DA14}'::text[], false, null),
  ('e2972d53-01fa-5e41-b6df-0a01371c1227', 'klaritromisin', 'klaritromisin', '{J01FA09}'::text[], false, null),
  ('ee56ba04-3528-5a93-be8f-998ed8d27bea', 'klopidogrel', 'klopidogrel', '{B01AC04}'::text[], false, null),
  ('9ff46087-56a4-5f4a-a871-baa0969979ad', 'klorheksidin', 'klorheksidin', '{}'::text[], false, null),
  ('5d21139a-3fb7-5c24-8404-c7f57224cffb', 'kolsisin', 'kolşisin', '{M04AC01}'::text[], false, null),
  ('4ef7e442-dc2e-5c99-af54-79bf5814373c', 'linezolid', 'linezolid', '{J01XX08}'::text[], false, null),
  ('c53322c9-e2af-561a-bf2a-558feffcdcbc', 'lovastatin', 'lovastatin', '{C10AA02}'::text[], false, null),
  ('ddee65e7-e69f-53f9-9722-c2fabf212d3e', 'mefenamic acid', 'mefenamic acid', '{M01AG01,N02AX02}'::text[], false, null),
  ('d3e51c67-4946-55a2-a0e7-b8bee2f5d5a9', 'metotreksat', 'metotreksat', '{L01BA01,L04AX03}'::text[], false, null),
  ('b58bc180-0eee-50b2-8ef2-9ec77eb1f7f0', 'moklobemid', 'moklobemid', '{N06AG02}'::text[], false, null),
  ('afae9ff2-9ce2-5b51-b26c-e608f8967024', 'omeprazol', 'omeprazol', '{A02BC01}'::text[], false, null),
  ('17e773b2-6605-5cce-9a20-ff7f58270cb5', 'ornidazol', 'ornidazol', '{G01AF06,J01XD03,P01AB03}'::text[], false, null),
  ('9d855987-31f6-502b-b076-bc76cb1a9b7e', 'pantoprazol', 'pantoprazol sodyum seskihidrat', '{A02BC02}'::text[], false, null),
  ('42efef4e-82be-54b7-af52-bf674312838e', 'parasetamol', 'parasetamol', '{N02BE01,N02BE51}'::text[], false, null),
  ('a7d16dcd-a6ff-52e6-a27c-c2e36cff109b', 'rasajilin', 'rasajilin', '{N04BD02}'::text[], false, null),
  ('96276f33-feae-554b-a657-9832eda23dd2', 'riosiguat', 'riosiguat', '{C02KX05}'::text[], false, null),
  ('1ed7baa2-068b-5963-9830-6e12b1b2006f', 'siklosporin', 'siklosporin', '{L04AD01,S01XA18}'::text[], false, null),
  ('33407345-8ad8-5fac-a362-282ceb83a2cd', 'sildenafil', 'sildenafil', '{G04BE03}'::text[], false, null),
  ('0abbdc90-f583-5bee-8720-74e17681eeb1', 'simvastatin', 'simvastatin', '{C10AA01}'::text[], false, null),
  ('f05c6f07-ce13-5eae-9db3-70cbceb39147', 'siprofloksasin', 'siprofloksasin', '{J01MA02,S01AE03,S02AA15}'::text[], false, null),
  ('8a4ef600-e774-52e3-8316-5d826b5b8919', 'siprofloksasin hidraklorur', 'siprofloksasin hidraklorür', '{S01AE03}'::text[], false, null),
  ('f3880335-018b-50d4-8e2f-cddfbbecdc1b', 'sulfametoksazol', 'sülfametoksazol', '{}'::text[], false, null),
  ('15c0e7f3-2190-5a09-8510-be70ad5b5756', 'tadalafil', 'tadalafil', '{G04BE08}'::text[], false, null),
  ('4426f570-e226-5ae7-a8a7-94d885a48af9', 'tamoksifen', 'tamoksifen', '{L02BA01}'::text[], false, null),
  ('bb275269-c164-5c1f-a584-52ef90a32344', 'teofilin', 'teofilin', '{R03DA04}'::text[], false, null),
  ('7d819b99-d115-5ccc-8815-90f24bbdd4ee', 'tizanidin', 'tizanidin', '{M03BX02}'::text[], false, null),
  ('dc2b2bc4-23d3-5d10-9973-ee9f1f4085b6', 'tramadol', 'tramadol', '{N02AX02}'::text[], false, null),
  ('24fbeffb-4cc5-5034-bb5f-ec213dadca31', 'trimetoprim', 'trimetoprim', '{}'::text[], false, null),
  ('f53b040b-b420-5ff6-a38a-d8c8049aa953', 'vardenafil', 'vardenafil', '{G04BE09}'::text[], false, null)
on conflict (id) do nothing;

insert into public.products (gtin, display_name, atc_code, license_status, is_demo, data_source) values
  ('99981000000013', 'TEST Simvastatin 20 mg (kurgusal)', 'C10AA01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000020', 'TEST Klaritromisin 500 mg (kurgusal)', 'J01FA09', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: KLAMAXIN 500 yerine
  ('99981000000037', 'TEST İzosorbid mononitrat 20 mg (kurgusal)', 'C01DA14', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000044', 'TEST Sildenafil 50 mg (kurgusal)', 'G04BE03', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000051', 'TEST Metotreksat 2.5 mg (kurgusal)', 'L04AX03', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000068', 'TEST Sülfametoksazol + trimetoprim (kurgusal)', 'J01EE01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000075', 'TEST Tizanidin 4 mg (kurgusal)', 'M03BX02', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000082', 'TEST Ornidazol + siprofloksasin (kurgusal)', 'J01RA12', 'askıda', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000099', 'TEST Kolşisin 0.5 mg (kurgusal)', 'M04AC01', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: KOLSIN 0.5 yerine
  ('99981000000105', 'TEST Parasetamol 500 mg (kurgusal)', 'N02BE01', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: PAROL yerine
  ('99981000000112', 'TEST Klopidogrel 75 mg (kurgusal)', 'B01AC04', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: LOPİGROL 75 yerine
  ('99981000000129', 'TEST Omeprazol 20 mg (kurgusal)', 'A02BC01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000136', 'TEST Pantoprazol 40 mg (kurgusal)', 'A02BC02', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000143', 'TEST Fluoksetin 20 mg (kurgusal)', 'N06AB03', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000150', 'TEST Linezolid 600 mg (kurgusal)', 'J01XX08', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000167', 'TEST Rasajilin 1 mg (kurgusal)', 'N04BD02', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000174', 'TEST Tramadol 50 mg (kurgusal)', 'N02AX02', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000181', 'TEST Azatioprin 50 mg (kurgusal)', 'L04AX01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000198', 'TEST Allopurinol 300 mg (kurgusal)', 'M04AA01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000204', 'TEST Teofilin 200 mg (kurgusal)', 'R03DA04', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000211', 'TEST Siprofloksasin 500 mg (kurgusal)', 'J01MA02', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000228', 'TEST Riosiguat 1 mg (kurgusal)', 'C02KX05', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000235', 'TEST Flurbiprofen + klorheksidin pastil (kurgusal)', 'R02AX01', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: KLORHEX PLUS yerine
  ('99981000000242', 'TEST Tamoksifen 10 mg (kurgusal)', 'L02BA01', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: TAMOXIFEN 10 MG yerine
  ('99981000000259', 'TEST Essitalopram 10 mg (kurgusal)', 'N06AB10', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: CITOLES 10 MG yerine
  ('99981000000266', 'TEST Klaritromisin 250 mg (kurgusal)', 'J01FA09', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: KLAROLİD 250 yerine
  ('99981000000273', 'TEST Kolşisin 1 mg (kurgusal)', 'M04AC01', 'aktif', false, 'CI test kataloğu (kurgusal)'),  -- tek biçim testi: Colxeris yerine
  ('99981000000280', 'TEST Klopidogrel 300 mg (kurgusal)', 'B01AC04', 'aktif', false, 'CI test kataloğu (kurgusal)')  -- tek biçim testi: PLAVIDOL 75 yerine
on conflict (gtin) do nothing;

insert into public.product_ingredients (product_gtin, ingredient_id) values
  ('99981000000013', '0abbdc90-f583-5bee-8720-74e17681eeb1'),  -- simvastatin
  ('99981000000020', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),  -- klaritromisin
  ('99981000000037', 'e75ba321-b563-5423-81bd-f574dc6e5275'),  -- izosorbid mononitrat
  ('99981000000044', '33407345-8ad8-5fac-a362-282ceb83a2cd'),  -- sildenafil
  ('99981000000051', 'd3e51c67-4946-55a2-a0e7-b8bee2f5d5a9'),  -- metotreksat
  ('99981000000068', 'f3880335-018b-50d4-8e2f-cddfbbecdc1b'),  -- sulfametoksazol
  ('99981000000068', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),  -- trimetoprim
  ('99981000000075', '7d819b99-d115-5ccc-8815-90f24bbdd4ee'),  -- tizanidin
  ('99981000000082', '17e773b2-6605-5cce-9a20-ff7f58270cb5'),  -- ornidazol
  ('99981000000082', 'f05c6f07-ce13-5eae-9db3-70cbceb39147'),  -- siprofloksasin
  ('99981000000099', '5d21139a-3fb7-5c24-8404-c7f57224cffb'),  -- kolsisin
  ('99981000000105', '42efef4e-82be-54b7-af52-bf674312838e'),  -- parasetamol
  ('99981000000112', 'ee56ba04-3528-5a93-be8f-998ed8d27bea'),  -- klopidogrel
  ('99981000000129', 'afae9ff2-9ce2-5b51-b26c-e608f8967024'),  -- omeprazol
  ('99981000000136', '9d855987-31f6-502b-b076-bc76cb1a9b7e'),  -- pantoprazol
  ('99981000000143', 'bd9b06b5-37c4-5158-8249-e0ae1486b48e'),  -- fluoksetin
  ('99981000000150', '4ef7e442-dc2e-5c99-af54-79bf5814373c'),  -- linezolid
  ('99981000000167', 'a7d16dcd-a6ff-52e6-a27c-c2e36cff109b'),  -- rasajilin
  ('99981000000174', 'dc2b2bc4-23d3-5d10-9973-ee9f1f4085b6'),  -- tramadol
  ('99981000000181', 'ed3fc804-f568-546b-815d-2a47cf1d7811'),  -- azatioprin
  ('99981000000198', '1b074652-0538-5b99-8eb8-5c921b828650'),  -- allopurinol
  ('99981000000204', 'bb275269-c164-5c1f-a584-52ef90a32344'),  -- teofilin
  ('99981000000211', 'f05c6f07-ce13-5eae-9db3-70cbceb39147'),  -- siprofloksasin
  ('99981000000228', '96276f33-feae-554b-a657-9832eda23dd2'),  -- riosiguat
  ('99981000000235', 'f40edbc1-87b1-529f-8c1a-92ac70c9e8b0'),  -- flurbiprofen
  ('99981000000235', '9ff46087-56a4-5f4a-a871-baa0969979ad'),  -- klorheksidin
  ('99981000000242', '4426f570-e226-5ae7-a8a7-94d885a48af9'),  -- tamoksifen
  ('99981000000259', '1bce4bda-07ae-566c-acfb-5d849c76e7a9'),  -- essitalopram
  ('99981000000266', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),  -- klaritromisin
  ('99981000000273', '5d21139a-3fb7-5c24-8404-c7f57224cffb'),  -- kolsisin
  ('99981000000280', 'ee56ba04-3528-5a93-be8f-998ed8d27bea')  -- klopidogrel
on conflict do nothing;

commit;
