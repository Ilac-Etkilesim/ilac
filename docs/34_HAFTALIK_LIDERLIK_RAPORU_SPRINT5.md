# Haftalık Liderlik Raporu — Sprint 5

**Sprint:** 5 ("hasta ekranı sunucuya bağlanıyor") · **Lider:** Afra · **Liderlik Issue'su:** #60
**Devralınan lider (Sprint 4):** Metehan (rapor: `docs/18`) · **Devredilen lider (Sprint 6):** Ahmet (#98)
**Rapor tarihi:** 8 Aralık 2026 · **Depo:** https://github.com/Ilac-Etkilesim/ilac

> Bu belgedeki PR, Issue ve CI durumları 8 Aralık 2026'da GitHub REST API'sinden ve `git` geçmişinden okunmuştur.
> Kanıtı olmayan durumlar "doğrulanmadı" olarak yazılmıştır. Uçtan uca demo senaryosu: `docs/33`.

---

## 1. Özet

Sprint 5'in hedefi, hastanın verisini telefondan sunucuya taşımaktı: sunucudaki ilaç listesi, "İçtim" onayının `dose_events`'e yazılması, karekoddan sonra "Listeme ekle" ve hatırlatmaların sunucudaki listeden kurulması.

- **Sunucu tarafı tamamlandı ve `ilac-dev`'e uygulandı.** `confirm_dose` (#82, #93 ile 006), kaynaklı kurallar K01–K24 (#78, #79), olay kaydı (#94). Metehan 006'yı 6 Aralık'ta uyguladı, dört SQL senaryosu `ilac-dev`'de geçti (#64). Ali kuralları aynı gün uyguladı, 24 kodun hepsinin en az bir kuralı var (#63).
- **Uygulama tarafının büyük kısmı `dev`'de.** Risk servisi (#86), ortak `MedicationService` (#87), Supabase bağlantı düzeltmesi (#88), hatırlatma entegrasyonu (#90) ve uyarı geçmişi (#84) birleşti.
- **Hasta ekranı PR'ı (#89) henüz birleşmedi.** İki teknik incelemedeki düzeltmeler yapıldı, taban `dev`'e çevrildi ve CI yeşil. Yeniden onay bekliyor.
- **Ahmet gerçek cihazda test etti** (Xiaomi Redmi Note 12 Pro, Android 13; #66). Elle ekleme, DataMatrix okuma, çevrimiçi doz onayı ve hatırlatma bildirimi çalıştı. **İnternet yokken doz onayı yapılamadı.**
- **İlk kararlı sürüm (`v0.5.0`, #67) çıkmadı.** `main`, `dev`'in 141 commit gerisinde ve hiç GitHub Release yok.

---

## 2. Sprint 5 görevleri

| Görev | Kişi | Durum (8 Aralık) | Kanıt |
|---|---|---|---|
| S5-01 · #60 Liderlik | Afra | 🟡 Bu raporla tamamlanıyor | `docs/33`, `docs/34`, sunum |
| S5-02 · #61 Hasta ekranı sunucuya | Melike | 🟡 PR #89 yeniden onay bekliyor | #87 ve #88 birleşti; #89 CI yeşil |
| S5-03 · #62 "Listeme ekle" + risk | Gizem | 🟡 PR #112 açık | İlk hâli #89'da (Melike). Risk onayı, 1–3 saat, eczacı notu #112'de; #112 #89'a bağlı ve yeni migration (012) içeriyor |
| S5-04 · #63 Kural genişletme | Ali | ✅ Kapandı (6 Aralık) | #78, #79; `ilac-dev`'e uygulandı |
| S5-05 · #64 confirm_dose | Metehan | ✅ Kapandı (6 Aralık) | #82, #93, #96 (`docs/20`) |
| S5-06 · #65 Sunucu listesinden hatırlatma | Merve | ✅ Kapandı (7 Aralık) | #90 (#89'un dalına), #107 |
| S5-07 · #66 Gerçek cihaz testi | Ahmet | 🟡 Rapor yazıldı, issue açık | 7/9 madde geçti (3. bölüm) |
| S5-08 · #67 `v0.5.0`, `dev → main` | Eray | ❌ Yapılmadı | Release yok; #89 birleşmeden anlamlı değil |

**3 / 8 görev kapandı.** Açık beşin dördü #89'un birleşmesine bağlı.

---

## 3. Gerçek cihaz testi (#66, Ahmet)

| Kontrol | Sonuç |
|---|---|
| İlaç elle listeye eklendi | ✅ |
| DataMatrix okutuldu, bilgiler göründü | ✅ |
| Çevrimiçi doz onayı | ✅ |
| Doz durumu "onaylandı" oldu, sunucuya kaydedildiği gösterildi | ✅ |
| Hatırlatma bildirimi geldi, dokununca doz onaylandı | ✅ |
| **İnternet yokken doz onayı** | ❌ Onay yapılamadı; bağlantı gelince yapılabildi |
| Eski APK'dan yeni APK'ya yükseltme | ❌ Denenemedi (tek APK vardı) |

Kanıt: #66'daki PDF (ekran görüntüleri).

**Bulgu:** #61'in "İnternet yoksa onay telefonda bekletiliyor, bağlantı gelince gönderiliyor; kartta 'Gönderilmeyi bekliyor' yazıyor" kriteri karşılanmadı. #89'da bu kuyruk yok. Ayrıca #89'da sunucudaki onay geri alınamıyor ("Geri al" kriteri). İkisi için ayrı Issue açılması önerilir (6. bölüm).

---

## 4. #60 kabul kriterleri

| Kabul kriteri | Durum | Açıklama |
|---|---|---|
| S5-02 – S5-08 takip edildi, tıkanan iş bölündü/devredildi | ✅ | #63'te alt küme maddesi düşürüldü (4 Aralık). #62'nin ilk hâli #89'a girdi, kalanı Gizem'de kaldı (#62'deki Melike yorumları). |
| PR'lar süreç olarak onaylandı, teknik incelemeyi konu sahibi dışında biri yaptı | 🟡 | Sprint içinde 16 PR birleşti. #89: Afra ve Ahmet değişiklik istedi; düzeltmeler 7 Aralık'ta yapıldı, yeniden inceleme bekliyor. |
| Uçtan uca demo senaryosu yazıldı | ✅ | `docs/33` |
| Sprint 5 raporu yazıldı ve Sprint 6 liderine devredildi | ✅ | Bu belge, 7. bölüm |
| Haftalık sunum hazırlandı | ✅ | Sprint 5 sunumu (9 slayt) |

---

## 5. Sprint içinde `dev`'e birleşen PR'lar (5–7 Aralık)

| PR | Kim | Konu |
|---|---|---|
| #78, #79 | Ali | Kaynaklı kurallar K01–K10, K11–K24 |
| #82, #93, #96 | Metehan | `confirm_dose`, 006 numarası, `ilac-dev` sonucu |
| #94 | Ali | Ciddi etkileşim ve onaylanmayan doz için olay kaydı |
| #95 | Metehan | Onaylanmayan doz kontrolünün zamanlanması |
| #85 | Melike | `rls_auto_enable()` yetki düzeltmesi |
| #86 | Melike | `check_drug_risk` köprü servisi |
| #87 | Melike | Ortak `MedicationService` |
| #88 | Melike | Supabase bağlantı yapılandırması |
| #90, #107 | Merve | Hatırlatma entegrasyonu, ayarlar ve erteleme |
| #92 | Melike | FCM cihaz kaydı servisi (Sprint 7 işi) |
| #84 | Afra | Uyarı geçmişi ekranı (Sprint 7 işi) |
| #83 | Metehan | Sprint 4 raporu |

Toplam 16 PR. Sprint 4 ara raporunda (4 Aralık) bu sayı 0'dı.

---

## 6. Açık kalan işler ve öneriler

| # | Konu | Sahibi | Öneri |
|---|---|---|---|
| 1 | #89 birleşmedi | Melike → Afra, Ahmet | Yeniden inceleme yapılsın; düzeltmeler 83c4d6e ve 802bf6b'de |
| 2 | Çevrimdışı doz onayı yok (#61 kriteri) | Melike | #89 birleştikten sonra ayrı Issue olarak açılsın |
| 3 | Sunucudaki onay geri alınamıyor (#61 kriteri) | Melike, Metehan | Sunucuda geri alma fonksiyonu gerekiyor; ayrı Issue olarak açılsın |
| 4 | #62 → #112 | Gizem | #89'dan sonra güncellenip incelensin; 012 migration'ı ekip onayıyla `ilac-dev`'e uygulansın |
| 5 | `v0.5.0` çıkmadı (#67) | Eray | #89 birleştikten sonra; APK yükseltme testi (#66'da yapılamayan madde) sürüm APK'sıyla yapılsın |
| 6 | Belge numarası çakışmaları | Herkes | `docs/30`: `dev` (#106) ve #28 · `docs/31`: `dev` ve #115 · `docs/27`: `dev` ve #97 · `docs/28`, `docs/29`: #89, #112, #114. Yeni belge açmadan önce `dev`'e ve açık PR'lara bakılsın |
| 7 | #89 ile Sprint 6 ekranlarının çakışması | Afra (#108) | `patient_page.dart` ve `medication_app.dart`. #108'in çakışma çözümü hazır; #89'dan sonra uygulanacak |

---

## 7. Sprint 6 liderine devir (Ahmet)

- **Tema:** hasta–yakın izinli bağlantı ve güvenlik testleri (#98–#105).
- **Önce sunucu:** S6-02 (#99, PR #111) birleşmeden ekranlar (#100 / PR #108, #101, #103 / PR #113) gerçek sunucuyla denenemez. #108 sözleşmesi #111'e göre güncellendi: yakın listesi `list_my_caregivers()` ile okunuyor.
- **Sprint 5'ten devreden:** 6. bölümdeki 1–5. maddeler. #89'un birleşmesi Sprint 6'nın ekranlarını da etkiliyor.
- **Cihaz testi:** `docs/33` 4. bölüm kontrol listesi; çevrimdışı ve yükseltme maddeleri Sprint 5'ten açık kaldı.
- **Tıbbi sınır:** Hiçbir ekranda "güvenli" ifadesi yok; kural bulunmazsa "Kontrol tamamlanamadı", onay verilmeyen doz "alımı onaylanmadı".

---

## 8. Ekler

- Sprint 5 Issue'ları: #60–#67 · Sprint 6: #98–#105 · Sprint 7: #70–#77
- Demo senaryosu: `docs/33` · Sprint 4 raporu: `docs/18` · confirm_dose sonucu: `docs/20`

**Tıbbi sınır hatırlatması:** Kaynaklı kurallar bile verinin eksiksizliğini veya %100 doğruluğu garanti etmez. Bu rapor hiçbir ürün veya ilaç çifti için güvenlik değerlendirmesi içermez.
