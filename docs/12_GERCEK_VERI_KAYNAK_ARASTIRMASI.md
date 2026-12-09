# Gerçek ilaç verisi — kaynak araştırması (26 Ekim 2026)

Demo seed'in yerini alacak gerçek veri için ön araştırma. Linkler araştırma gününde açılıp doğrulandı;
"belirsiz" yazan lisans maddeleri **kullanmadan önce yazılı teyit** gerektirir. Bu bir hukuki görüş değildir.

## 1. Katman bazında kaynaklar

| Kaynak | Katman | Türkiye kapsamı | Erişim | Lisans | Uygulanabilirlik |
|---|---|---|---|---|---|
| **TİTCK Ruhsatlı Beşeri Tıbbi Ürünler Listesi** — https://www.titck.gov.tr/dinamikmodul/85 | GTIN(barkod) → ürün adı → etkin madde → ATC → ruhsat sahibi | Tam, Türkçe, resmi | XLSX, haftalık | Sayfada lisans notu yok → **belirsiz** (kamu verisi varsayımı, TİTCK'ye sorulmalı) | **Kolay** |
| **TİTCK SKRS E-Reçete İlaç Listesi** — https://www.titck.gov.tr/dinamikmodul/43 | Barkod, reçete türü, askı durumu | Tam | XLSX, haftalık | Belirsiz | **Kolay** (ruhsatlı listeyle barkod üzerinden birleşir) |
| TİTCK Fiyat Listesi — https://www.titck.gov.tr/dinamikmodul/100 | Fiyat (+barkod, dosya içi doğrulanmalı) | Tam | XLSX | Belirsiz | Projeye şart değil |
| TİTCK KÜB/KT — https://www.titck.gov.tr/kubkt | Prospektüs PDF'leri | Tam | Yalnızca web + tekil PDF | Belirsiz | Orta (toplu veri yok) |
| **İTS** — https://www.its.gov.tr/its/entegrasyon | GTIN/seri doğrulama | Tam | REST API, **paydaş hesabı şart** | Paydaş sözleşmesi | **Zor — kullanma** (TİTCK listesi yeter) |
| GS1 Verified by GS1 / GS1 Türkiye | GTIN → marka (klinik bilgi yok) | Var | Web ~30 sorgu/gün; API ücretli | Sınırlı | Gereksiz |
| **mdaedalus/ilaclardb** — https://github.com/mdaedalus/ilaclardb | GTIN, ATC, etkin madde, SGK (CSV/JSON/SQLite) | Tam | GitHub | **CC0 1.0** (topluluk; TİTCK+SGK'dan türetilmiş, resmi değil) | **Kolay** — şema örneği |
| dckaratas/ilac-mcp — https://github.com/dckaratas/ilac-mcp | TİTCK XLSX birleştirme kodu (veri dağıtmıyor) | Tam | GitHub | MIT | Kolay — parser referansı |
| batuhanilgarr/turkiye-ilac-katalogu (Hugging Face) | 6.080 ilaç + KÜB/KT linkleri, ATC | Tam | Parquet | Belirsiz (dataset card) | Orta |
| SGK Bedeli Ödenecek İlaçlar (EK-4/A) — https://sgk.gov.tr | Barkod, ticari ad, eşdeğer grup | Tam | XLSX, düzensiz | Belirsiz | Gerekli değil |
| **WHO ATC/DDD** — https://atcddd.fhi.no/ | Etkin madde normalizasyonu | Evrensel (İng.) | Web ücretsiz; tam dosya ~200 € | Atıf zorunlu; değiştirme/ticari dağıtım yasak | Orta — yalnızca ATC düzey adları için |
| RxNorm/RxNav (NLM) — https://lhncbc.nlm.nih.gov/RxNav/ | Etkin madde (İng.) | Yok | REST, ücretsiz | ABD kamu | Orta — **etkileşim API'si Ocak 2024'te kapandı** |
| **ONC High Priority DDI + CredibleMeds** — https://github.com/dbmi-pitt/public-PDDI-analysis/tree/master/PDDI-Datasets/ONC-High-Priority | Etkileşim: uzman seçimi kritik çiftler (CSV/XLS) | Yok (INN İng.; ATC'ye eşlenir) | GitHub | Repo'da lisans yok → **belirsiz**; kaynak: Phansalkar 2012 (JAMIA) | **Orta — en gerçekçi başlangıç** |
| DDInter 1.0/2.0 — https://ddinter.scbdd.com/download/ | Etkileşim: 236–302 bin çift, risk düzeyi | Yok | CSV (1.0) | "open-access" + "All Rights Reserved"; üçüncü taraflar CC BY-NC-SA diyor → **belirsiz, yazarlara sor** | Orta |
| DrugBank — https://go.drugbank.com/releases/latest | Etkileşim + sözlük | Yok | Akademik XML (şu an duraklatılmış); ücretsiz web checker Mart 2026'da kapandı | Akademik CC BY-NC: **uygulama yayınlamak yasak** | Zor |
| openFDA / NHS dm+d / EMA | ABD-UK-AB ürün verisi | Yok | API/XLSX | Kamu / OGL (doğrulanmalı) | Zor — Türkiye'yi kapsamaz |
| Drugs.com, Medscape, Lexicomp, Vademecum Online | Etkileşim | Vademecum Türkçe | Açık API yok; ticari | Ticari | Zor — bütçe yok |

