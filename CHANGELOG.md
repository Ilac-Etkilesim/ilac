# Değişiklik günlüğü

İlaç Kullanım ve Yakınlık Takip Sistemi — mobil uygulama dersi grup projesi.
**Bu uygulama bir DEMO prototipidir; klinik ürün değildir ve tedavi önerisi vermez.**

Sürüm numaraları `MAJOR.MINOR.PATCH` biçimindedir; `pubspec.yaml`'daki `+N` derleme
numarası her sürümde bir artar. Her başlık bir GitHub Release'e karşılık gelir ve
`## [x.y.z]` bölümü o sürümün notu olarak kullanılır (bkz. README → Sürüm çıkarma).

## [0.5.0] - Yayımlanmadı

İlk etiketli sürüm. Sprint 0–5 boyunca `dev`e birleşen işleri içerir.
Uçtan uca demo senaryosu (S5-01): `docs/33_SPRINT5_UCTAN_UCA_DEMO_SENARYOSU.md`.

APK, ekibin geliştirme sunucusuna (`ilac-dev`) bağlıdır. Gerçek sağlık bilgisi girmeyin;
katalogdaki ürünler ve etkileşim kuralları sınırlı, temsili bir alt kümedir.

### Sprint 5 — Hasta ekranının sunucuya bağlanması
- Hasta ana ekranı bugünün ilaçlarını sunucudan okuyor; "İçtim" onayı sunucuya yazılıyor (#61, #64).
- Doz onayı `confirm_dose` fonksiyonuyla yalnızca o gün ve yalnızca hastanın kendi ilacı için kaydediliyor; ilaç ekleme yetkileri daraltıldı (#64).
- Hatırlatmalar sunucudaki ilaç listesinden kuruluyor; bildirimden doz onayı (#65).
- Katalog ve etkileşim kuralları kaynaklı bir alt kümeyle genişletildi (#63).

### Sprint 4 — Etkileşim kontrolünün uygulamaya bağlanması
- Kaynak gösterilen örnek etkileşim kuralları (#53).
- Flutter risk servisi: `check_drug_risk` köprüsü (#54).
- Tarama sonucu ekranında risk uyarısı. Kural bulunmadığında da "kontrol tamamlanamadı" gösteriliyor; hiçbir sonuç "güvenli" ya da "etkileşim yok" anlamına gelmiyor (#55).
- GTIN doğrulama ve elle girişte Türkçe hata mesajları (#56).
- SQL ve RLS testleri `supabase/` klasörüne dokunan her PR'da CI'da çalışıyor (#57).
- Hatırlatmaların telefon yeniden başlatıldığında ve izin reddedildiğinde davranışı (#59).

### Sprint 3 — Karekod ve katalog
- GTIN ile ürün ve etken madde sorgusu (#30) ve Flutter katalog servisi (#31).
- Tarama sonucu ekranı: ürün adı ve etken madde (#32).
- Katalog tablolarının erişim yetkileri ve RLS doğrulaması (#33).
- CI'da Android APK derlemesi ve `dev`/`main` dal koruması (#34).
- Zamanlanmış yerel hatırlatma (#36).

### Sprint 2 — Supabase ve erişim kuralları
- Geliştirme Supabase projesi ve RLS'in canlı doğrulanması (#5).
- `patient_medications` güncellemesinin sütun bazında, `dose_events` kayıtlarının geçmişe dönük değişikliğe karşı kısıtlanması (#15, #16).
- Aynı etken maddenin ikinci kez eklenmesinin yakalanması (#17).
- Gerçek katalog şeması: `product_ingredients`, ATC kodu, `needs_review` (#23).
- Mobil giriş ekranı (Supabase Auth) (#24).

### Sprint 1 — İlk doğrulamalar
- CI: her PR'da `flutter analyze` ve `flutter test` (#6).
- Kurgusal demo ilaç/etken madde verisi ve örnek etkileşim seti (#2).
- RLS taslağının incelemesi (#3, #6).
- Telefonda kalıcı doz onayı (`shared_preferences`) (#8) ve zamanlanmış bildirim denemesi (#9).

### Sprint 0 — Teknik prototip
- Flutter ekran iskeleti, GS1 DataMatrix okuma denemesi, GTIN ayrıştırıcı ve birim testleri.
- Android test bildirimi ve Supabase şema/RLS taslağı.

### Bilinen sınırlar
- Etkileşim kontrolü yalnızca kaynak gösterilen küçük bir kural alt kümesini kapsar. Uyarı çıkmaması, iki ilacın birlikte kullanılabileceği anlamına gelmez; hekime veya eczacıya danışılmalıdır.
- İnternet yokken verilen doz onayı telefonda bekletilmiyor; onay verilmemiş olarak kalıyor ve nedeni gösteriliyor (#61).
- Hasta–yakın bağlantısının ekranları ve yakına anlık bildirim (FCM) bu sürümde yok; Sprint 6–7'de geliyor.
- Gerçek cihazdaki uçtan uca test oturumları sürüyor (#35, #58, #66).
