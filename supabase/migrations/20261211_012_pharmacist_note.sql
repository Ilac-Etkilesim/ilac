-- Issue #62 / S5-03 — Gizem
-- Eczacı uyarısının kalıcı olarak saklanması.
-- Canlı ortama ekip incelemesi ve onayıyla uygulanır.

alter table public.patient_medications
  add column pharmacist_note text;

alter table public.patient_medications
  add constraint patient_medications_pharmacist_note_length
  check (char_length(pharmacist_note) <= 500);

grant insert (pharmacist_note)
  on public.patient_medications
  to authenticated;

comment on column public.patient_medications.pharmacist_note is
  'Risk değerlendirmesi tamamlanamadığında kaydedilen eczacı uyarısı.';