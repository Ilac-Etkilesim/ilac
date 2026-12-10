-- SPRINT 3 / GÜVENLİK SIKILAŞTIRMA. 004'ten SONRA uygulanır.
-- Canlı ortamda çalıştırmadan önce Metehan + Eray incelemeli.
--
-- NEDEN
-- -----------------------------------------------------------------------------
-- Proje oluşturulurken "Enable RLS on new tables automatically" seçeneği
-- işaretlendiğinde Supabase, public şemasına `rls_auto_enable()` adında bir
-- EVENT TRIGGER fonksiyonu ekliyor. Bu fonksiyon `security definer` ve
-- EXECUTE yetkisi PUBLIC, anon, authenticated ve service_role rollerine açık
-- geliyor.
--
-- Supabase'in kendi güvenlik denetimi (advisors/security) bunu WARN olarak
-- işaretliyor:
--   anon_security_definer_function_executable
--   authenticated_security_definer_function_executable
--
-- public şemadaki fonksiyonlar PostgREST tarafından RPC olarak yayımlandığı
-- için, oturumu olmayan bir istemci bile bu fonksiyonu çağırmayı deneyebilir.
-- Event trigger fonksiyonları doğrudan çağrıldığında PostgreSQL hata verir,
-- yani somut istismar yolu düşüktür; ancak `security definer` bir fonksiyonu
-- gereksiz yere herkese açık bırakmak için bir sebep yok.
--
-- NE YAPIYOR
-- -----------------------------------------------------------------------------
-- EXECUTE yetkisini PUBLIC, anon ve authenticated rollerinden geri alır.
-- Event trigger'lar EXECUTE yetkisi üzerinden değil, olay sahibi üzerinden
-- çalıştığı için "yeni tablolarda RLS'i otomatik aç" davranışı KORUNUR.
--
-- Fonksiyon yoksa (seçenek işaretlenmemiş bir projede) sessizce geçilir.
-- -----------------------------------------------------------------------------

do $$
begin
  if exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'rls_auto_enable'
  ) then
    revoke all on function public.rls_auto_enable() from public;
    revoke all on function public.rls_auto_enable() from anon;
    revoke all on function public.rls_auto_enable() from authenticated;
    raise notice 'rls_auto_enable(): EXECUTE yetkisi public/anon/authenticated rollerinden alindi';
  else
    raise notice 'rls_auto_enable() bulunamadi, atlandi';
  end if;
end $$;
