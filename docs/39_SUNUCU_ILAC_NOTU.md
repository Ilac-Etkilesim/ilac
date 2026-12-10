# Sunucuda üretilen ilaç notu (Ali)

**İlgili Issue'lar:** #131 (not istemciden yazılıyor ve düzeltilemiyor) · #130 (ciddi etkileşimde kalıcı not kalmıyor)
**Kaynak:** PR #112 incelemesi, madde 1 ve 5 (Melike)
**Dosyalar:**
- `supabase/migrations/20261215_016_server_medication_note.sql` — not üreten fonksiyon ve tetikleyici
- `supabase/tests/server_medication_note.sql` — senaryo testleri (kurgusal veri, sonda rollback)
- `supabase/tests/pharmacist_note.sql` — 012 testi yeni davranışa göre güncellendi
- `lib/ui/add_medication_sheet.dart` — uygulama artık not üretip göndermiyor
- `lib/ui/patient_page.dart` — başlık "Eczacı uyarısı" yerine "Etkileşim kontrolü notu"

> **Durum: 10 Aralık 2026'da `ilac-dev`'e uygulandı; SQL testleri geçti.** Telefonla kontrol (3. ve 4. adım) henüz yapılmadı. Ayrıntı aşağıdaki sonuç tablosunda.

## Kararlar

| Issue | Seçilen yol | Gerekçe |
|---|---|---|
| #131 | **Notu sunucu üretir** (issue'daki 1. seçenek) | Metin tek kaynaktan, kurallarla aynı yerden gelir. İstemci hatası, eski sürüm ya da kırpılmış bir metin veritabanına giremez; "düzeltilemeyen yanlış not" durumu hiç oluşmaz. |
| #130 | **Ciddi etkileşimde de kalıcı not**; kuralı bulunmayan sıradan ilaçta kalıcı not yok | Kalıcı iz risk ciddiyetiyle ters orantılıydı. Kural bulunmaması güvenlik kanıtı değildir; bunu ekleme diyaloğu söylemeye devam ediyor, ama her sıradan ilaçta kalıcı uyarı bırakmak asıl uyarıların değerini düşürüyordu. |