## 2. Önerilen yol (öğrenci projesi için en gerçekçi)

1. **GTIN → ürün → etkin madde:** TİTCK Ruhsatlı Ürünler XLSX (ana) + E-Reçete listesi (askı/reçete), barkod üzerinden birleştirme. ilac-mcp'nin birleştirme mantığı ve ilaclardb şeması referans. Resmi, haftalık, Türkçe, ücretsiz.
2. **Etkin madde normalizasyonu:** TİTCK listesindeki **ATC kodu** birincil anahtar; WHO'dan yalnızca düzey adları, atıfla.
   - Karekod notu: GS1 DataMatrix `(01)` → 14 hane; TİTCK barkodu 13 hane → baştaki `0` düşürülerek eşlenir (**doğrulanmalı**).
3. **Etkileşim:** ONC High Priority + CredibleMeds TdP listesi → INN'leri ATC/etkin maddeye eşle, Türkçeleştir, `source_name/source_reference/verified_on` doldur. Kapsam genişletme: DDInter 1.0, **yalnızca yazılı lisans teyidi sonrası**.

## 3. Riskler ve uyarılar

- TİTCK dosyalarında lisans metni yok; başlık/sütun adları haftadan haftaya değişebilir → parser sütun adına değil, doğrulanmış eşlemeye dayanmalı.
- Etkileşim verileri İngilizce INN bazlı; çeviri ve ATC eşleme ekibin sorumluluğu, hata riski var.
- ONC listesi dar (yalnızca kritik çiftler) → uygulamada **"etkileşim bulunamadı = güvenli" asla denmez**; kaynak + tarih gösterilir; "eczacınıza/hekiminize danışın" uyarısı zorunlu (CLAUDE.md kuralı).
- DrugBank akademik lisansı yayınlanan uygulamaya izin vermez; RxNav/DrugBank ücretsiz etkileşim servisleri kapandı → hazır ücretsiz API beklemeyin.
- Şemadaki `check_drug_risk()` yalnızca `is_verified=true, is_demo=false` kuralları değerlendirir: gerçek veri yüklenirken `is_verified` yalnızca kaynak+tarih dolu kayıtlar için `true` yapılmalı (kimin yetkili olduğu ekip kararı).

## 4. Ali için 5 somut adım

