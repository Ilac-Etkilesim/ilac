# Haftalık Liderlik Raporu — Sprint 4

**Dönem:** 30 Kasım – 6 Aralık 2026 · **Sprint:** 4 ("etkileşim kontrolünün uygulamaya bağlanması") · **Lider:** Metehan
**Depo:** https://github.com/Ilac-Etkilesim/ilac · **Liderlik Issue'su:** #52 · **Devralan lider (Sprint 5):** Afra · **Rapor tarihi:** 6 Aralık 2026

Bu belgedeki PR, Issue ve CI durumları 6 Aralık 2026'da GitHub'dan ve `git` geçmişinden okundu. Kanıtı bulunmayan durumlar "doğrulanmadı" olarak yazıldı.

*Belge numarası notu:* `docs/16`, `docs/17`, `docs/19` ve `docs/20` `dev`'de kullanıldığı için bu rapor `docs/18` olarak numaralandı. Açık PR #91 de `docs/18_...` numaralı bir belge ekliyor (bkz. 8. bölüm).

---

## 1. Yönetici özeti

Sprint 4'ün teması, okutulan ilacın etkileşim kontrolünü uygulamaya bağlamaktı (GTIN → katalog → `check_drug_risk()` → ekranda uyarı) ve eksik veri durumunu kullanıcıya göstermekti (#52).

Sprint içinde **8 PR `dev`'e birleşti:** 4 Aralık'ta #68, #37, #41, #81, #80, #43; 6 Aralık'ta #78 ve #82. `dev`'in son commit'i `1c08035` (6 Aralık); bu commit'te `analyze-and-test`, `build-apk` ve `sql-tests` başarılı.

Zincirin durumu (6 Aralık, `dev`):

