# Sprint 5 — Uçtan Uca Demo Senaryosu (S5-01, #60)

**Hazırlayan:** Afra (Sprint 5 lideri) · **Tarih:** 6 Aralık 2026, durum tablosu 8 Aralık'ta güncellendi · **Durum:** Ahmet'in cihaz testiyle (#66) kısmen doğrulandı
**Kullanım:** Sprint 5 sunumu, S5-07 cihaz testi (#66, Ahmet) ve `v0.5.0` sürüm notu (#67, Eray)

> **Tıbbi sınır:** Bu senaryo bir yazılım akışı gösterimidir. Ekrandaki hiçbir sonuç tedavi önerisi değildir.
> Kural bulunmaması "etkileşim yok" anlamına gelmez; uygulama bu durumda "Kontrol tamamlanamadı" yazar.
> Hiçbir ekranda "güvenli" ifadesi kullanılmaz. Demo verisi her zaman DEMO/temsili etiketiyle gösterilir.
> Gerçek kişi verisi girilmez; yalnızca `docs/19` §4'teki test hesapları kullanılır.

---

## 1. Akış özeti

```
Giriş → Karekod (veya elle GTIN) → Ürün adı + etken madde → Risk uyarısı
      → "Listeme ekle" → Hatırlatma bildirimi → "İçtim" → Sunucuda doz kaydı
```

| Adım | Ekran / parça | Sağlayan iş | 8 Aralık durumu |
|---|---|---|---|
| 1 | Giriş | #24 / PR #27 | ✅ `dev`'de |
| 2 | Karekod okuma, elle GTIN | #7, #14, PR #43 (FNC1) | ✅ `dev`'de |
| 3 | Ürün adı + etken madde | #31 / PR #37, #32 / PR #41 | ✅ `dev`'de |
| 4 | Risk uyarısı (`check_drug_risk`) | #55 / PR #81 (ekran), #54 / PR #86 (servis), #53, #63 / PR #78, #79 (kurallar) | ✅ `dev`'de; kurallar `ilac-dev`'e uygulandı |
| 5 | "Listeme ekle" | #62, PR #89 (ilk hâli), PR #112 (risk onayı, 1–3 saat) | 🟡 PR'da; #112 #89'a bağlı |
| 6 | Hatırlatma (sunucudaki listeden) | #65, PR #90, #107 | 🟡 #89 ile gelecek; cihazda çalıştı (#66) |
| 7 | "İçtim" → `dose_events` | #61 / PR #87–#89, #64 / PR #82 (`confirm_dose`) | 🟡 Sunucu tarafı `ilac-dev`'de; ekran #89'da. Çevrimdışı onay ve geri alma **yok** (#66) |
| 8 | Uyarı geçmişi (ek, Sprint 7) | #75 / PR #84 | ✅ `dev`'de; sunucu olay kaydı #94 ile `dev`'de |

Demo, #89 `dev`'e birleşmeden **tam** gösterilemez. 7. adımın çevrimdışı kısmı (7b) şu an çalışmıyor ve sunumda öyle söylenir. Birleşmezse yalnızca `dev`'de olan adımlar gösterilir ve eksik adım sunumda açıkça söylenir; ekran görüntüsü veya sahte veriyle "çalışıyormuş gibi" gösterilmez.

---

## 2. Ön hazırlık

- [ ] Telefon: Android, `v0.5.0` APK'sı (#67) veya en güncel `dev` CI APK'sı kurulu, bildirim izni açık
- [ ] Hesap: `test-hasta@example.invalid` (şifre ekipte paylaşılan yerde, Git'e yazılmaz)
- [ ] Sunucu: `ilac-dev`'de #78 (K01–K10) kuralları ve #82 `confirm_dose` migration'ı ekip onayıyla uygulanmış
- [ ] Ürünler: katalogdan iki ürün seçilir ve GTIN'leri sunum notuna yazılır:
  - **Ürün 1:** simvastatin içeren bir ürün (hastanın listesinde önceden duracak)
  - **Ürün 2:** klaritromisin içeren bir ürün (demoda okutulacak; K01 kuralıyla eşleşir)
  - **Ürün 3:** kuralı olmayan bir ürün (ör. #63'te denenen Parol), "Kontrol tamamlanamadı" durumunu göstermek için
- [ ] Ürün 1 test hastasının listesine eklenmiş, saati demodan 2–3 dakika sonraya ayarlanmış
- [ ] İnternet bağlantısı var; çevrimdışı adım (7b) için uçak modu kısayolu hazır

---

## 3. Adım adım senaryo

### Adım 1 — Giriş
1. Uygulamayı aç → giriş ekranı.
2. Test hasta hesabıyla giriş yap.

**Beklenen:** Hasta ana ekranı açılır, sunucudaki ilaç listesinde Ürün 1 görünür (ad, etken madde, saat).
**Göstermeyecekleri:** DEMO listesi (sunucu bağlıyken DEMO kartları çıkmamalı).

### Adım 2 — Karekod
1. Alt menüden **Karekod Okut**.
2. Ürün 2'nin kutusundaki DataMatrix'i okut. Okumazsa **elle GTIN gir** ile aynı GTIN'i yaz.

**Beklenen:** Okuma sonrası alt sayfa açılır.

### Adım 3 — Ürün bilgisi
**Beklenen:** Ürün adı (büyük yazı) ve etken madde listesi. Katalogda yoksa "Katalogda bulunamadı", sorgu başarısızsa "Sorgulanamadı" + **Yeniden Dene**; bu iki mesaj farklıdır.

### Adım 4 — Risk uyarısı
**Beklenen (Ürün 2):** "Bilinen etkileşim bulundu" kartı; şiddet (ciddi), kısa açıklama, kaynak adı, "Hekiminize veya eczacınıza danışın" notu. Kart ikon + metinle anlaşılır, yalnızca renge dayanmaz.

**Ek gösterim (Ürün 3):** "Kontrol tamamlanamadı — Bu, etkileşim olmadığı anlamına gelmez." "Güvenli" veya "etkileşim yok" yazmaz.

### Adım 5 — Listeme ekle
1. **Bilgilendirildim, listeme ekle** (risk varsa ayrı onay adımı).
2. Doz saatini seç, kaydet.

**Beklenen:** Ürün listede görünür. Ağ hatasında "eklendi" denmez, form açık kalır. Aynı ürün ikinci kez eklenirse açık mesaj çıkar.

### Adım 6 — Hatırlatma
1. Ürün 1'in saatini bekle (veya uygulamayı kapat-aç: hatırlatmalar yeniden planlanır).

**Beklenen:** Bildirimde saat görünür, ilaç adı kilit ekranında görünmez (#59 kararı). Bildirime dokununca ilgili doz kartı açılır.

### Adım 7 — "İçtim"
1. Doz kartında **İçtim**.
2. (7b) Uçak modunu aç, başka bir dozda **İçtim** de → kartta "Gönderilmeyi bekliyor". Uçak modunu kapat → kayıt gönderilir.
3. Aynı doza tekrar dokun.

**Beklenen:** `dose_events`'te tek kayıt (çift dokunma ikinci kayıt üretmez, `confirm_dose` idempotent). **Geri al** sunucudaki kaydı da düzeltir. Onay verilmeyen doz için "alımı onaylanmadı" yazar, "alınmadı" yazmaz.

### Adım 8 — (İsteğe bağlı) Uyarı geçmişi
Üst çubukta 🕘 **Uyarı Geçmişi**. Sunucu olayları (S7-02/03) gelmeden "Henüz kayıtlı bir uyarı yok" açıklaması görünür; bu Sprint 7 işidir ve sunumda öyle anlatılır.

---

## 4. Kontrol listesi (8 Aralık)

| # | Kontrol | Sonuç | Kanıt (ekran görüntüsü / Issue) |
|---|---|---|---|
| 1 | Giriş | Doğrulanmadı | |
| 2 | Kamera ile gerçek kutu okundu | ✅ Geçti | #66 (Ahmet, 6 Aralık, PDF) |
| 3 | Ürün adı + etken madde | ✅ Geçti | #66 |
| 4a | Ürün 2 için ciddi etkileşim kartı | Doğrulanmadı | |
| 4b | Ürün 3 için "Kontrol tamamlanamadı" | Doğrulanmadı | |
| 5 | Listeye ekleme + risk onayı | 🟡 Elle ekleme geçti; risk onayı #112'de | #66 |
| 6 | Hatırlatma, dokununca doz kartı | ✅ Geçti | #66 |
| 7a | İçtim → tek sunucu kaydı | ✅ Geçti (çevrimiçi) | #66 |
| 7b | Çevrimdışı onay sonradan gönderildi | ❌ Kaldı: internet yokken onay yapılamadı | #66 |
| 7c | Geri al | ❌ #89'da sunucudaki onay geri alınamıyor | PR #89 kodu |
| 8 | Uyarı geçmişi boş durum açıklaması | Doğrulanmadı | |

Ahmet'in testi `dev`'den değil #89'un dalından yapılmış olabilir; hangi APK'yla yapıldığı #66'da yazmıyor.

Başarısız her adım için ayrı Issue açılır ve ilgili kişiye atanır (S5-07 kuralı). Sonuçlar gerçekmiş gibi yazılmaz.

---

## 5. Sunumda söylenecek sınırlar

- Kurallar FDA onaylı prospektüslere dayanan küçük bir alt küme (K1–K24); katalog ve kural seti eksiksiz değildir.
- Etkileşim sonucu tedavi önerisi değildir; her kart hekime/eczacıya yönlendirir.
- Yakın bağlantısı Sprint 6 (Ahmet), sunucudan yakına bildirim (FCM) Sprint 7 (Merve) kapsamındadır.