1. https://www.titck.gov.tr/dinamikmodul/85 ve /43 → en güncel iki XLSX'i indir; sütunları (Barkod, Ürün Adı, Etkin Madde, ATC Kodu, Ruhsat Sahibi, Durum) doğrula; pandas ile barkod üzerinden birleştir; sonucu `data/` altına **koymadan önce** boyut ve lisans durumunu Issue #2'ye yaz.
2. https://github.com/dckaratas/ilac-mcp README'sini oku (birleştirme/parsing notları); https://github.com/mdaedalus/ilaclardb şemasını `supabase/migrations` tablolarına eşle, eksik sütunları listele.
3. TİTCK'ye (iletişim/CİMER) listelerin öğrenci projesi ve kamuya açık uygulamada kullanımı/yeniden dağıtımı için yazılı izin iste; cevabı `docs/` altına kaydet.
4. ONC klasöründen `ONC_High_Priority_Mapped.csv` ve CredibleMeds XLS'yi indir; Phansalkar 2012 (JAMIA) künyesini `source_reference` olarak hazırla; ilaç adlarını ATC'ye eşle (ilk 20 çift yeterli).
5. DDInter yazarlarına lisans/yeniden dağıtım iznini e-postayla sor; cevap gelene kadar yalnızca ONC listesiyle ilerle. WHO ATC için https://atcddd.fhi.no/copyright_disclaimer/ sayfasındaki atıf ve "değiştirme yasak" maddelerini oku.

## 5. İlk kaynaklı kural seti (Sprint 4, Issue #53)

Dosya: `supabase/seed/interaction_rules_kaynakli.sql` · Test: `supabase/tests/interaction_rules_kaynakli.sql`

**Kaynak kararı.** ONC listesinin deposunda lisans yok (yukarıda "belirsiz"), bu yüzden o CSV yüklenmedi.
Her kural ABD FDA onaylı prospektüste (Prescribing Information) açıkça yazan bir birlikte kullanım
uyarısına dayanıyor. Prospektüs metni kopyalanmadı; veritabanında yalnızca hangi iki maddenin birlikte
riskli olduğu bilgisi, ekibin kısa Türkçe açıklaması ve kaynağın linki/bölümü var. Kaynaklar 4 Aralık
2026'da açılıp kontrol edildi (`verified_on`).

| Kod | Çift | Şiddet | Kaynak (bölüm) |
|---|---|---|---|
| K01 | simvastatin + klaritromisin | major | ZOCOR prospektüsü, rev. 08/2023 (4, 7.1) |
| K02 | simvastatin + itrakonazol | major | ZOCOR prospektüsü, rev. 08/2023 (4, 7.1) |
| K03 | sildenafil + nitratlar | major | VIAGRA prospektüsü, rev. 12/2017 (4.1) |
| K04 | tadalafil + nitratlar | major | CIALIS prospektüsü, 2016 (4.1) |
| K05 | vardenafil + nitratlar | major | LEVITRA prospektüsü, rev. 11/2018 (4.1) |
| K06 | avanafil + nitratlar | major | STENDRA prospektüsü, rev. 09/2015 (4.1) |
| K07 | tizanidin + siprofloksasin | major | ZANAFLEX prospektüsü, rev. 11/2024 (4, 7.1) |
| K08 | tizanidin + fluvoksamin | major | ZANAFLEX prospektüsü, rev. 11/2024 (4, 7.1) |
| K09 | kolşisin + klaritromisin | major | COLCRYS prospektüsü, rev. 12/2015 (4, 7) |
| K10 | metotreksat + trimetoprim | major | BACTRIM prospektüsü, rev. 02/2025 (etkileşim tablosu); Medsafe Prescriber Update 43(1), 2022 |

"Nitratlar": nitrogliserin (gliseril trinitrat), izosorbid dinitrat, izosorbid mononitrat (ATC C01DA02, C01DA08, C01DA14).
Linkler her satırın `source_reference` alanında.

**Etken madde eşleme ve eksik veri kuralları**

- Kural tarafları katalogda ATC koduyla bulunur. Aynı madde katalogda birkaç yazımla geçiyorsa
  (ör. `klaritromisin`, `clarithromycin`) hepsine kural yazılır; 10 çift tek biçimden (6.1) önce 38,
  sonra 18 satır üretiyor.
- ATC'si boş kayıtlar ad listesiyle eklenir: `trimethoprim`, `klaritromisilin` (TRIO paketleri),
  `ornidazol siprofloksasin`.
