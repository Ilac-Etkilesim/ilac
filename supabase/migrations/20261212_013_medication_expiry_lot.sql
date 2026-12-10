-- S7-07 - Issue #76
-- Ilac kutusunun son kullanma tarihi ve parti bilgisi.

alter table public.patient_medications
  add column expiry_date date,
  add column lot_number text;

alter table public.patient_medications
  add constraint patient_medications_lot_number_length
  check (char_length(lot_number) between 1 and 20);

grant insert (expiry_date, lot_number)
  on public.patient_medications
  to authenticated;

comment on column public.patient_medications.expiry_date
  is 'Ilac kutusunun son kullanma tarihi.';

comment on column public.patient_medications.lot_number
  is 'GS1 AI 10 parti numarasi.';