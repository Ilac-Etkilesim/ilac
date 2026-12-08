-- SPRINT 6 / TASLAK. 001'den SONRA uygulanır; 002–008'e bağımlı değildir
-- (yalnızca profiles, caregiver_links, can_view_patient ve auth.uid() kullanır).
-- Canlı ortamda çalıştırmadan önce Metehan + Eray incelemeli; ekip onayı gerekir.
-- Henüz ilac-dev'e uygulanmadı (bkz. docs/32).
-- Numara: 008 (#74 device_tokens) dev'de; 009 ve 010 açık PR'larda alındığı için
-- 011. Tarih öneki (20261210) de onlardan sonra ve tekil.
--
-- Kapsam: #99 (S6-02) hasta–yakın bağlantısının sunucu tarafı — sözleşme docs/32.
--   1) caregiver_invites tablosu: hastanın ürettiği tek kullanımlık, süreli davet
--      kodları. Kodun kendisi saklanmaz, yalnızca sha256 özeti saklanır.
--   2) caregiver_links: accepted_at ve revoked_at sütunları
--   3) create_caregiver_invite(): hasta yeni davet kodu üretir
--   4) accept_caregiver_invite(p_code): yakın kodu girer, bağlantı 'active' olur
--   5) revoke_caregiver_link(p_link_id): hasta bağlantıyı iptal eder ('revoked')
--   6) list_my_caregivers(): hasta kendi bağlantılarını yakının adıyla listeler
--      (ekip kararı; profiles politikası genişletilmedi)
-- can_view_patient() DEĞİŞMEDİ: 001'deki hâliyle yalnızca status = 'active'
-- bağlantıya izin veriyor; iptal edilen bağlantı anında görme yetkisini kaybeder.
-- Okuma politikalarına dokunulmadı; yakının görebildikleri genişlemedi.
--
-- ---------------------------------------------------------------------------
-- Neden security definer:
--   caregiver_links ve caregiver_invites tablolarına istemcinin yazma yetkisi
--   yok ve olmamalı. Örneğin hastaya caregiver_links üzerinde update yetkisi
--   verilseydi iptal ettiği bir bağlantıyı yakının onayı olmadan yeniden
--   'active' yapabilirdi; yakına insert yetkisi verilseydi herhangi bir hastaya
--   kendini bağlayabilirdi. Bu yüzden üç fonksiyon da sahibi adına çalışır,
--   search_path sabittir, sahiplik auth.uid() ile açıkça kontrol edilir ve
--   yalnızca authenticated çağırabilir.
--
-- Davet kodu:
--   8 karakter, karışmayan harf/rakamlardan (I, L, O, 0, 1 yok): 31^8 ≈ 8,5e11.
--   Ekranda okunması kolay olsun diye "ABCD-EFGH" biçiminde döner; girişte
--   büyük/küçük harf, boşluk ve tire fark etmez. Rastgelelik gen_random_uuid()
--   içindeki güvenli rastgele baytlardan gelir (random() kullanılmadı).
--   pgcrypto'ya bağımlı değil: Supabase'te pgcrypto extensions şemasında ve
--   sabit search_path ile görünmüyor; gen_random_uuid(), uuid_send() ve
--   sha256() PostgreSQL çekirdeğinde var.
--   Geçerlilik: 24 saat. Bir hastanın aynı anda en fazla 3 geçerli (kullanılmamış,
--   süresi dolmamış) kodu olabilir.
--
-- Tek kullanım:
--   Kod tek bir update ifadesiyle "kullanıldı" işaretlenir
--   (where used_at is null and expires_at > now()). Aynı kodla aynı anda gelen
--   iki istekten ikincisi satır kilidini bekler, sonra koşulu yeniden değerlendirir
--   ve 0 satır bulur; ikisi birden başarılı olamaz.
--
-- Hatalı / süresi dolmuş / kullanılmış / hiç olmayan kod aynı hatayı verir
-- (davet_kodu_gecersiz): kodu tahmin etmeye çalışan biri hangi kodun var
-- olduğunu öğrenemez. Fonksiyonlar başka hasta veya bağlantı bilgisi döndürmez.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- 1) caregiver_invites
-- ---------------------------------------------------------------------------
create table if not exists public.caregiver_invites (
  id         uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles(id) on delete cascade,
  -- sha256(kod) onaltılık; kodun kendisi hiçbir yerde saklanmaz.
  code_hash  text not null unique check (code_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  used_at    timestamptz,
  used_by    uuid references public.profiles(id) on delete set null,
  check (expires_at > created_at),
  -- used_by, yakının hesabı silinirse boşalır; used_at kalır (kod yine kullanılmış sayılır).
  check (used_by is null or used_at is not null)
);

create index if not exists caregiver_invites_patient_idx
  on public.caregiver_invites (patient_id, expires_at);

alter table public.caregiver_invites enable row level security;

-- Supabase yeni tabloyu anon/authenticated'a açık başlatır (varsayılan yetkiler).
-- Hepsi alınır; politika da yazılmaz. Tabloya yalnızca aşağıdaki fonksiyonlar erişir.
revoke all on public.caregiver_invites from public, anon, authenticated;

comment on table public.caregiver_invites is
  '#99: tek kullanımlık, 24 saatlik yakın davet kodları (yalnızca özet). İstemci erişimi yok; docs/32.';

-- ---------------------------------------------------------------------------
-- 2) caregiver_links: bağlanma ve iptal zamanı
-- ---------------------------------------------------------------------------
-- Aynı hasta–yakın çifti için tek satır var (unique (patient_id, caregiver_id)).
-- İptal sonrası yeniden davet aynı satırı tekrar 'active' yapar; created_at ilk
-- bağlantı zamanı olarak kalır, son bağlanma zamanı accepted_at'tedir.
alter table public.caregiver_links
  add column if not exists accepted_at timestamptz,
  add column if not exists revoked_at timestamptz;