- `needs_review = true` kayıtlara (etken madde yerine kategori adı) kural bağlanmaz. Bu ürünler için
  `check_drug_risk()` yine `needs_review` bayrağını döndürür.
- Demo maddelere kural bağlanmaz.
- Bir tarafın katalogda karşılığı yoksa o çift için satır oluşmaz; betiğin sonundaki rapor o kodu
  0 satırla gösterir. Kural "eklendi" sayılmaz, eşleme düzeltilmeden canlıya alınmaz.
- Yalnız topikal ATC'si olan kayıtlar bağlanmaz (ör. `siprofloksasin hidraklorur`, göz). Bilinen sınır:
  `siprofloksasin` kaydı hem tablet hem göz damlasında kullanıldığı için kural ilaç formunu ayırt edemez;
  göz damlası da uyarı üretir. Yanlış alarm yönünde bir hata olduğu için şimdilik kabul edildi.
- `is_verified = true`: kural kaynakta birebir yazıyor, kaynak ve kontrol tarihi kayıtlı. Klinik onay
  değildir; açıklamalar tedavi önerisi vermez, hepsi "hekiminize veya eczacınıza danışın" ile biter.
- Kural bulunmaması hiçbir zaman "güvenli" demek değildir: liste yalnızca 10 çift.

## 6. İkinci kural seti (Sprint 5, Issue #63)

Dosya: `supabase/seed/interaction_rules_kaynakli_2.sql` · Test: `supabase/tests/interaction_rules_kaynakli_2.sql`

İlk sete (K01–K10) dokunmadan 14 yeni çift. Kaynak politikası ve eksik veri kuralları 5. bölümle aynı;
kaynaklar 4 Aralık 2026'da açılıp kontrol edildi.

| Kod | Çift | Şiddet | Kaynak (bölüm) |
|---|---|---|---|
| K11 | klopidogrel + omeprazol | moderate | PLAVIX prospektüsü, rev. 05/2019 (5.1, 7.1) |
| K12 | klopidogrel + esomeprazol | moderate | PLAVIX prospektüsü, rev. 05/2019 (5.1, 7.1) |
| K13 | fluoksetin + moklobemid | major | PROZAC prospektüsü, rev. 08/2023 (4.1) |
| K14 | fluoksetin + linezolid | major | PROZAC prospektüsü, rev. 08/2023 (4.1) |
| K15 | rasajilin + tramadol | major | Rasajilin tablet prospektüsü (Mylan), rev. 04/2022 (4) |
| K16 | azatioprin + allopurinol | major | IMURAN prospektüsü, rev. 07/2024 (ilaç etkileşimleri) |
| K17 | simvastatin + siklosporin | major | ZOCOR prospektüsü, rev. 08/2023 (4) |
| K18 | simvastatin + gemfibrozil | major | ZOCOR prospektüsü, rev. 08/2023 (4) |
| K19 | lovastatin + klaritromisin | major | Lovastatin tablet prospektüsü, rev. 10/2025 (4) |
| K20 | lovastatin + itrakonazol | major | Lovastatin tablet prospektüsü, rev. 10/2025 (4) |
| K21 | siprofloksasin + teofilin | major | CIPRO prospektüsü, rev. 07/2016 (5.9, 7) |
| K22 | kolşisin + siklosporin | major | COLCRYS prospektüsü, rev. 12/2015 (4, 7) |
| K23 | riosiguat + sildenafil | major | ADEMPAS prospektüsü, rev. 09/2021 (4.3, 7.1) |
| K24 | riosiguat + tadalafil | major | ADEMPAS prospektüsü, rev. 09/2021 (4.3, 7.1) |

K11 ve K12 kontrendikasyon değil, prospektüs "birlikte kullanmaktan kaçının" diyor; bu yüzden `moderate`.
Prospektüs pantoprazolü saymıyor, o yüzden klopidogrel + pantoprazol için kural yok.

