-- =============================================================================
-- ECZACI UYARISI TESTLERİ (Issue #62 / S5-03)
-- =============================================================================
-- 012_pharmacist_note ve 016_server_medication_note uygulandıktan sonra çalıştırılır.
-- 016'dan beri not sunucuda üretilir: istemcinin gönderdiği metin yok sayılır
-- (#131). Ayrıntılı senaryolar: server_medication_note.sql
-- Tüm test verileri kurgusaldır.
-- Test sonunda ROLLBACK ile bütün değişiklikler geri alınır.
-- =============================================================================

begin;

-- 0) Test verilerinin hazırlanması

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000062a1',
   'test-not-hasta-a@example.invalid'),
  ('00000000-0000-4000-8000-0000000062b1',
   'test-not-hasta-b@example.invalid');

insert into public.profiles (id, display_name) values
  ('00000000-0000-4000-8000-0000000062a1',
   'TEST Not Hasta A'),
  ('00000000-0000-4000-8000-0000000062b1',
   'TEST Not Hasta B')
on conflict (id) do update
set display_name = excluded.display_name;

insert into public.products (
  gtin, display_name, is_demo, data_source
)
values (
  '99980000006409',
  'TEST DEMO Eczaci Notu Urunu',
  true,
  'TEST'
);

-- 1) Sütun yetkilerinin kontrolü

do $$
begin
  assert has_column_privilege(
    'authenticated',
    'public.patient_medications',
    'pharmacist_note',
    'INSERT'
  ), '1a: Eczaci notu eklenebilmeli';

  assert not has_column_privilege(
    'authenticated',
    'public.patient_medications',
    'pharmacist_note',
    'UPDATE'
  ), '1b: Eczaci notu guncellenememeli';
end $$;

-- Hasta A oturumu

set local role authenticated;

select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000062a1","role":"authenticated"}',
  true
);

-- 2) Hasta kendi ilacini ekleyebilmeli; gonderdigi not yok sayilip sunucu notu yazilmali
--    (DEMO urun -> "tamamlanamadi" notu)

insert into public.patient_medications (
  patient_id,
  product_gtin,
  dose_label,
  scheduled_time,
  pharmacist_note
)
values (
  '00000000-0000-4000-8000-0000000062a1',
  '99980000006409',
  '1 tablet',
  '08:00',
  'Risk degerlendirmesi tamamlanamadi. Eczaciniza danisiniz.'
);

do $$
begin
  assert exists (
    select 1
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000062a1'
      and scheduled_time = '08:00'
      and pharmacist_note =
        'DEMO · Etkileşim kontrolü tamamlanamadı. Eczacınıza danışın. '
        'Bu kayıt, ilacın güvenli olduğu anlamına gelmez.'
  ), '2: Sunucu notu yazilmadi ya da istemci notu kaydedildi';
end $$;

-- 3) 500 karakteri asan istemci notu yok sayilmali; kisit veritabaninda korunmali

insert into public.patient_medications (
  patient_id,
  product_gtin,
  dose_label,
  scheduled_time,
  pharmacist_note
)
values (
  '00000000-0000-4000-8000-0000000062a1',
  '99980000006409',
  '1 tablet',
  '14:00',
  repeat('A', 501)
);

do $$
begin
  assert exists (
    select 1
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000062a1'
      and scheduled_time = '14:00'
      and char_length(pharmacist_note) <= 500
      and pharmacist_note <> repeat('A', 501)
  ), '3a: 501 karakterlik istemci notu yok sayilmadi';
end $$;

reset role;

do $$
declare
  v_constraint text;
begin
  begin
    update public.patient_medications
    set pharmacist_note = repeat('A', 501)
    where patient_id =
      '00000000-0000-4000-8000-0000000062a1'
      and scheduled_time = '14:00';

    raise exception
      '3b BASARISIZ: 501 karakterlik not kabul edildi';

  exception when check_violation then
    get stacked diagnostics
      v_constraint = constraint_name;

    assert v_constraint =
      'patient_medications_pharmacist_note_length',
      '3b: Beklenen uzunluk kisitlamasi calismadi';
  end;
end $$;

set local role authenticated;

select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000062a1","role":"authenticated"}',
  true
);

-- 4) Eczaci notu sonradan degistirilememeli

do $$
begin
  begin
    update public.patient_medications
    set pharmacist_note = 'Degistirilmis not'
    where patient_id =
      '00000000-0000-4000-8000-0000000062a1'
      and scheduled_time = '08:00';

    raise exception
      '4a BASARISIZ: Eczaci notu guncellenebildi';

  exception when insufficient_privilege then
    null;
  end;

  -- Not silinememeli

  begin
    update public.patient_medications
    set pharmacist_note = null
    where patient_id =
      '00000000-0000-4000-8000-0000000062a1'
      and scheduled_time = '08:00';

    raise exception
      '4b BASARISIZ: Eczaci notu silinebildi';

  exception when insufficient_privilege then
    null;
  end;
end $$;

-- 5) Hasta baska hasta adina ilac ekleyememeli

do $$
begin
  begin
    insert into public.patient_medications (
      patient_id,
      product_gtin,
      dose_label,
      scheduled_time,
      pharmacist_note
    )
    values (
      '00000000-0000-4000-8000-0000000062b1',
      '99980000006409',
      '1 tablet',
      '20:00',
      'TEST Eczaci notu'
    );

    raise exception
      '5 BASARISIZ: Baska hasta adina ilac eklenebildi';

  exception when insufficient_privilege then
    null;
  end;
end $$;

-- 6) Son durum kontrolu

reset role;

do $$
begin
  assert (
    select count(*)
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000062a1'
  ) = 2,
    '6a: Hasta A icin iki kayit olmali (08:00 ve 14:00)';

  assert (
    select count(*)
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000062b1'
  ) = 0,
    '6b: Hasta B adina kayit olusmamali';

  assert exists (
    select 1
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000062a1'
      and scheduled_time = '08:00'
      and pharmacist_note =
        'DEMO · Etkileşim kontrolü tamamlanamadı. Eczacınıza danışın. '
        'Bu kayıt, ilacın güvenli olduğu anlamına gelmez.'
  ), '6c: Sunucu notu degismeden korunmali';
end $$;

select 'PHARMACIST_NOTE SENARYOLARI GECTI' as sonuc;

rollback;