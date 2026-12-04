-- =============================================================================
-- CI TEST KATALOĞU — yalnızca CI'daki boş PostgreSQL için
-- =============================================================================
-- Gerçek TİTCK kataloğu repoya girmiyor (lisans, docs/12). Gerçek katalog isteyen
-- kural seed'leri ve testleri CI'da bu küçük katalogla çalışır.
--
-- * Ürünler KURGUSAL: barkodlar 99981 ile başlar, adlar "TEST ... (kurgusal)".
-- * Etken madde kayıtları gerçek katalogdaki adları, ATC kodlarını ve id'leri
--   taşır (tools/build_catalog.py çıktısıyla aynı); seed'ler ve testler bu adlarla
--   eşleştiği için gerçek katalogla aynı davranışı görürler.
-- * Kapsam: interaction_rules_kaynakli.sql (#53) ve testinin ihtiyaç duyduğu
--   maddeler ve ürünler. Yeni bir kural seti eklenince buraya da eklenmeli.
-- * Tekrar çalıştırılabilir. Gerçek kataloğun yerini tutmaz: gerçek katalogla
--   kontrol ilac-dev'de yapılır.
--
-- !! Bu dosyayı gerçek bir Supabase projesinde çalıştırmayın. !!
-- =============================================================================

begin;

insert into public.ingredients (id, normalized_name, display_name, atc_codes, needs_review, review_reason) values
  ('0abbdc90-f583-5bee-8720-74e17681eeb1', 'simvastatin', 'simvastatin', '{C10AA01}'::text[], false, null),
  ('e2972d53-01fa-5e41-b6df-0a01371c1227', 'klaritromisin', 'klaritromisin', '{J01FA09}'::text[], false, null),
  ('5bbdfea7-0963-5556-81f5-ea0980a83a23', 'itrakonazol', 'itrakonazol', '{J02AC02}'::text[], false, null),
  ('33407345-8ad8-5fac-a362-282ceb83a2cd', 'sildenafil', 'sildenafil sitrat', '{G04BE03}'::text[], false, null),
  ('15c0e7f3-2190-5a09-8510-be70ad5b5756', 'tadalafil', 'tadalafil', '{G04BE08}'::text[], false, null),
  ('f53b040b-b420-5ff6-a38a-d8c8049aa953', 'vardenafil', 'vardenafil hidroklorür trihidrat', '{G04BE09}'::text[], false, null),
  ('5bc7ce1c-5384-59ac-866d-b6a5f7f8482a', 'avanafil', 'avanafil', '{G04BE10}'::text[], false, null),
  ('7a67adae-a9d6-585f-b747-861203223b4d', 'gliseril trinitrat', 'gliseril trinitrat', '{C01DA02,C05AE01}'::text[], false, null),
  ('89bb8a9e-87db-57be-9bfd-71a7af17f344', 'isosorbide mononitrate', 'isosorbide mononitrate', '{C01DA14}'::text[], false, null),
  ('3e540d37-78f7-5268-9ef7-477eb325c012', 'isosorbide dinitrate', 'isosorbide dinitrate', '{C01DA08}'::text[], false, null),
  ('7d819b99-d115-5ccc-8815-90f24bbdd4ee', 'tizanidin', 'tizanidin', '{M03BX02}'::text[], false, null),
  ('f05c6f07-ce13-5eae-9db3-70cbceb39147', 'siprofloksasin', 'siprofloksasin', '{J01MA02,S01AE03,S02AA15}'::text[], false, null),
  ('8a4ef600-e774-52e3-8316-5d826b5b8919', 'siprofloksasin hidraklorur', 'siprofloksasin hidraklorür', '{S01AE03}'::text[], false, null),
  ('a887978b-07a0-5aff-b742-8788c7e1e1f7', 'ornidazol siprofloksasin', 'ornidazol-siprofloksasin hcl', '{J01RA12}'::text[], false, null),
  ('5a9db7fc-e150-5c1e-b62e-a96ac53a22ea', 'fluvoksamin', 'fluvoksamin maleat', '{N06AB08}'::text[], false, null),
  ('5d21139a-3fb7-5c24-8404-c7f57224cffb', 'kolsisin', 'kolşisin', '{M04AC01}'::text[], false, null),
  ('d3e51c67-4946-55a2-a0e7-b8bee2f5d5a9', 'metotreksat', 'metotreksat disodyum', '{L01BA01,L04AX03}'::text[], false, null),
  ('24fbeffb-4cc5-5034-bb5f-ec213dadca31', 'trimethoprim', 'trimethoprim', '{}'::text[], false, null),
  ('00a92129-9c9b-5083-8295-392bdf2003f4', 'sulfamethoxazole', 'sulfamethoxazole', '{}'::text[], false, null),
  ('42efef4e-82be-54b7-af52-bf674312838e', 'parasetamol', 'parasetamol', '{N02BE01,N02BE51}'::text[], false, null)
on conflict (id) do nothing;

insert into public.products (gtin, display_name, atc_code, license_status, is_demo, data_source) values
  ('99981000000013', 'TEST Simvastatin 20 mg (kurgusal)', 'C10AA01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000020', 'TEST Klaritromisin 500 mg (kurgusal)', 'J01FA09', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000037', 'TEST İzosorbid mononitrat 20 mg (kurgusal)', 'C01DA14', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000044', 'TEST Sildenafil 50 mg (kurgusal)', 'G04BE03', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000051', 'TEST Metotreksat 2.5 mg (kurgusal)', 'L04AX03', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000068', 'TEST Sülfametoksazol + trimetoprim (kurgusal)', 'J01EE01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000075', 'TEST Tizanidin 4 mg (kurgusal)', 'M03BX02', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000082', 'TEST Ornidazol + siprofloksasin (kurgusal)', 'J01RA12', 'askıda', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000099', 'TEST Kolşisin 0.5 mg (kurgusal)', 'M04AC01', 'aktif', false, 'CI test kataloğu (kurgusal)'),
  ('99981000000105', 'TEST Parasetamol 500 mg (kurgusal)', 'N02BE01', 'aktif', false, 'CI test kataloğu (kurgusal)')
on conflict (gtin) do nothing;

insert into public.product_ingredients (product_gtin, ingredient_id) values
  ('99981000000013', '0abbdc90-f583-5bee-8720-74e17681eeb1'),  -- simvastatin
  ('99981000000020', 'e2972d53-01fa-5e41-b6df-0a01371c1227'),  -- klaritromisin
  ('99981000000037', '89bb8a9e-87db-57be-9bfd-71a7af17f344'),  -- isosorbide mononitrate
  ('99981000000044', '33407345-8ad8-5fac-a362-282ceb83a2cd'),  -- sildenafil
  ('99981000000051', 'd3e51c67-4946-55a2-a0e7-b8bee2f5d5a9'),  -- metotreksat
  ('99981000000068', '00a92129-9c9b-5083-8295-392bdf2003f4'),  -- sulfamethoxazole
  ('99981000000068', '24fbeffb-4cc5-5034-bb5f-ec213dadca31'),  -- trimethoprim
  ('99981000000075', '7d819b99-d115-5ccc-8815-90f24bbdd4ee'),  -- tizanidin
  ('99981000000082', 'a887978b-07a0-5aff-b742-8788c7e1e1f7'),  -- ornidazol siprofloksasin
  ('99981000000099', '5d21139a-3fb7-5c24-8404-c7f57224cffb'),  -- kolsisin
  ('99981000000105', '42efef4e-82be-54b7-af52-bf674312838e')  -- parasetamol
on conflict do nothing;

commit;