- **`dev`'de olanlar:** katalog servisi (#37), tarama sonucunda ürün adı ve etken madde (#41), risk uyarısı arayüzü ve `RiskResult` modeli (#81), kaynaklı ilk 10 etkileşim kuralının SQL dosyası ve testi (#78), SQL testlerinin CI'da çalışması (#68).
- **`dev`'de olmayan halka:** `check_drug_risk()` fonksiyonunu çağıran Flutter servisi. PR #86 (Melike, #54) bunu ekliyor, ancak açık ve henüz incelenmedi. `dev`'deki `lib/ui/medication_app.dart` dosyası tarama sonucuna risk bilgisi geçirmiyor.

**Sonuç: GTIN → katalog → `check_drug_risk()` → ekranda uyarı zinciri 6 Aralık itibarıyla `dev`'de uçtan uca bağlı değildir.** Son halka PR #86'dadır. Ayrıca kaynaklı kuralların `ilac-dev` veritabanına kalıcı olarak yüklendiği **doğrulanmadı**: #53 ve #79 yorumlarındaki denemeler rollback ile yapıldı. #86 birleşse bile canlı ortamda risk sonucunun görünmesi bu yüklemeye bağlıdır.

Gerçek ilaç kutusunun kamerayla okutulması ve fiziksel telefonla ortak test oturumu bu sprintte de gerçekleşmedi (#58'de kayıt yok).

**Süreç notu:** Sprint 4 görevleri sprint başında ekiple sözlü olarak paylaşıldı; GitHub Issue'ları (#52–#59) 3 Aralık'ta açıldı. Sonraki sprintlerde Issue'ların ilk gün açılması takibi kolaylaştıracaktır.

---

## 2. Hedef ve gerçekleşme

Sprint 4 hedefi (#52): *"Okutulan ilacın etkileşim kontrolünün uygulamaya bağlanması (GTIN → katalog → `check_drug_risk()` → ekranda uyarı) ve eksik veri durumunun gösterimi."*

| Hedef parçası | Durum (6 Aralık) | Kanıt |
|---|---|---|
| GTIN → katalog (Flutter servisi) | ✅ `dev`'de | PR #37, 4 Aralık birleşti |
| Tarama sonucunda ürün adı + etken madde | ✅ `dev`'de | PR #41, 4 Aralık birleşti |
| GS1/FNC1 ayrıştırma düzeltmesi | ✅ `dev`'de | PR #43, 4 Aralık birleşti; `scanner_page.dart` çakışması birleştirme öncesi çözüldü (`c53f61d`) |
| Kaynaklı etkileşim kuralları (SQL) | ✅ `dev`'de (dosya olarak) | PR #78, 6 Aralık birleşti (10 kural, K01–K10). `ilac-dev`'e kalıcı yükleme **doğrulanmadı** |
| `check_drug_risk()` Flutter köprüsü | 🟡 PR açık, inceleme yok | PR #86 (5 Aralık), CI başarılı, istenen inceleyen: Afra |
| Ekranda risk uyarısı | 🟡 Arayüz `dev`'de, servise bağlı değil | PR #81, 4 Aralık birleşti; bağlantı PR #86'da |
| Eksik veri durumunun gösterimi | 🟡 Arayüz `dev`'de, servise bağlı değil | PR #81: `not_evaluated` / `demo_only` / `product_not_found` / sorgulanamadı → "Kontrol tamamlanamadı" |
| SQL testleri CI'da | ✅ `dev`'de | PR #68, 4 Aralık birleşti; #57 5 Aralık kapandı |
| Gerçek cihazda uçtan uca test | ❌ Ortak oturum yok | #58'de kayıt yok; yalnız lider testi (3 Aralık, bkz. 5. bölüm) |

---

## 3. #52 kabul kriterleri

| # | Kabul kriteri (#52) | Durum (6 Aralık) | Kanıt / açıklama |
|---|---|---|---|
| 1 | 7 görev Issue'su takip edildi, tıkanan iş sprint içinde bölündü veya devredildi | 🟡 Kısmi | 4 görevin PR'ı `dev`'e birleşti (#53→#78, #55→#81, #57→#68, #59→#80). #54'ün PR'ı açık (#86). #56 için #43 dışında PR yok; #58'de etkinlik yok. Tıkanan işin bölündüğüne veya devredildiğine dair Issue kaydı **doğrulanmadı**. |
| 2 | Sprint 3'ten devreden PR'lar (#37, #41, #43) sonuçlandırıldı | ✅ Karşılandı | Üçü de 4 Aralık'ta `dev`'e birleşti. |
| 3 | PR'ları birleştiği hâlde açık kalan Issue'lar (#30, #33, #34) kapatıldı | ✅ Karşılandı | #30 (3 Aralık), #33 (4 Aralık), #34 (5 Aralık) kapandı. Not: `main` hâlâ `dev`'in 89 commit gerisinde; kararlı sürüm Sprint 5'te #67'nin konusu. |
| 4 | Açılan PR'lar süreç olarak onaylandı (teknik incelemeyi konu sahibi başka bir üye yaptı) | 🟡 Kısmi | Birleşen 8 PR'ın hepsinde APPROVED inceleme var. #78 ve #82'yi Eray onayladı (5 Aralık). 4 Aralık'ta birleşen 6 PR'da (#68, #37, #41, #81, #80, #43) GitHub'da kayıtlı onay liderin süreç onayıdır; ayrı bir üyenin teknik inceleme onayı kayıtlı değil (#41'de Melike'nin 23 Kasım tarihli inceleme yorumu var). |
| 5 | Fiziksel Android telefonla test oturumunun tarihi, saati ve katılımcıları belirlendi (#58) | ❌ Karşılanmadı | #58'de yorum yok, Issue 3 Aralık'tan beri güncellenmedi. Oturum tarihi/saati/katılımcıları **doğrulanmadı**. |
| 6 | Sprint 4 haftalık liderlik raporu yazıldı ve Sprint 5 liderine devredildi | ✅ Yazıldı | Bu belge; PR #83 üzerinden. Devir notları 9. bölümde. |

---

## 4. Ölçülebilir çıktılar

| Gösterge | Sprint başı (30 Kasım) | Sprint sonu (6 Aralık) |
|---|---|---|
| `dev` son commit | `7caf1fb` (24 Kasım) | `1c08035` (6 Aralık) |
| `dev`'e birleşen PR (sprint içinde) | — | **8** (#68, #37, #41, #81, #80, #43, #78, #82) |
| `dev`'e giren commit | — | 40 (23'ü birleştirme commit'i değil) |
| `dev`'deki Dart test dosyası (`test/*_test.dart`) | 6 | 13 |
| `dev`'deki SQL test dosyası (`supabase/tests/`) | 3 | 5 |
| `dev` son commit'inde CI | — | `analyze-and-test`, `build-apk`, `sql-tests` başarılı |
| Sprint içinde açılan PR | — | 17 (#68–#92 arasındaki PR'lar; #69 deneme PR'ı, birleştirilmedi; #90 `dev`'e değil #89'un dalına birleşti) |
| Açık PR | 5 | 12 (#20, #28, #79, #83, #84, #85, #86, #87, #88, #89, #91, #92) |
| Sprint 4 görev Issue'su | — | 8; 1 kapalı (#57), 7 açık |
| Sprint içinde kapanan Sprint 3 Issue'su | — | 4 (#30, #31, #33, #34) |
| `main`'in `dev`'e göre durumu | 49 commit geride | 89 commit geride |
| Fiziksel telefonda test | yapılmadı | 1 (lider, 3 Aralık; Issue'ya yazılmadı) |
| Gerçek ilaç kutusundan kamera okuması | yapılmadı | **yapılmadı** |

---

## 5. Lider cihaz testi (3 Aralık)

Lider, 3 Aralık'ta fiziksel bir telefonda (V2529, Android 16) o günkü `dev` + PR #41 birleştirilmiş **yerel** derlemeyi denedi. Bu test bir Issue'ya yazılmadı; #58'e eklenmesi önerilir.

| Senaryo | Sonuç |
|---|---|
| Uygulama açılışı | Çalıştı |
| Giriş | Çalıştı |
| Doz onayı ve geri alma | Çalıştı |
| Tarayıcı ekranı ve elle GTIN girişi | Çalıştı |
| DEMO GTIN ile katalog sorgusu | Ürün adı ve etken madde **DEMO etiketiyle** gösterildi |
| Etkileşim kontrolü | Sonuç ekranı etkileşim kontrolünün bağlı olmadığını yazdı (beklenen; #54 yoktu) |
| Gerçek ilaç kutusunun kamerayla okutulması | **Denenmedi** |

4 ve 6 Aralık birleştirmelerinden sonraki `dev` sürümü fiziksel cihazda denenmedi (**doğrulanmadı**).

Bu test bir derleme ve davranış kontrolüdür; ilaç bilgisinin doğruluğunu veya etkileşim sonucunun eksiksizliğini göstermez.

---

## 6. Kişi bazında durum

| Kişi | Sprint 4 görevi | Durum (6 Aralık) | Kanıt |
|---|---|---|---|
| **Metehan** | #52 liderlik | 🟡 Kısmi | 8 PR'ın `dev`'e birleşmesi (6'sı 4 Aralık'ta lider onayıyla), lider cihaz testi (3 Aralık), bu rapor. #52 kriterleri: 3 karşılandı, 2 kısmi, 1 karşılanmadı (3. bölüm). Ayrıca Sprint 5 görevi #64 için PR #82 (confirm_dose) hazırlandı; Eray onayladı (5 Aralık), 6 Aralık'ta birleşti. Migration `ilac-dev`'e uygulanmadı, ekip onayı bekliyor (`docs/20`). |
| **Ali** | #53 kaynaklı etkileşim kuralları | 🟢 PR birleşti | PR #78, Eray onayı (5 Aralık), 6 Aralık birleşti; CI'da SQL testinden önce test kataloğu ve seed'ler yükleniyor (`d66ded3`, `supabase/ci/test_katalog.sql`). #53 Issue'su açık kaldı (PR `dev`'e birleştiği için "Closes" kendiliğinden kapatmadı). Sprint 5 işi #63 için taslak PR #79 açık. |
| **Melike** | #54 Flutter risk servisi | 🟡 PR açık | PR #86 (5 Aralık), CI başarılı, istenen inceleyen Afra, inceleme yok. Sprint 3 PR'ı #37 birleşti, #31 5 Aralık kapandı. Ek açık PR'lar: #85 (iki onaylı), #87, #88, #89, #91, #92. |
| **Afra** | #55 risk uyarısı ekranı | 🟢 PR birleşti | PR #81, 4 Aralık birleşti; widget testleri dahil. PR'da ekran görüntüleri "eklenecek" olarak işaretsizdi; eklendiği **doğrulanmadı**. #55 Issue'su açık. Sprint 3 PR'ı #41 birleşti (#32 Issue'su açık). Sprint 7 işi #75 için PR #84 açık. |
| **Gizem** | #56 GTIN doğrulama / elle giriş hataları | 🟡 Kısmi | Kriterlerden biri olan PR #43 4 Aralık'ta birleşti. #56'ya özgü başka PR veya Issue yorumu yok; diğer kriterler (hata mesajları, 10 test vektörü) **doğrulanmadı**. |
| **Eray** | #57 SQL testleri CI'da | ✅ Tamamlandı | PR #68 4 Aralık birleşti, #57 5 Aralık kapandı. #34 5 Aralık kapandı. #78, #82 ve #85 için teknik inceleme onayı verdi. |
| **Ahmet** | #58 gerçek cihaz testi | ❌ Kanıt yok | #58'de yorum yok, PR yok; #35 (Sprint 3) açık. PR #87'de istenen inceleyenlerden biri; inceleme kaydı yok. |
| **Merve** | #59 hatırlatmalar: yeniden başlatma, izin reddi | 🟢 PR birleşti | PR #80 4 Aralık birleşti; testler emülatörde yapıldı (fiziksel cihazda **doğrulanmadı**). #59 Issue'su açık (PR'da "Closes" yoktu). Sprint 5 işi #65 için PR #90, `dev`'e değil #89'un dalına birleşti (5 Aralık). |

*Not:* Merve 3 Aralık'ta "iki cihazlı demo" başlıklı #44–#51'i açıp aynı gün kapattı; bu setin amacı Issue'larda açıklanmadığı için değerlendirilmedi (**doğrulanmadı**).

---

## 7. Bu hafta alınan kararlar

1. **Sprint 4 görevlerinde lider teknik geliştirme yapmadı** (#52). Lider, Sprint 5 görevi #64'ü (PR #82) erken hazırladı; teknik incelemesini ve onayını Eray yaptı.
2. **Kural kaynağı olarak lisansı belirsiz veri kullanılmadı.** PR #78'e göre ONC CSV'sinin deposunda lisans olmadığı için kullanılmadı; kurallar FDA onaylı prospektüslerdeki birlikte kullanım uyarılarına dayandırıldı, açıklamalar kendi kısa Türkçe özetlerimiz.
3. **Kayıt yokluğu "etkileşim yok" sayılmıyor.** PR #81, kuralı bulunmayan veya sorgulanamayan her durumda "Kontrol tamamlanamadı" yazıyor; "güvenli" veya "etkileşim yok" ifadesi kullanılmıyor.
4. **`ilac-dev`'e migration uygulanması ekip onayına bağlı.** `docs/20`'ye göre 005 (`confirm_dose`) migration'ı `ilac-dev`'e uygulanmadı. #53 ve #79 yorumlarına göre kural denemeleri rollback ile yapıldı.
5. **`scanner_page.dart` çakışması `dev`'deki metin korunarak çözüldü** (#43, `c53f61d`).

---

## 8. Riskler

| # | Bulgu | Önem | Durum / kanıt |
|---|---|---|---|
| 1 | Sprint temasının son halkası (`check_drug_risk()` çağrısı) `dev`'de değil | 🔴 Yüksek | PR #86 açık, inceleme yok; `dev`'deki `medication_app.dart` risk bilgisi geçirmiyor |
| 2 | Kaynaklı kuralların ve 005 migration'ının `ilac-dev`'de kalıcı olarak bulunduğu doğrulanmadı; uygulama `dev`'e bağlansa da canlı ortam farklı olabilir | 🟠 Orta | #53/#79 yorumları (rollback), `docs/20` |
| 3 | `lib/ui/medication_app.dart` çakışması: #86, #84 ve #89 birbirleriyle çakışıyor | 🟠 Orta | `git merge-tree` denemesi, 6 Aralık; üçü de `dev` ile tek başına çakışmasız |
| 4 | Gerçek ilaç kutusu kamerayla hâlâ okutulmadı; fiziksel telefon oturumu planlanmadı | 🟠 Orta | #35, #58 açık |
| 5 | PR'ı birleşen Issue'lar açık kaldı (#32, #53, #55, #59); "Closes" yalnız varsayılan dala (`main`) birleşince çalışıyor | 🟡 Düşük | Issue durumları, 6 Aralık |
| 6 | #88 ve #89 `dev`'i değil başka bir PR dalını hedefliyor; bu PR'larda CI çalışmadı | 🟠 Orta | PR #88 → `feature/melike-medication-service`, PR #89 → `feature/melike-supabase-baglanti`; check-run yok |
| 7 | `main`, `dev`'in 89 commit gerisinde | 🟠 Orta | #67 (Sprint 5) |
| 8 | Belge ve migration numarası tekrarları: #91 (`docs/14`, `16`, `17`, `18`), #89 zinciri (`docs/20`, `21`; `dev`'de `docs/20` var), #85 (`..._005_...`; `dev`'de `20261205_005_confirm_dose.sql` var) | 🟡 Düşük | Dal içerikleri; dosya adları farklı olduğu için `git` çakışması değil, numara karışıklığı |
| 9 | PR #79'da derleme artığı `tools/__pycache__/build_catalog.cpython-313.pyc`; `.gitignore` `__pycache__`'i kapsamıyor | 🟡 Düşük | `git diff --stat origin/dev...origin/feature/ali-kural-genisletme` |
| 10 | Katalogdaki yazım farkları (ör. `klaritromisin` / `clarithromycin`) aynı kuralı birden çok satıra bölüyor | 🟡 Düşük | PR #78 açıklaması; ad birleştirme PR #79'da (taslak) |

---

## 9. Sprint 5 liderine devir (Afra)

### 9.1 Açık PR'lar ve önerilen birleştirme sırası

Çakışma bilgileri 6 Aralık'ta `git merge-tree` ile dalların `dev` ve birbirleriyle denenmesinden çıkarıldı; paylaşılan hiçbir dala birleştirme yapılmadı. "Geride" sütunu `origin/dev`'e göre commit sayısıdır. 6 Aralık'taki #78 ve #82 birleşmelerinden önce açılan PR'ların CI'ı güncel `dev` üzerinde yeniden çalışmadı.

| Sıra | PR | Sahip | Geride / çakışma | CI | İnceleme | Öneri ve gerekçe |
|---|---|---|---|---|---|---|
| 1 | #85 `rls_auto_enable()` yetki geri alma | Melike | 12 geride; `dev` ile çakışma yok | ✅ (`sql-tests` dahil, 5 Aralık) | Eray APPROVED (5 Aralık), Metehan APPROVED (6 Aralık) | **Birleşmeye hazır.** Tek dosyalık güvenlik düzeltmesi; `dev`'den güncellenip CI'ın yeniden geçtiği görülsün. Migration numarası (005) `dev`'deki confirm_dose ile aynı; dosya adları tarihle farklı. |
| 2 | #86 `check_drug_risk` köprüsü (#54) | Melike | 12 geride; `dev` ile çakışma yok; #84 ve #89 ile `medication_app.dart` çakışması | ✅ (5 Aralık) | istenen: Afra; inceleme yok | **Öncelikli inceleme.** Sprint 4 temasını tamamlayan halka; #84 ve #89'dan önce birleşirse çakışmayı o PR'lar çözer. |
| 3 | #87 MedicationService (#61 kısmi) | Melike | 12 geride; çakışma yok | ✅ (5 Aralık) | istenen: Ahmet, Gizem, Merve; inceleme yok | **İnceleme gerekli.** #88 ve #89 bu dala dayanıyor; #62 ve #65 bu servisi bekliyor. |
| 4 | #88 Supabase bağlantı yapılandırması | Melike | `dev`'e göre 12 geride, çakışma yok; hedef dal #87'nin dalı | CI çalışmadı | inceleme yok | #87 birleşince **hedef dalı `dev`'e çevrilsin**, CI çalışsın, sonra inceleme. |
| 5 | #89 Hasta ekranı sunucuya bağlı (#61) | Melike | `dev`'e göre 12 geride; #86 ve #84 ile `medication_app.dart` çakışması; hedef dal #88'in dalı; #90'ın (Merve) değişikliklerini içeriyor | CI çalışmadı | istenen: Afra; inceleme yok | #88'den sonra **hedef dal `dev`'e çevrilsin**, `dev`'den güncellensin; `docs/20`/`21` numaraları değiştirilsin. 21 dosyalık büyük PR; inceleme için zaman ayrılmalı. |
| 6 | #84 Uyarı geçmişi ekranı (#75, Sprint 7) | Afra | 12 geride; #86 ve #89 ile `medication_app.dart` çakışması | ✅ (4 Aralık) | yalnız bot yorumu | Sprint 7 işi; #86 ve #89'dan sonra güncellenip incelensin. Ekran görüntüleri PR'da eksik. |
| 7 | #92 FCM cihaz kaydı servisi (#74 kısmi, Sprint 7) | Melike | 12 geride; çakışma yok | ✅ (5 Aralık) | inceleme yok | Sprint 7 işi; `docs/26` sözleşme taslağı Eray'ın (#73) görüşünü bekliyor. Beklet. |
| 8 | #79 İkinci kural seti K11–K24 (#63) | Ali | 39 geride; çakışma yok; **taslak** | ✅ (4 Aralık; `sql-tests` çalışmadı) | istenen: Metehan; inceleme yok | `dev`'den güncellensin ki `sql-tests` çalışsın; `.pyc` dosyası çıkarılsın; taslaktan çıkınca incelensin. |
| 9 | #91 Sunum belgeleri ve diyagramlar | Melike | 12 geride; çakışma yok | ✅ (5 Aralık) | inceleme yok | Birleşmeden önce `14`, `16`, `17`, `18` numaraları değiştirilsin (PR'ın kendisi de bunu not ediyor). |
| 10 | #20 Teknik doğrulama dosyası | Melike | 65 geride; çakışma yok | ✅ (27 Ekim) | inceleme yok | **Ekip kararı:** içerik 27 Ekim tarihli; `docs/15` numarası `dev`'dekiyle aynı. |
| 11 | #28 Mobil giriş ekran görüntüleri | Melike | 48 geride; çakışma yok | ✅ (12 Kasım) | inceleme yok | **Ekip kararı:** `docs/16` numarası `dev`'de kullanılıyor; numara değişince birleşebilir. |
| — | #83 Bu rapor | Metehan | taslak | — | — | Rapor kesinleştiğinde inceleme ve birleşme. |

Özet sıra: **#85 → #86 → #87 → #88 → #89 → #84**; #92, #79, #91 ön koşulları tamamlanınca; #20 ve #28 ekip kararına bağlı.

### 9.2 Açık işler ve bağımlılıklar

1. **PR #86'nın incelenmesi** Sprint 4 temasını tamamlar. Ardından GTIN → katalog → `check_drug_risk()` → ekranda uyarı zinciri bir cihazda denenmeli.
2. **`ilac-dev` durumu:** kaynaklı kuralların (`interaction_rules_kaynakli.sql`) ve 005 migration'ının `ilac-dev`'e uygulanması ekip onayı bekliyor; uygulanınca `docs/20`'deki tablo güncellenmeli.
3. **Fiziksel telefon test oturumu:** tarih, saat ve katılımcılar belirlenmedi (**doğrulanmadı**). #58 ve #35 açık; gerçek ilaç kutusu okuması yapılmadı. Liderin 3 Aralık testi #58'e yazılmalı.
4. **Açık kalan Issue'lar:** PR'ı birleşen #32, #53, #55 ve #59 elle kapatılabilir. #29 (Sprint 3 liderliği) ve #7 açık.
5. **#56 (Gizem):** #43 dışındaki kriterler için kanıt yok; Sprint 5'te kapsamın yeniden yazılması önerilir.
6. **Sprint 5 bağımlılıkları:** #62 ("Listeme ekle") #86 ve #87'ye, #65 #87'ye bağlı; #61 #87 → #88 → #89 zinciriyle ilerliyor; #64 PR #82 ile `dev`'de.
7. **#67:** `main`, `dev`'in 89 commit gerisinde; ilk kararlı sürüm bu Issue'da.

### 9.3 Süreç önerisi

- Sprint görev Issue'ları sprintin ilk günü açılsın.
- Her PR için teknik inceleyen kişi PR açılırken istenen inceleyen olarak eklensin; teknik onay ve liderin süreç onayı GitHub'da ayrı ayrı görünsün.
- Bağlı (stacked) PR'lar mümkünse doğrudan `dev`'i hedeflesin; başka dalı hedefleyen PR'larda CI çalışmıyor.
- Belge ve migration numarası almadan önce `dev` ve açık PR dalları kontrol edilsin.

---

## 10. Rapor kapanışı

Bu rapor Sprint 4'ün son günü olan 6 Aralık 2026'da, o gün GitHub'dan ve `git` geçmişinden okunan verilerle kesinleştirildi (`dev`: `1c08035`). Bu tarihten sonraki birleştirme ve Issue değişiklikleri Sprint 5 raporunda izlenecek.

---

## 11. Ekler (doğrulanabilir kanıtlar)

- Sprint içinde `dev`'e birleşen PR'lar: #68, #37, #41, #81, #80, #43 (4 Aralık); #78, #82 (6 Aralık)
- Açık PR'lar: #20, #28, #79, #83, #84, #85, #86, #87, #88, #89, #91, #92 · Birleştirilmeyen deneme PR'ı: #69 · `dev` dışındaki dala birleşen: #90
- Sprint 4 Issue'ları: #52–#59 (3 Aralık'ta açıldı); kapalı: #57
- Sprint içinde kapanan Sprint 3 Issue'ları: #30 (3 Aralık), #33 (4 Aralık), #31 ve #34 (5 Aralık)
- CI kanıtı: #57 yorumu (yeşil `sql-tests` ve #69 kırmızı denemesi); `dev` `1c08035` üzerinde üç kontrol başarılı
- Kural denemeleri: #53 yorumu (3 Aralık), #79 yorumu (4 Aralık), ikisi de rollback ile
- Migration durumu: `docs/20` (005 `ilac-dev`'e uygulanmadı)
- Sonraki sprint Issue'ları: Sprint 5 #60–#67 (Afra), Sprint 7 #70–#77 (Merve)

**Tıbbi sınır hatırlatması:** Lider cihaz testinde kullanılan GTIN DEMO/temsilidir ve ekranda DEMO etiketiyle gösterildi. Kaynaklı kurallar bile verinin eksiksizliğini veya %100 doğruluğu garanti etmez. `dev`'deki risk arayüzü, kuralı bulunmayan veya sorgulanamayan durumda "etkileşim yok" demez, "kontrol tamamlanamadı" der. Bu rapor hiçbir ürün veya ilaç çifti için güvenlik değerlendirmesi içermez.