Başlık da değişti: not bir eczacıdan değil, sistemin etkileşim kontrolünden geliyor. "Eczacı uyarısı" kaynağı yanlış tanıtıyordu (#131, son kabul kriteri). Notun metni "Eczacınıza danışın" demeye devam ediyor.

## Not kuralları

Not, ilaç eklenirken (`patient_medications` INSERT) her satır için sunucuda hesaplanır. `check_drug_risk()` ile aynı kurallar kullanılır; hasta satırın `patient_id`'sinden alınır.

| Sıra | Durum | Not |
|---|---|---|
| 1 | DEMO ürün ya da etken maddesi kayıtlı olmayan ürün | `DEMO · Etkileşim kontrolü tamamlanamadı. Eczacınıza danışın. Bu kayıt, ilacın güvenli olduğu anlamına gelmez.` |
| 2 | Hastanın aktif, DEMO olmayan başka bir ürünüyle doğrulanmış, DEMO olmayan **major** kural | `DEMO · Ciddi etkileşim kaydı: listedeki <ürün> ile birlikte kullanımı kaynakta ciddi etkileşim olarak geçiyor. Eczacınıza veya hekiminize danışın.` |
| 3 | Aynı etken madde (needs_review maddeler hariç) | `DEMO · Aynı etken madde: <madde>, listedeki <ürün> içinde de var. Eczacınıza danışın.` |
| 4 | Ürünün etken maddelerinden biri needs_review | 1. satırdaki "tamamlanamadı" notu |
| 5 | Hiçbiri (moderate ve minor kurallar dahil) | Not yok (`NULL`) |

- İlk eşleşen durum yazılır; ciddi etkileşim aynı etken maddenin önüne geçer.
- **Aynı ürünün satırları birbirine karşı denenmez.** Çoklu doz saatinde (#112) aynı INSERT'in önceki satırları tetikleyiciye görünür; bu kural olmasa 2. ve 3. satır kendi kardeşleriyle "aynı etken madde" notu alırdı. 015'teki ciddi etkileşim olayı da aynı kuralı kullanıyor. Sonucu: aynı ürün listeye ikinci kez ayrı bir satır olarak eklenirse kalıcı not çıkmaz; ekleme diyaloğu bunu yine "aynı etken madde" olarak gösterir.
- Not 500 karakteri asla aşmaz (`left(..., 500)`); uzun ürün adları kırpılır.
- Not üretimi hata verirse ilaç ekleme engellenmez; satır "tamamlanamadı" notuyla yazılır ve hata `WARNING` olarak Postgres loguna düşer (Supabase → Logs → Postgres).
- İstemcinin gönderdiği `pharmacist_note` yok sayılır. Eski APK'lar sütunu göndermeye devam edebilsin diye 012'deki INSERT yetkisi korundu. UPDATE yetkisi yine yok.
- `medication_note_for()` ve tetikleyici fonksiyonu `public`, `anon` ve `authenticated`'a kapalı; yalnızca tetikleyici çalıştırır.

## Bilinen sınırlar

- **Not ekleme anının fotoğrafıdır.** Sonradan listeye eklenen ya da pasife alınan ilaçlar eski satırların notunu değiştirmez. Örneğin A eklenirken listede B yoksa A'nın notu boş kalır; sonra B eklenince B'nin satırı ciddi etkileşim notunu alır.
- **Notta tek ürün adı geçer.** Listede birden fazla üründe ciddi etkileşim varsa not, ada göre sıralanınca ilk gelen ürünü yazar. Bilgi kaybolmaz: yakına giden olay kaydı (007/015) her ürün çifti için ayrı yazılıyor, hasta da ekleme diyaloğunda sonucu görüyor.
- **016'dan önceki satırlar değişmez.** O satırlarda istemcinin yazdığı notlar (sıradan ilaçlardaki "değerlendirme tamamlanamadı" dahil) olduğu gibi kalır. `ilac-dev`'de yeniden hesaplamak ayrı bir karar ve ayrı bir betik; istenirse `update ... set pharmacist_note = medication_note_for(patient_id, product_gtin)` ile, o anki listeye göre yapılabilir.
- Ciddi etkileşimin yakına bildirilmesi bu notla değil, 007/015 olay kaydıyla oluyor. İkisi aynı kuralları kullanıyor.

## Test

`supabase/tests/server_medication_note.sql`:

- **Yetkiler:** tetikleyici yerinde; fonksiyon istemciye ve anon'a kapalı; INSERT yetkisi korunmuş, UPDATE yok.
- **Ciddi etkileşim:** üç doz saatiyle tek INSERT'te üç satırın üçü de ciddi etkileşim notu alıyor. İstemcinin "YANLIŞ" notu kaydedilmiyor, kardeş satırlar birbirine "aynı etken madde" demiyor.
- **Not yazılmayan durumlar:** kural yok, moderate, doğrulanmamış kural ve DEMO kural.
- **"Tamamlanamadı" notu:** needs_review, etken maddesiz ürün ve DEMO ürün.
- **Liste kapsamı:** pasif ilaç ve başka hastanın listesi hesaba katılmıyor.
- **Uzunluk:** uzun ürün adında not 500 karakteri aşmıyor; 501 karakterlik istemci notu yok sayılıyor.

`supabase/tests/pharmacist_note.sql` (012 testi) yeni sözleşmeye uyarlandı. İstemci notu yerine sunucu notu bekleniyor; uzunluk kısıtı postgres ile UPDATE üzerinden hâlâ deneniyor.

## ilac-dev'e uygulama

1. `20261215_016_server_medication_note.sql` SQL Editor'de çalıştırılır (tekrar çalıştırılabilir).
2. Takip tablosu: `insert into supabase_migrations.schema_migrations (version, name) values ('20261215', '016_server_medication_note');`
3. Kontrol: bir test hesabıyla kuralı olmayan bir ilaç eklenince notun boş, ciddi etkileşimli ikinci ilaçta notun dolu olduğu görülür.
4. Eski APK (notu kendisi gönderen sürüm) ile de bir kez ilaç eklenir: ekleme başarılı olmalı ve kaydedilen not sunucunun notu olmalı. INSERT yetkisi bu yüzden korundu; SQL testinde de istemcinin gönderdiği not yok sayılarak satır ekleniyor (2b, 4c).

### Sonuç tablosu

**Uygulama durumu:** Uygulandı (10 Aralık 2026)
**Uygulayan:** Metehan (SQL Editor, `ilac-dev`, PostgreSQL 17.12)

| Adım | Beklenen | Sonuç | Not |
|---|---|---|---|
| 1. 016 çalıştırıldı | Hatasız | Geçti | `Success. No rows returned`. Çalıştırılan metin, depodaki dosyayla (commit `3072115`) sağlama toplamı karşılaştırılarak doğrulandı. |
| 2. Takip tablosu | `('20261215', '016_server_medication_note')` | Geçti | 001–016 kayıtlı. |
| Tetikleyici | `trg_server_medication_note` yerinde | Geçti | `pg_trigger` sorgusuyla bakıldı. |
| `server_medication_note.sql` | `SUNUCU İLAÇ NOTU SENARYOLARI GEÇTİ` | Geçti | Rollback; veri bırakmaz. |
| `pharmacist_note.sql` | `PHARMACIST_NOTE SENARYOLARI GECTI` | Geçti | Rollback. |
| `alert_events.sql` | `OLAY KAYDI SENARYOLARI GEÇTİ` | Geçti | 016'dan sonra 007/015 olay kaydının bozulmadığını görmek için çalıştırıldı. |
| 3. Test hesabıyla ilaç ekleme | Kuralsız ilaçta not boş, ciddi etkileşimde dolu | Bakılmadı | Telefonla canlı testte yapılacak. |
| 4. Eski APK ile ekleme | Ekleme başarılı, not sunucunun notu | Bakılmadı | Telefonla canlı testte yapılacak. |

## Geri alma

```sql
drop trigger if exists trg_server_medication_note on public.patient_medications;
drop function if exists public.set_server_medication_note();
drop function if exists public.medication_note_for(uuid, text);
comment on column public.patient_medications.pharmacist_note is
  'Risk değerlendirmesi tamamlanamadığında kaydedilen eczacı uyarısı.';
delete from supabase_migrations.schema_migrations where version = '20261215';
```

Geri alındıktan sonra notu yine istemci yazar. Ama bu PR'daki uygulama sürümü not göndermediği için, geri alma eski uygulama koduyla birlikte yapılmalıdır.
