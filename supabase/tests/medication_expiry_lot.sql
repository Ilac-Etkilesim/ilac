-- S7-07 / Issue #76
-- SKT ve parti numarasi kayit ve yetki testleri.

begin;

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000076a1',
   'test-skt-a@example.invalid'),
  ('00000000-0000-4000-8000-0000000076b1',
   'test-skt-b@example.invalid');

insert into public.profiles (id, display_name) values
  ('00000000-0000-4000-8000-0000000076a1', 'TEST Hasta A'),
  ('00000000-0000-4000-8000-0000000076b1', 'TEST Hasta B')
on conflict (id) do update
set display_name = excluded.display_name;

insert into public.products (
  gtin, display_name, is_demo, data_source
)
values (
  '99980000006409',
  'TEST SKT Lot Urunu',
  true,
  'TEST'
);

-- 1. Sutun yetkileri

do $$
begin
  assert has_column_privilege(
    'authenticated', 'public.patient_medications',
    'expiry_date', 'INSERT'
  );

  assert has_column_privilege(
    'authenticated', 'public.patient_medications',
    'lot_number', 'INSERT'
  );

  assert not has_column_privilege(
    'authenticated', 'public.patient_medications',
    'expiry_date', 'UPDATE'
  );

  assert not has_column_privilege(
    'authenticated', 'public.patient_medications',
    'lot_number', 'UPDATE'
  );
end $$;

set local role authenticated;

select set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-0000000076a1","role":"authenticated"}',
  true
);

-- 2. Coklu dozda SKT ve lot kaydi

insert into public.patient_medications (
  patient_id, product_gtin, dose_label,
  scheduled_time, expiry_date, lot_number
)
values
  (
    '00000000-0000-4000-8000-0000000076a1',
    '99980000006409', '1 tablet',
    '08:00', '2027-06-30', 'LOT12345'
  ),
  (
    '00000000-0000-4000-8000-0000000076a1',
    '99980000006409', '1 tablet',
    '20:00', '2027-06-30', 'LOT12345'
  );

do $$
begin
  assert (
    select count(*)
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000076a1'
      and expiry_date = '2027-06-30'
      and lot_number = 'LOT12345'
  ) = 2, 'SKT ve lot iki dozda da kaydedilmeli';
end $$;

-- 3. SKT ve lot olmadan kayit yapilabilmeli

insert into public.patient_medications (
  patient_id, product_gtin, dose_label,
  scheduled_time
)
values (
  '00000000-0000-4000-8000-0000000076a1',
  '99980000006409', '1 tablet', '12:00'
);

do $$
begin
  assert exists (
    select 1
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000076a1'
      and scheduled_time = '12:00'
      and expiry_date is null
      and lot_number is null
  ), 'Eski kayit bicimi desteklenmeli';
end $$;

-- 4. 20 karakterden uzun lot reddedilmeli

do $$
declare
  v_constraint text;
begin
  begin
    insert into public.patient_medications (
      patient_id, product_gtin, dose_label,
      scheduled_time, lot_number
    )
    values (
      '00000000-0000-4000-8000-0000000076a1',
      '99980000006409', '1 tablet',
      '14:00', repeat('A', 21)
    );

    raise exception 'Uzun lot kabul edildi';

  exception when check_violation then
    get stacked diagnostics
      v_constraint = constraint_name;

    assert v_constraint =
      'patient_medications_lot_number_length';
  end;
end $$;

-- 5. SKT ve lot sonradan degistirilememeli

do $$
begin
  begin
    update public.patient_medications
    set expiry_date = '2030-01-01'
    where patient_id =
      '00000000-0000-4000-8000-0000000076a1';

    raise exception 'SKT guncellenebildi';

  exception when insufficient_privilege then
    null;
  end;

  begin
    update public.patient_medications
    set lot_number = 'DEGISTIRILDI'
    where patient_id =
      '00000000-0000-4000-8000-0000000076a1';

    raise exception 'Lot guncellenebildi';

  exception when insufficient_privilege then
    null;
  end;
end $$;

-- 6. Baska hasta adina kayit yapilamamali

do $$
begin
  begin
    insert into public.patient_medications (
      patient_id, product_gtin, dose_label,
      scheduled_time, expiry_date, lot_number
    )
    values (
      '00000000-0000-4000-8000-0000000076b1',
      '99980000006409', '1 tablet',
      '08:00', '2027-06-30', 'LOT12345'
    );

    raise exception 'Baska hasta adina kayit yapildi';

  exception when insufficient_privilege then
    null;
  end;
end $$;

reset role;

-- 7. Son durum kontrolu

do $$
begin
  assert (
    select count(*)
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000076a1'
  ) = 3;

  assert (
    select count(*)
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000076b1'
  ) = 0;

  assert (
    select count(*)
    from public.patient_medications
    where patient_id =
      '00000000-0000-4000-8000-0000000076a1'
      and expiry_date = '2027-06-30'
      and lot_number = 'LOT12345'
  ) = 2;
end $$;

select 'MEDICATION_EXPIRY_LOT TESTLERI GECTI' as sonuc;

rollback;