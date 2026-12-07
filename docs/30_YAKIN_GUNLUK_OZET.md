# Sprint 6 — Yakının göreceği günlük doz özeti (Ali)

**İlgili Issue:** #102 ([S6-05] Yakının göreceği günlük özet için sunucu sorgusu)
**Teknik gözden geçiren:** Metehan
**Bu sorguyu kullanacak:** Melike (#101, yakın ekranı)
**Dosyalar:**
- `supabase/migrations/20261209_010_patient_daily_summary.sql` — fonksiyon
- `supabase/tests/patient_daily_summary.sql` — senaryo testleri (kendi kurgusal verisiyle, sonda rollback)

> **Durum: Henüz uygulanmadı — ekip onayı bekleniyor.** 010 `ilac-dev`'e uygulanmadı.

## Sözleşme

```
public.patient_daily_summary(p_patient_id uuid, p_date date default bugün) returns table (...)
```

`p_date` verilmezse bugün (Türkiye saati). Her satır o günün bir dozudur; saate göre sıralıdır.

| Sütun | Tür | Açıklama |
|---|---|---|
| `patient_medication_id` | uuid | Hastanın ilaç satırı |
| `product_gtin` | text | Ürün barkodu |
| `product_name` | text | Ürün adı (katalogdaki gibi) |
| `dose_label` | text | Doz etiketi (ör. "1 tablet") |
| `scheduled_time` | time | Planlanan saat |
| `status` | text | `taken` · `skipped` · `not_confirmed` · `upcoming` |
| `status_label` | text | Ekranda gösterilecek Türkçe metin (aşağıda) |
| `recorded_at` | timestamptz | Doz kaydının zamanı (`taken`/`skipped` ise), yoksa boş |

| `status` | `status_label` | Ne zaman |
|---|---|---|
| `taken` | Doz onaylandı | O gün için "İçtim" kaydı var |
| `skipped` | Atlandı olarak işaretlendi | O gün için "atla" kaydı var |
| `not_confirmed` | Alımı onaylanmadı | Saati geçti, kayıt yok |
| `upcoming` | Henüz saati gelmedi | Saati gelmedi, kayıt yok |

Metinlerde "alınmadı" ya da "güvenli" yok (CLAUDE.md). `not_confirmed` ilacın alınıp alınmadığını söylemez; yalnızca uygulamada onay olmadığını söyler.

**Hangi dozlar listelenir:**
- Yalnız aktif ilaçlar; pasife alınan ilaç görünmez.
- İlaç o günün planlanan saatinden sonra eklendiyse o günün dozu listelenmez (ör. 15:00'te eklenen 09:00 ilacı ertesi günden itibaren görünür). O gün için doz kaydı varsa yine listelenir.

## Erişim

Fonksiyon `can_view_patient(p_patient_id)` ile korunur: hastanın kendisi ve **aktif** bağlantılı yakın görebilir. Veriyi çağıranın yetkisiyle (RLS) okur.

İzni olmayan çağrı boş liste değil, hata alır:

| Durum | SQLSTATE | Mesaj |
|---|---|---|
| Bağlantısı iptal edilmiş, bekleyen ya da hiç bağlantısı olmayan kullanıcı | `42501` | `hasta_verisine_erisim_yok` |
| `p_patient_id` boş | `22023` | `hasta_belirtilmedi` |
| Oturumsuz (anon) | — | Fonksiyonu çağırma yetkisi yok |

**Melike (#101) için:** `42501` / `hasta_verisine_erisim_yok` gelince "Bu hastanın verisini görme izniniz kaldırıldı" gösterilebilir. Bağlantı kurma ve izni geri alma #99'da (Metehan); izin geri alındığı anda bu fonksiyon hata vermeye başlar.

## Örnek sorgular

SQL Editor'de (yakın olarak oturum açmış gibi):
```sql
begin;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"<yakın id>","role":"authenticated"}', true);
select product_name, dose_label, scheduled_time, status, status_label, recorded_at
from public.patient_daily_summary('<hasta id>');                    -- bugün
select * from public.patient_daily_summary('<hasta id>', date '2026-12-06');  -- belirli gün
rollback;
```

Uygulamadan (Dart):
```dart
final rows = await supabase.rpc('patient_daily_summary', params: {
  'p_patient_id': patientId,
  // 'p_date': '2026-12-06',  // verilmezse bugün
});
```

Örnek çıktı (yerel kopyada gerçek ürünlerle, yakın olarak, 6 Aralık):

| product_name | dose_label | scheduled_time | status | status_label | recorded_at |
|---|---|---|---|---|---|
| PAROL 500 MG TABLET, 30 ADET | 1 tablet | 09:00 | taken | Doz onaylandı | 2026-12-06 09:04+03 |
| TAMOXIFEN 10 MG TABLET, 30 ADET | 1 tablet | 13:00 | not_confirmed | Alımı onaylanmadı | |
| CITOLES 10 MG FILM KAPLI TABLET, 28 ADET | 1 tablet | 21:00 | not_confirmed | Alımı onaylanmadı | |

## ilac-dev'e uygulama (ekip onayından sonra)

1. SQL Editor'de `20261209_010_patient_daily_summary.sql` dosyasının tamamını çalıştır.
2. Takip tablosuna kaydet (docs/19 §9):
   `insert into supabase_migrations.schema_migrations (version, name) values ('20261209', '010_patient_daily_summary');`
3. `supabase/tests/patient_daily_summary.sql` dosyasını çalıştır; sonda `GÜNLÜK ÖZET SENARYOLARI GEÇTİ` görünmeli (rollback, veri bırakmaz).

**Geri alma:**
```sql
drop function if exists public.patient_daily_summary(uuid, date);
```

## Testler

`supabase/tests/patient_daily_summary.sql` (CI'daki SQL testleriyle birlikte çalışır). Saat karşılaştırması gerçek saate göre yapıldığı için durumlar iki gün önce ve iki gün sonra üzerinden denenir.

| Bölüm | Kontrol |
|---|---|
| 1a–1f | Geçmiş gün: satır sayısı ve saat sırası · `taken`, `skipped`, `not_confirmed` ve metinleri · ilaç adı · kayıt zamanı · pasif ilaç ve sonradan eklenen ilaç yok |
| 2a–2b | Gelecek gün: bütün dozlar `upcoming` / "Henüz saati gelmedi" |
| 3a–3b | Aktif yakın hastayla aynı özeti görüyor · tarih verilmeden (bugün) çağrılabiliyor |
| 4a–4f | İptal edilmiş, bekleyen, ilgisiz ve başka hastanın yakını `42501` alıyor · boş hasta `22023` · anon çağıramıyor |
| 5a–5b | Metinlerde ve fonksiyon tanımında "alınmadı" / "güvenli" yok |