**İlk setten farkı: ad listesiyle eşleme.** Bu sette etken maddeler ATC koduyla değil, katalogdaki adların
açık listesiyle bulunuyor (tek biçimden sonra 14 çift = 14 satır). Sebep katalogda görülen bir hata: tramadolün ATC kodu
(N02AX02) `mefenamic acid` kaydında da var, çünkü TİTCK listesinde ROLADOL 50 MG KAPSÜL'ün ATC kodu tramadolün
ama etkin maddesi "mefenamic acid" yazılmış; ikisinden biri hatalı (50 mg kapsül büyük olasılıkla tramadol).
ATC ile eşleseydik rasajilin kuralı mefenamik aside bağlanacaktı. Bu ürün okutulduğunda tramadol kuralı
çalışmaz; kaynak veride düzeltilene kadar bilinen sınır.

Ad listesindeki bir ad katalogda değişirse betiğin sonundaki rapor "bulunan/listelenen" sayısını eksik
gösterir ve test kod sayısında düşer.

### 6.1 Etken madde adlarında tek biçim (yalnız bu set)

Dosyalar: `tools/build_catalog.py` (ESANLAM, BOLUNECEK, TEK_BICIM), canlı veri için
`supabase/seed/etken_madde_tek_bicim.sql`, test `supabase/tests/etken_madde_tek_bicim.sql`.

Kapsam: K01–K24 kurallarındaki maddeler ve denenen kutular (38 madde). Tüm katalogda ad birleştirme
gerekirse ayrı görev açılacak.

**Neden:** Aynı madde katalogda birden çok kayıtta duruyordu (`clarithromycin` / `klaritromisin` /
`klaritromisin laktobiyonat` / `klaritromisilin`, `colchicine` / `kolsisin` gibi). Ayrı kayıtlar
`check_drug_risk()`'in "aynı etken madde" kontrolünü bozuyordu: clarithromycin içeren ilacı kullanan
hasta klaritromisin içeren bir kutu okuttuğunda sonuç `same_ingredient` yerine `not_evaluated` idi.

**Ne değişti (16.10.2026 listesiyle):**
- 20 ikiz ya da birleşik kayıt kanonik kayda bağlandı; 6 kanonik kayıt eklendi (azatioprin,
  izosorbid dinitrat, izosorbid mononitrat, moklobemid, riosiguat, teofilin).
- Ayraçsız yazılmış iki kombinasyon bölündü: sülfametoksazol + trimetoprim, ornidazol + siprofloksasin.
- Görünen ad tek biçimde: küçük harf, tuz eki yok, Türkçe yazım (`sildenafil sitrat` → `sildenafil`,
  `essitalopram oksalat` → `essitalopram`, `vardenafil hidroklorür trihidrat` → `vardenafil`).
- 197 ürünün bağlantısı kanonik kayda taşındı. Ürünler, barkodlar ve hasta ilaç listeleri değişmedi.
- Toplam: 2.575 → 2.561 etken madde, 31.143 → 31.146 bağlantı.

**Canlıya uygulama sırası (ekip onayıyla):** önce `etken_madde_tek_bicim.sql`, sonra
`interaction_rules_kaynakli.sql` ve `interaction_rules_kaynakli_2.sql`, en son testler. Geçiş betiği
yeni CSV'lerle sıfırdan yüklemeyle birebir aynı sonucu veriyor (yerelde karşılaştırıldı) ve tekrar
çalıştırılabilir. Silinecek bir kayda #53/#63 dışından bir kural bağlıysa hiçbir şey değiştirmeden durur.

**ilac-dev'e uygulandı (6 Aralık 2026, ekip onayıyla, SQL Editor):** üç dosya bu sırayla tek
transaction'da çalıştırıldı.

| Kontrol | Önce | Sonra |
|---|---|---|
| Etken madde (demo kayıtlar dahil) | 2.583 | 2.569 |
| `[#53 K…]` kural satırı (K01–K10) | 0 | 18 |
| `[#63 K…]` kural satırı (K11–K24) | 0 | 14 |

K01–K24'ün her birinde en az bir kural var. `etken_madde_tek_bicim.sql`, `interaction_rules_kaynakli.sql`
ve `interaction_rules_kaynakli_2.sql` testleri ilac-dev'de de geçti (rollback, veri bırakmaz).