-- Önceden (elle) açılmış aktif bağlantılar için telafi.
update public.caregiver_links
   set accepted_at = created_at
 where status = 'active' and accepted_at is null;

-- caregiver_links yetkileri değişmedi: authenticated yalnızca select (001),
-- okuma politikası caregiver_links_read (hasta veya yakın kendi satırını görür).

-- ---------------------------------------------------------------------------
-- 3) create_caregiver_invite()
-- ---------------------------------------------------------------------------
create or replace function public.create_caregiver_invite()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_alfabe constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';  -- 31 karakter
  v_gecerlilik constant interval := interval '24 hours';
  v_sinir constant integer := 3;
  v_kod text;
  v_bayt bytea;
  v_b integer;
  v_i integer;
  v_deneme integer := 0;
  v_davet public.caregiver_invites%rowtype;
begin
  if v_uid is null then
    raise exception using
      errcode = '28000',
      message = 'oturum_yok',
      detail  = 'Davet kodu oluşturmak için giriş yapılmalı.';
  end if;

  -- Hastanın profil satırını kilitle: aynı anda gelen iki istek sırayla
  -- sayılır, sınır aşılamaz.
  perform 1 from public.profiles where id = v_uid for update;
  if not found then
    raise exception using
      errcode = '42501',
      message = 'profil_bulunamadi',
      detail  = 'Hesabınızın profil kaydı bulunamadı.';
  end if;

  if (select count(*) from public.caregiver_invites
       where patient_id = v_uid and used_at is null and expires_at > now()) >= v_sinir then
    raise exception using
      errcode = 'P0001',
      message = 'davet_siniri',
      detail  = 'Aynı anda en fazla 3 geçerli davet kodunuz olabilir. '
                'Mevcut kodlardan biri kullanılınca veya süresi dolunca yenisini oluşturabilirsiniz.';
  end if;

  loop
    v_deneme := v_deneme + 1;
    v_kod := '';
    -- Her uuid'den yalnızca tamamen rastgele baytlar alınır (6. ve 8. bayt
    -- sürüm/varyant bitlerini taşır). 248 = 31 * 8: üstündeki baytlar atılır,
    -- böylece her karakter eşit olasılıklı olur.
    while length(v_kod) < 8 loop
      v_bayt := uuid_send(gen_random_uuid());
      foreach v_i in array array[0, 1, 2, 3, 4, 5, 7, 9, 10, 11, 12, 13, 14, 15] loop
        v_b := get_byte(v_bayt, v_i);
        if v_b < 248 and length(v_kod) < 8 then
          v_kod := v_kod || substr(v_alfabe, (v_b % 31) + 1, 1);
        end if;
      end loop;
    end loop;

    begin
      insert into public.caregiver_invites (patient_id, code_hash, expires_at)
      values (v_uid, encode(sha256(convert_to(v_kod, 'UTF8')), 'hex'), now() + v_gecerlilik)
      returning * into v_davet;
      exit;
    exception when unique_violation then
      -- Aynı kod daha önce üretilmiş (çok düşük olasılık): yenisini dene.
      if v_deneme >= 5 then
        raise;
      end if;
    end;
  end loop;

  return jsonb_build_object(
    'invite_id', v_davet.id,
    'code', substr(v_kod, 1, 4) || '-' || substr(v_kod, 5, 4),
    'expires_at', v_davet.expires_at,
    'valid_hours', 24,
    'message', 'Davet kodunuz oluşturuldu. Kodu yalnızca bağlanmasını istediğiniz yakınınızla paylaşın; '
               || '24 saat içinde ve bir kez kullanılabilir.'
  );
