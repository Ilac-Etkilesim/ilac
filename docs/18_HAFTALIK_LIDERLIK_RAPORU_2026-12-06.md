# Haftalık Liderlik Raporu — Sprint 4

**Dönem:** 30 Kasım – 6 Aralık 2026 · **Sprint:** 4 ("etkileşim kontrolünün uygulamaya bağlanması") · **Lider:** Metehan
**Depo:** https://github.com/Ilac-Etkilesim/ilac · **Liderlik Issue'su:** #52 · **Devralan lider (Sprint 5):** Afra

> **4 Aralık itibarıyla ara durum; 6 Aralık'ta kesinleştirilecek.**
> Bu belgedeki tüm PR, Issue ve CI durumları 4 Aralık 2026 tarihinde GitHub'dan ve `git` geçmişinden okunmuştur. Sprint bitmeden değişebilecek alanlar 10. bölümde ayrıca listelenmiştir. Kanıtı bulunmayan durumlar "doğrulanmadı" olarak yazılmıştır.

*Belge numarası notu:* `docs/16` (#28, #80) ve `docs/17` (#41, #81) açık PR dallarında kullanıldığı için bu rapor `docs/18` olarak numaralandı.

---

## 1. Yönetici özeti

Sprint 4'ün teması, okutulan ilacın etkileşim kontrolünü uygulamaya bağlamaktı (GTIN → katalog → `check_drug_risk()` → ekranda uyarı) ve eksik veri durumunu kullanıcıya göstermekti (#52).

4 Aralık itibarıyla **bu zincir uygulamada uçtan uca bağlı değildir.** Parçaların bir kısmı PR olarak hazır, ancak hiçbiri `dev`'e birleşmedi:

- Sunucu tarafında kaynaklı ilk 10 etkileşim kuralı hazır (PR #78) ve `ilac-dev` üzerinde geri alınan (rollback) bir işlemle denendi (#53 yorumu, 3 Aralık).
- Ekranda risk uyarısı arayüzü ve veri modeli hazır (PR #81), fakat `check_drug_risk()` çağrısını yapacak Flutter risk servisi (#54) için PR yok. PR #81 bu çağrıyı bilerek yazmadığını belirtiyor.
- SQL testlerini CI'da çalıştıran iş akışı hazır (PR #68); yeşil ve bilerek kırmızıya düşürülmüş (#69, birleştirilmedi) iki çalıştırma kanıtı #57'de var.
- Hatırlatma güvenilirliği işi hazır (PR #80), emülatörde test edildi.

**`dev` dalı 24 Kasım'dan (son commit `7caf1fb`, PR #40 birleşmesi) bu yana değişmedi.** Sprint 3'ten devreden üç PR (#37, #41, #43) dahil açık 10 PR'ın hiçbirinde bir ekip üyesinin onay (APPROVED) incelemesi yok. Tüm açık PR'ların son CI çalıştırması başarılı.

**Süreç notu:** Sprint 4 görevleri sprint başında ekiple sözlü olarak paylaşıldı; GitHub Issue'ları (#52–#59) 3 Aralık'ta açıldı. Sonraki sprintlerde Issue'ların ilk gün açılması takibi kolaylaştıracaktır.

**Ara sonuç: Sprint teması 4 Aralık itibarıyla gerçekleşmedi; parçalar inceleme ve birleştirme bekliyor. Asıl darboğaz kod yazımı değil, inceleme ve birleştirme.**

---

## 2. Hedef ve gerçekleşme

Sprint 4 hedefi (#52): *"Okutulan ilacın etkileşim kontrolünün uygulamaya bağlanması (GTIN → katalog → `check_drug_risk()` → ekranda uyarı) ve eksik veri durumunun gösterimi."*

| Hedef parçası | Durum (4 Aralık) | Kanıt |
|---|---|---|
| GTIN → katalog (Flutter servisi) | 🟡 PR hazır, birleşmedi | PR #37 (23 Kasım'dan beri açık, CI yeşil, onay yok) |
| Tarama sonucunda ürün adı + etken madde | 🟡 PR hazır, birleşmedi | PR #41; `dev` ile çakışma 4 Aralık'ta `71eb80a` ile çözüldü, CI yeşil, onay yok |
| Kaynaklı etkileşim kuralları (sunucu) | 🟡 PR hazır, birleşmedi | PR #78 (10 kural), #53 yorumunda `ilac-dev` deneme çıktısı |
| `check_drug_risk()` Flutter köprüsü | ❌ Başlamadı (kanıt yok) | #54'e bağlı PR yok, Issue'da yorum yok |
| Ekranda risk uyarısı | 🟡 Arayüz hazır, servis bağlı değil | PR #81; RPC çağrısı #54'e bırakılmış, ekran görüntüleri eksik (PR açıklamasında işaretsiz) |
| Eksik veri durumunun gösterimi | 🟡 Arayüzde var, birleşmedi | PR #81: `not_evaluated` / `demo_only` / `product_not_found` / sorgulanamadı → "Kontrol tamamlanamadı" |
| SQL testleri CI'da | 🟡 PR hazır, birleşmedi | PR #68; `sql-tests` yeşil, kırmızı deneme #69 |
| Gerçek cihazda uçtan uca test | 🟡 Kısmi | Lider cihaz testi 3 Aralık (bkz. 5. bölüm); #58'de kayıt yok, gerçek kutu okutulmadı |

---

## 3. #52 kabul kriterleri

| # | Kabul kriteri (#52) | Durum (4 Aralık) | Kanıt / açıklama |
|---|---|---|---|
| 1 | 7 görev Issue'su takip edildi, tıkanan iş sprint içinde bölündü veya devredildi | 🟡 Kısmi | Issue'lar 3 Aralık'ta açıldı. 4'ünün bağlı PR'ı var (#53→#78, #55→#81, #57→#68, #59→#80). #54, #56, #58 için PR yok. Tıkanan işin bölündüğüne veya devredildiğine dair Issue kaydı **doğrulanmadı**. |
| 2 | Sprint 3'ten devreden PR'lar (#37, #41, #43) sonuçlandırıldı | ❌ Karşılanmadı | Üçü de açık. #41'in çakışması çözüldü; #41 ile #43 arasında `lib/ui/scanner_page.dart` çakışması var (bkz. 8. bölüm). |
| 3 | PR'ları birleştiği hâlde açık kalan Issue'lar (#30, #33, #34) kapatıldı | 🟡 Kısmi (2/3) | #30 kapandı (3 Aralık), #33 kapandı (4 Aralık). #34 açık: `dev → main` maddesi işaretsiz; `main`, `dev`'in 49 commit gerisinde. Eray #57 altında #34'ün kapatılmasını istedi (3 Aralık). |
| 4 | Açılan PR'lar süreç olarak onaylandı (teknik incelemeyi konu sahibi başka bir üye yaptı) | ❌ Karşılanmadı | Açık 10 PR'da APPROVED inceleme yok. Mevcut incelemeler: #37'de liderin yorumu (23 Kasım), #41'de Melike'nin yorumu (23 Kasım) ve otomatik bot yorumları (#41, #81). |
| 5 | Fiziksel Android telefonla test oturumunun tarihi, saati ve katılımcıları belirlendi (#58) | ❌ Karşılanmadı | #58'de yorum yok; oturum tarihi/saati/katılımcıları **doğrulanmadı**. Liderin tek kişilik cihaz testi (3 Aralık) bu kriterin yerine geçmez. |
| 6 | Sprint 4 haftalık liderlik raporu yazıldı ve Sprint 5 liderine devredildi | 🟡 Devam | Bu belge (ara durum). 6 Aralık'ta kesinleştirilip Afra'ya devredilecek. |

---

## 4. Ölçülebilir çıktılar

| Gösterge | Sprint başı (30 Kasım) | 4 Aralık |
|---|---|---|
| `dev`'e birleşen PR (sprint içinde) | — | **0** (`dev` son commit 24 Kasım, `7caf1fb`) |
| Sprint içinde açılan PR | — | 5 (#68, #78, #79, #80, #81) + 1 deneme PR'ı (#69, birleştirilmedi) |
| Açık PR toplamı | 5 (#20, #28, #37, #41, #43) | 10 |
| Açık PR'larda son CI sonucu | — | 10/10 başarılı |
| APPROVED inceleme alan açık PR | 0 | 0 |
| Sprint 4 görev Issue'su | 0 | 8 açık, 0 kapalı (3 Aralık'ta açıldı) |
| Bağlı PR'ı olan Sprint 4 görevi | — | 4 / 7 (lider görevi hariç) |
| Sprint içinde kapanan Sprint 3 Issue'su | — | 2 (#30, #33) |
| `main`'in `dev`'e göre durumu | 49 commit geride | 49 commit geride |
| Fiziksel telefonda test | yapılmadı | 1 oturum (lider, 3 Aralık; Issue'ya yazılmadı) |
| Gerçek ilaç kutusundan kamera okuması | yapılmadı | **yapılmadı** |

---

## 5. Lider cihaz testi (3 Aralık)

Lider, 3 Aralık'ta fiziksel bir telefonda (V2529, Android 16) `dev` + PR #41 birleştirilmiş **yerel** derlemeyi denedi. Bu test henüz bir Issue'ya yazılmadı; #58'e eklenmesi gerekiyor.

| Senaryo | Sonuç |
|---|---|
| Uygulama açılışı | Çalıştı |
| Giriş | Çalıştı |
| Doz onayı ve geri alma | Çalıştı |
| Tarayıcı ekranı ve elle GTIN girişi | Çalıştı |
| DEMO GTIN ile katalog sorgusu | Ürün adı ve etken madde **DEMO etiketiyle** gösterildi |
| Etkileşim kontrolü | Sonuç ekranı etkileşim kontrolünün bağlı olmadığını yazdı (beklenen; #54 yok) |
| Gerçek ilaç kutusunun kamerayla okutulması | **Denenmedi** |

Ek gözlem: Yalnız `dev` ile (PR #41 olmadan) tarama sonucu, ürün eşleştirmesinin bağlı olmadığını yazıyor. Bu, Sprint 3 çıktısının hâlâ `dev`'e ulaşmadığını gösteriyor.

Bu test bir derleme ve davranış kontrolüdür; ilaç bilgisinin doğruluğunu veya etkileşim sonucunun eksiksizliğini göstermez.

---

## 6. Kişi bazında durum

| Kişi | Sprint 4 görevi | Durum (4 Aralık) | Kanıt |
|---|---|---|---|
| **Metehan** | #52 liderlik | 🟡 Devam | Görev Issue'ları 3 Aralık'ta açıldı; lider cihaz testi 3 Aralık; bu rapor. #52 kriterlerinin 2'si kısmi, 3'ü karşılanmadı (3. bölüm). |
| **Ali** | #53 kaynaklı etkileşim kuralları | 🟡 PR incelemede | PR #78 (3 dosya, +357), CI yeşil (`analyze-and-test`, `build-apk`). `sql-tests` bu PR'da çalışmadı, çünkü iş akışı (#68) henüz `dev`'de yok. #53 yorumunda `ilac-dev` denemesi (rollback): K01, K03, K10 `risk_found`/major; kuralı olmayan çift `not_evaluated`. İnsan incelemesi yok. Ayrıca Sprint 5 işine (#63) erken başlandı: taslak PR #79. |
| **Melike** | #54 Flutter risk servisi | ❌ Başlamadı (kanıt yok) | #54'e bağlı PR veya Issue yorumu yok. Sprint 3'ten devreden PR #37 23 Kasım'dan beri güncellenmedi; `dev` ile güncel ve çakışmasız, yalnız inceleme bekliyor. |
| **Afra** | #55 risk uyarısı ekranı | 🟡 PR incelemede | PR #81 (4 Aralık), CI yeşil; widget testleri eklendi. Eksikler PR'da açıkça yazılı: ekran görüntüleri, RPC çağrısı (#54'e bağlı). #41'in `dev` çakışması 4 Aralık'ta çözüldü. İnsan incelemesi yok. Ayrıca Sprint 5 Issue'larını (#60–#67) 3 Aralık'ta açtı. |
| **Gizem** | #56 GTIN doğrulama / elle giriş hataları | 🟡 Kısmi / doğrulanmadı | #56'ya özgü PR yok. Kriterlerden biri olan PR #43 açık (son commit 30 Kasım, CI yeşil, inceleme yok). Diğer kriterler (hata mesajları, 10 test vektörü) **doğrulanmadı**. |
| **Eray** | #57 SQL testleri CI'da | 🟢 PR hazır, birleşmedi | PR #68 (3 dosya, +231), `sql-tests` yeşil; kırmızı deneme #69 (birleştirilmedi). Bağlantılar #57 yorumunda. İnsan incelemesi yok. |
| **Ahmet** | #58 gerçek cihaz testi | ❌ Başlamadı (kanıt yok) | #58'de yorum yok, PR yok; #35 (Sprint 3) hâlâ açık. |
| **Merve** | #59 hatırlatmalar: yeniden başlatma, izin reddi | 🟡 PR incelemede | PR #80 (11 dosya, +830/−62), CI yeşil. #59'daki tüm kutular işaretli; testler emülatörde yapıldı (fiziksel cihazda **doğrulanmadı**). PR açıklamasında "Closes #59" yok; birleşince Issue kendiliğinden kapanmaz. İnsan incelemesi yok. |

*Not:* Merve 3 Aralık'ta "iki cihazlı demo" başlıklı #44–#51'i açıp aynı gün kapattı; bu setin amacı ve durumu Issue'larda açıklanmadığı için bu raporda değerlendirilmedi (**doğrulanmadı**). Merve ayrıca Sprint 7 Issue'larını (#70–#77) açtı.

---

## 7. Bu hafta alınan kararlar

1. **Lider teknik geliştirme yapmadı** (#52). Lider katkısı: görev Issue'ları, cihaz testi, PR durum takibi ve bu rapor.
2. **Kural kaynağı olarak lisansı belirsiz veri kullanılmadı.** PR #78'e göre ONC CSV'sinin deposunda lisans olmadığı için kullanılmadı; kurallar FDA onaylı prospektüslerdeki birlikte kullanım uyarılarına dayandırıldı, açıklamalar kendi kısa Türkçe özetlerimiz.
3. **Kayıt yokluğu "etkileşim yok" sayılmıyor.** PR #81, kuralı bulunmayan veya sorgulanamayan her durumda "Kontrol tamamlanamadı" yazıyor; "güvenli" veya "etkileşim yok" ifadesi kullanılmıyor. Bu, projenin tıbbi sınır kurallarıyla uyumlu.
4. **`ilac-dev` üzerinde yalnızca geri alınan denemeler yapıldı.** #53 ve #79 yorumlarına göre kurallar transaction içinde yüklenip sonunda rollback yapıldı; uzaktaki veride kalıcı değişiklik bildirilmedi.

---

## 8. Riskler

| # | Bulgu | Önem | Durum / kanıt |
|---|---|---|---|
| 1 | Flutter risk servisi (#54) için PR yok; sprint temasının ana halkası eksik. PR #81 tek başına birleşse de ekranda risk sonucu görünmez. | 🔴 Yüksek | #54 açık, yorum yok; PR #81 açıklaması |
| 2 | İnceleme/birleştirme darboğazı: `dev` 24 Kasım'dan beri değişmedi, 10 açık PR'ın hiçbirinde APPROVED inceleme yok | 🔴 Yüksek | `git log origin/dev`; PR inceleme listeleri |
| 3 | Gerçek ilaç kutusu kamerayla hâlâ okutulmadı (Sprint 1'den beri açık) | 🟠 Orta | #35, #58 açık; lider testi bu senaryoyu kapsamadı |
| 4 | SQL içeren PR'lar (#37, #78, #79) CI'da SQL testinden geçmedi; şimdilik yalnız yazarın yerel/rollback kanıtı var | 🟠 Orta | `sql-tests` yalnız #68'de çalıştı; iş akışı `dev`'de değil |
| 5 | `lib/ui/scanner_page.dart` çakışması: #43 ile #41 (ve #41 üzerine kurulu #81) birlikte birleşemez | 🟠 Orta | `git merge-tree` denemesi, 4 Aralık. #41'in bu dosyadaki değişikliği tek satırlık bilgilendirme metni |
| 6 | Katalogdaki yazım farkları (ör. `klaritromisin` / `clarithromycin`) yüzünden 10 kural çifti 38 satır üretiyor | 🟠 Orta | PR #78 açıklaması; ad birleştirme PR #79'da (taslak, Sprint 5) |
| 7 | `main`, `dev`'in 49 commit gerisinde; kararlı sürüm akışı tanımlanmadı | 🟠 Orta | #34 açık; Sprint 5'te #67 ile ele alınacak |
| 8 | Belge numarası çakışmaları: `docs/15` (#20 ile `dev`), `docs/16` (#28 ve #80), `docs/17` (#41/#81) | 🟡 Düşük | Dal içerikleri, 4 Aralık. Dosya adları farklı olduğu için `git` çakışması değil, numara karışıklığı |
| 9 | PR #79'da derleme artığı `tools/__pycache__/build_catalog.cpython-313.pyc` var; `.gitignore` `__pycache__`'i kapsamıyor | 🟡 Düşük | `git diff --stat origin/dev...origin/feature/ali-kural-genisletme` |
| 10 | Görev Issue'larının sprint başında değil 3 Aralık'ta açılması | 🟡 Düşük (süreç) | #52–#59 oluşturulma tarihi 3 Aralık |

---

## 9. Sprint 5 liderine devir (Afra)

### 9.1 Açık PR'lar ve önerilen birleştirme sırası

Aşağıdaki çakışma bilgileri 4 Aralık'ta `git merge-tree` ile dalların ikili denemesinden çıkarıldı; hiçbir paylaşılan dala birleştirme yapılmadı. "Geride" sütunu `origin/dev`'e göredir.

| Sıra | PR | Sahip | Geride / çakışma | CI | İnceleme | Öneri ve gerekçe |
|---|---|---|---|---|---|---|
| 1 | #68 SQL testleri CI'da (#57) | Eray | 0 geride, çakışma yok | ✅ (`sql-tests` dahil) | yok | **Bir üye incelesin, birleşsin.** Yalnız yeni dosya ekliyor; birleşince sonraki SQL PR'ları CI'da test edilir. |
| 2 | #37 Flutter katalog servisi (#31) | Melike | 0 geride, çakışma yok | ✅ | lider yorumu (23 Kasım), onay yok | **Bir üye incelesin, birleşsin.** #41, #81 ve #54 buna dayanıyor. #68'den sonra `dev`'den güncellenirse migration'ı da `sql-tests`'ten geçer. |
| 3 | #41 Tarama sonucu ekranı (#32) | Afra | 0 geride; #37 ile çakışmıyor (aynı `catalog_service.dart` kopyası); #43 ile `scanner_page.dart` çakışması | ✅ | Melike yorumu (23 Kasım), yanıt 24 Kasım; yeniden inceleme yok | **Yeniden inceleme, sonra birleşme.** #37'den sonra. |
| 4 | #43 FNC1 düzeltmesi (#7) | Gizem | 0 geride; #41/#81 ile `scanner_page.dart` çakışması | ✅ | yok | **#41 birleşince `dev`'den güncellenmeli** (tek satırlık metin çakışması), sonra inceleme ve birleşme. |
| 5 | #81 Risk uyarısı ekranı (#55) | Afra | #41 üzerine kurulu; #41 sonrası tek commit kalır | ✅ | yalnız bot yorumu | **İnceleme + ekran görüntüleri.** #41'den sonra. Ekranda etki için #54 gerekiyor. |
| 6 | #78 Kaynaklı etkileşim kuralları (#53) | Ali | 0 geride, çakışma yok | ✅ (`sql-tests` çalışmadı) | yok | **#68'den sonra `dev`'den güncellensin**, `sql-tests` yeşil görülünce inceleme ve birleşme. |
| 7 | #80 Hatırlatma güvenilirliği (#59) | Merve | 0 geride; #41/#43/#81 ile çakışma yok | ✅ | yok | **İnceleme gerekli.** Öneriler: `docs/16` numarası değiştirilsin, açıklamaya "Closes #59" eklensin. Bağımsız; sıradan bağımsız birleşebilir. |
| 8 | #79 İkinci kural seti K11–K24 (#63) | Ali | #78 üzerine kurulu, taslak | ✅ | yok | **Beklet.** Sprint 5 işi; #78 birleşince güncellenmeli, `.pyc` dosyası çıkarılmalı. |
| 9 | #20 Teknik doğrulama dosyası | Melike | 25 geride, çakışma yok | ✅ (27 Ekim) | yok | **Beklet / ekip kararı.** `docs/15` numarası `dev`'deki `docs/15_KALICI_TEST_HESABI.md` ile karışıyor; içerik 27 Ekim tarihli. |
| 10 | #28 Mobil giriş ekran görüntüleri | Melike | 8 geride, çakışma yok | ✅ (12 Kasım) | yok | **Beklet / ekip kararı.** `docs/16` numarası #80 ile çakışıyor; numara değişince birleşebilir. |

Özet sıra: **#68 → #37 → #41 → #43 (güncelleme sonrası) → #81 → #78 (güncelleme sonrası) → #80**; #79, #20, #28 beklemede.

### 9.2 Açık işler ve bağımlılıklar

1. **#54 (Melike) Sprint 5'in ilk önceliği olmalı.** Sprint 5'teki #62 ("Listeme ekle", risk kontrolünden sonra) bu servise ve #81'e bağlı.
2. **Fiziksel telefon test oturumu:** tarih, saat ve katılımcılar 4 Aralık itibarıyla belirlenmedi (**doğrulanmadı**). #58 ve #35 açık. Liderin 3 Aralık testi #58'e yazılmalı; gerçek ilaç kutusu okuması hâlâ yapılmadı.
3. **#34** kapatılmadı; `dev → main` akışı Sprint 5'teki #67 ile örtüşüyor, ikisi birlikte ele alınabilir.
4. **#56 (Gizem):** #43 dışındaki kriterler için iş başlamadıysa Sprint 5'te kapsam yeniden yazılmalı.
5. **#59 (Merve):** PR #80 birleşince Issue elle kapatılmalı (PR'da "Closes" yok).
6. Fiziksel cihaz yerine emülatörde yapılan testler (#80) gerçek cihaz oturumunda tekrar edilmeli.

### 9.3 Süreç önerisi

- Sprint görev Issue'ları sprintin ilk günü açılsın.
- Her PR için teknik inceleyen kişi PR açılırken yazılsın; inceleme 48 saat içinde yapılmazsa lider başka bir üyeye devretsin.
- Belge numarası almadan önce açık PR dalları kontrol edilsin.

---

## 10. 6 Aralık'ta güncellenecek alanlar

6 Aralık'ta aşağıdakiler yeniden kontrol edilip bu belge kesinleştirilecek:

- [ ] Her açık PR'ın durumu (birleşti mi, onay aldı mı, CI sonucu, `dev`'e göre geride/çakışma): #20, #28, #37, #41, #43, #68, #78, #79, #80, #81
- [ ] #54 için PR açıldı mı
- [ ] Sprint 4 Issue'larının (#52–#59) açık/kapalı durumu ve bağlı PR'lar
- [ ] #34'ün kapatılıp kapatılmadığı
- [ ] #58 / #35: fiziksel telefon oturumunun tarihi, saati, katılımcıları ve sonuçları; liderin 3 Aralık testinin Issue'ya eklenip eklenmediği
- [ ] #43–#81 arasındaki `scanner_page.dart` çakışmasının durumu
- [ ] 3. bölümdeki #52 kabul kriterleri tablosu
- [ ] 4. bölümdeki ölçülebilir çıktılar tablosu
- [ ] 6. bölümdeki kişi bazında durum
- [ ] Başlıktaki "ara durum" notunun kaldırılması ve devrin Afra'ya yapılması

---

## 11. Ekler (doğrulanabilir kanıtlar)

- Açık PR'lar: #20, #28, #37, #41, #43, #68, #78, #79, #80, #81 · Sprint içinde birleşen PR: yok · Birleştirilmeyen deneme PR'ı: #69
- Sprint 4 Issue'ları: #52–#59 (3 Aralık'ta açıldı, 4 Aralık itibarıyla hepsi açık)
- Sprint içinde kapanan Sprint 3 Issue'ları: #30 (3 Aralık), #33 (4 Aralık)
- CI kanıtı (#57 yorumu): yeşil `sql-tests` çalıştırması ve #69 kırmızı denemesi
- Kural denemesi: #53 yorumu (3 Aralık), #79 yorumu (4 Aralık), ikisi de rollback ile
- `dev` son commit: `7caf1fb` (24 Kasım) · `main`: `dev`'in 49 commit gerisinde
- Sonraki sprint Issue'ları: Sprint 5 #60–#67 (Afra), Sprint 7 #70–#77 (Merve)

**Tıbbi sınır hatırlatması:** Lider cihaz testinde kullanılan GTIN DEMO/temsilidir ve ekranda DEMO etiketiyle gösterildi. Kaynaklı kurallar bile verinin eksiksizliğini veya %100 doğruluğu garanti etmez. PR #81'deki tasarıma göre uygulama, kuralı bulunmayan veya sorgulanamayan durumda "etkileşim yok" demez, "kontrol tamamlanamadı" der; bu davranış henüz `dev`'de değildir. Bu rapor hiçbir ürün veya ilaç çifti için güvenlik değerlendirmesi içermez.