end;
$$;

comment on function public.create_caregiver_invite() is
  '#99: hasta için tek kullanımlık, 24 saatlik yakın davet kodu üretir (en fazla 3 geçerli kod); docs/32.';

revoke all on function public.create_caregiver_invite() from public, anon;
grant execute on function public.create_caregiver_invite() to authenticated;

-- ---------------------------------------------------------------------------
-- 4) accept_caregiver_invite(p_code)
-- ---------------------------------------------------------------------------
create or replace function public.accept_caregiver_invite(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  -- Büyük harfe çevir; boşluk ve tireleri at ("abcd efgh", "ABCD-EFGH" aynı).
  v_kod text := upper(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g'));
  v_ozet text;
  v_patient uuid;
  v_link public.caregiver_links%rowtype;
  v_result text := 'baglandi';
begin
  if v_uid is null then
    raise exception using
      errcode = '28000',
      message = 'oturum_yok',
      detail  = 'Davet kodunu kullanmak için giriş yapılmalı.';
  end if;

  if v_kod = '' then
    raise exception using
      errcode = '22004',
      message = 'davet_kodu_bos',
      detail  = 'Davet kodu girilmedi.';
  end if;

  v_ozet := encode(sha256(convert_to(v_kod, 'UTF8')), 'hex');

  -- Tek ifadede kontrol + kullanıldı işareti (tek kullanım burada sağlanır).
  -- Hastanın kendi kodu bu adımda tüketilmez.
  update public.caregiver_invites i
     set used_at = now(),
         used_by = v_uid
   where i.code_hash = v_ozet
     and i.used_at is null
     and i.expires_at > now()
     and i.patient_id <> v_uid
  returning i.patient_id into v_patient;

  if not found then
    -- Yalnızca çağıranın KENDİ geçerli kodu için ayrı mesaj; bu, başkasına ait
    -- hiçbir bilgiyi açığa çıkarmaz.
    if exists (select 1 from public.caregiver_invites
                where code_hash = v_ozet and patient_id = v_uid
                  and used_at is null and expires_at > now()) then
      raise exception using
        errcode = 'P0001',
        message = 'kendi_davet_kodun',
        detail  = 'Bu davet kodunu siz oluşturdunuz; kodu bağlanacak yakınınız girmeli.';
    end if;
    raise exception using
      errcode = 'P0001',
      message = 'davet_kodu_gecersiz',
      detail  = 'Davet kodu hatalı, süresi dolmuş veya daha önce kullanılmış. '
                'Hastadan yeni bir kod isteyin.';
  end if;

  -- Bağlantıyı aç ya da (bekleyen / iptal edilmiş satırı) yeniden etkinleştir.
  -- Zaten aktifse hiçbir şey yazılmaz. Tek ifade: aynı çift için eş zamanlı iki
  -- kabul ikinci satır açamaz.
  insert into public.caregiver_links (patient_id, caregiver_id, status, accepted_at)
  values (v_patient, v_uid, 'active', now())
  on conflict (patient_id, caregiver_id) do update
    set status = 'active',
        accepted_at = now(),
        revoked_at = null
    where public.caregiver_links.status <> 'active'
  returning * into v_link;

  if v_link.id is null then
    v_result := 'zaten_bagli';
    select * into v_link from public.caregiver_links
     where patient_id = v_patient and caregiver_id = v_uid;
  end if;

  return jsonb_build_object(
    'result', v_result,
    'link_id', v_link.id,
    'patient_id', v_link.patient_id,
    -- Bağlantı aktif olduğu için yakın bu adı RLS ile zaten görebilir
    -- (profiles_read_own_or_linked); yeni bir erişim açılmıyor.
    'patient_display_name', (select display_name from public.profiles where id = v_link.patient_id),
    'status', v_link.status,
    'accepted_at', v_link.accepted_at,
    'message', case v_result
      when 'baglandi' then 'Bağlantı kuruldu. Hastanın ilaç listesini ve doz onaylarını görebilirsiniz.'
      else                 'Bu hastaya zaten bağlısınız.'
    end
  );
end;
$$;

comment on function public.accept_caregiver_invite(text) is
  '#99: yakın davet kodunu kullanır; kod tek seferde tüketilir, bağlantı active olur (baglandi / zaten_bagli); docs/32.';

revoke all on function public.accept_caregiver_invite(text) from public, anon;
grant execute on function public.accept_caregiver_invite(text) to authenticated;

-- ---------------------------------------------------------------------------
-- 5) revoke_caregiver_link(p_link_id)
-- ---------------------------------------------------------------------------
-- Yalnızca hasta iptal eder. Satır silinmez, status = 'revoked' olur:
-- can_view_patient() aynı anda false döner, yakın hastanın profilini, ilaçlarını,
-- doz onaylarını ve uyarılarını artık göremez; 007'deki olay fonksiyonları da
-- yalnızca 'active' bağlantıya yazdığı için yeni olay gitmez.
create or replace function public.revoke_caregiver_link(p_link_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_link public.caregiver_links%rowtype;
  v_result text := 'iptal_edildi';
begin
  if v_uid is null then
    raise exception using
      errcode = '28000',
      message = 'oturum_yok',
      detail  = 'Bağlantıyı iptal etmek için giriş yapılmalı.';
  end if;

  if p_link_id is null then
    raise exception using
      errcode = '22004',
      message = 'baglanti_id_bos',
      detail  = 'Hangi bağlantının iptal edileceği belirtilmedi.';
  end if;

  update public.caregiver_links
     set status = 'revoked',
         revoked_at = now()
   where id = p_link_id
     and patient_id = v_uid
     and status <> 'revoked'
  returning * into v_link;

  if not found then
    select * into v_link from public.caregiver_links
     where id = p_link_id and patient_id = v_uid;
    -- "Yok", "başka hastanın" ve "yakının kendisi" aynı hatayı verir.
    if not found then
      raise exception using
        errcode = '42501',
        message = 'baglanti_bulunamadi',
        detail  = 'Bu bağlantı bulunamadı veya size ait değil.';
    end if;
    v_result := 'zaten_iptal';
  end if;

  return jsonb_build_object(
    'result', v_result,
    'link_id', v_link.id,
    'caregiver_id', v_link.caregiver_id,
    'status', v_link.status,
    'revoked_at', v_link.revoked_at,
    'message', case v_result
      when 'iptal_edildi' then 'Yakınınızın erişimi kaldırıldı; artık verilerinizi göremez.'
      else                     'Bu bağlantı zaten iptal edilmişti.'
    end
  );
end;
$$;

comment on function public.revoke_caregiver_link(uuid) is
  '#99: hasta kendi yakın bağlantısını iptal eder (iptal_edildi / zaten_iptal); docs/32.';

revoke all on function public.revoke_caregiver_link(uuid) from public, anon;
grant execute on function public.revoke_caregiver_link(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 6) list_my_caregivers()
-- ---------------------------------------------------------------------------
-- Ekip kararı (#99, PR #111 incelemesi): hasta, yakın yönetimi ekranında kendi
-- yakınlarının adını görebilmeli. profiles_read_own_or_linked politikası hastanın
-- yakının profilini okumasına izin vermiyor ve politika DEĞİŞTİRİLMEDİ; onun yerine
-- yalnızca bu dar fonksiyon eklendi:
--   * yalnızca patient_id = auth.uid() olan satırlar (çağıranın hasta olduğu
--     bağlantılar). Bir yakın çağırırsa hastalarına dair hiçbir şey gelmez,
--     yalnızca kendisinin hasta olduğu bağlantılar gelir.
--   * yakının profilinden yalnızca display_name; başka sütun yok.
--   * bütün durumlar (active, pending, revoked) döner: hasta geçmişte kime erişim
--     verdiğini ve kimin erişimini kaldırdığını da görebilsin. "Bağlı yakınlar"
--     listesi status = 'active' ile süzülmeli (docs/32).
-- security definer: yakının profil adını okumak için gerekli. stable: yazma yok.
create or replace function public.list_my_caregivers()
returns table (
  link_id uuid,
  caregiver_id uuid,
  caregiver_display_name text,
  status text,
  created_at timestamptz,
  accepted_at timestamptz,
  revoked_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception using
      errcode = '28000',
      message = 'oturum_yok',
      detail  = 'Yakın listesini görmek için giriş yapılmalı.';
  end if;

  return query
    select cl.id, cl.caregiver_id, p.display_name, cl.status,
           cl.created_at, cl.accepted_at, cl.revoked_at
      from public.caregiver_links cl
      join public.profiles p on p.id = cl.caregiver_id
     where cl.patient_id = v_uid
     order by (cl.status = 'active') desc,
              coalesce(cl.accepted_at, cl.created_at) desc;
end;
$$;

comment on function public.list_my_caregivers() is
  '#99: çağıran hastanın kendi yakın bağlantıları + yakının yalnızca görünen adı (tüm durumlar); docs/32.';

revoke all on function public.list_my_caregivers() from public, anon;
grant execute on function public.list_my_caregivers() to authenticated;
