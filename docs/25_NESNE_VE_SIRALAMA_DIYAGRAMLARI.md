# Nesne ve Sıralama Diyagramları — Sade Türkçe Anlatım

Bu dosya, uygulamanın **ne yaptığını** diyagramlarla anlatır. Diyagramlardaki
kutu ve ok isimleri bilerek **günlük Türkçe** seçilmiştir; koddaki İngilizce
karşılıkları her bölümün sonundaki eşleştirme tablosundadır.

Kapsam: Sprint 0 DEMO sürümü. İlaç bilgileri temsilîdir, gerçek hasta verisi
değildir. Sunucu (Supabase), giriş/kayıt ve uzaktan bildirim henüz bağlı
olmadığı için diyagramlarda yer almaz.

---

## Önce kısa bir sözlük

| Terim | Ne demek? |
|---|---|
| **Nesne diyagramı** | Uygulamanın **belirli bir andaki** fotoğrafı. "Şu saniyede ekranda ne var, hangi bilgi nerede duruyor?" sorusunun cevabı. |
| **Sıralama diyagramı** | Bir işin **baştan sona adımları**. "Kullanıcı düğmeye basınca sırasıyla ne oluyor?" sorusunun cevabı. Yukarıdan aşağı okunur. |
| **Nesne** | Uygulamanın içinde o an var olan bir parça: bir ekran, bir doz kartı, bir kayıt defteri. |

---

## 1. Nesne Diyagramı — "Şu an ekranda ne var?"

### Sözel anlatım

Hasta uygulamayı açtı. Alt menüde **Hasta** sekmesi seçili, karşısında bugünün
dört ilaç kartı duruyor. Sabah 08:00 ilacını ve öğle 13:00 ilacını "İçtim"
diyerek onaylamış; diğer ikisi için henüz onay vermemiş.

Bu onayların kaybolmaması gerekiyor. Onun için uygulamada bir **Doz Kayıt
Defteri** var: hangi dozun onaylandığını **telefonun kendi hafızasına**, günün
tarihiyle birlikte yazıyor. Aşağıdaki diyagram tam olarak bu anı gösteriyor —
telefon hafızasında `26 Ekim günü: 1 ve 3 numaralı dozlar onaylandı` yazıyor ve
ekrandaki kartlar bununla birebir uyuşuyor.

Dikkat edilecek üç şey:

1. **Dört doz kartı, Hasta Ekranı'na aittir.** Ekran kapanırsa kartlar da yok olur.
2. **Kayıt Defteri ve Bildirim Gönderici tektir.** Uygulamada bunlardan yalnızca
   birer tane vardır, her ekran aynısını kullanır.
3. **Kamera ekranı bu anda yoktur.** O, yalnızca "Karekod Okut" düğmesine
   basıldığında ortaya çıkar (bkz. bölüm 2).

### Diyagram

```mermaid
classDiagram
    direction TB

    class uygulama["Uygulama : İlaç ve Yakınlık Takibi"] {
        Ekranın üst köşesinde DEMO etiketi var
    }

    class anaEkran["Ana Ekran : alt menüyü yöneten ekran"] {
        Seçili sekme = Hasta
        Diğer sekme = Yakınım
    }

    class hastaEkrani["Hasta Ekranı : bugünün ilaçları"] {
        Yükleme bitti
        Ekranda 4 doz kartı var
        Özet = Bugün 2 / 4 doz onaylandı
    }

    class yakinEkrani["Yakın Ekranı : aile takibi"] {
        TEMSİLİ EKRAN
        Gerçek hasta hesabı bağlı değil
    }

    class doz1["1. Doz Kartı"] {
        İlaç = Örnek İlaç A
        Saat = 08.00 Sabah
        Durum = İçtim olarak onaylandı
    }
    class doz2["2. Doz Kartı"] {
        İlaç = Örnek İlaç B
        Saat = 09.00 Sabah
        Durum = Alımı onaylanmadı
    }
    class doz3["3. Doz Kartı"] {
        İlaç = Örnek İlaç C
        Saat = 13.00 Öğle
        Durum = İçtim olarak onaylandı
    }
    class doz4["4. Doz Kartı"] {
        İlaç = Örnek İlaç A
        Saat = 20.00 Akşam
        Durum = Alımı onaylanmadı
    }

    class defter["Doz Kayıt Defteri : tek kopya"] {
        Görevi = onayları yazmak ve okumak
    }

    class bildirim["Bildirim Gönderici : tek kopya"] {
        Durum = henüz hiç bildirim denenmedi
    }

    class hafiza["Telefonun Hafızası"] {
        26 Ekim günü = 1. ve 3. dozlar onaylandı
    }

    uygulama --> anaEkran : açılışta bunu gösterir
    anaEkran --> hastaEkrani : seçili sekme
    anaEkran --> yakinEkrani : arka planda bekliyor
    hastaEkrani --> doz1 : kartları o tutar
    hastaEkrani --> doz2
    hastaEkrani --> doz3
    hastaEkrani --> doz4
    hastaEkrani --> defter : onayları yazdırır
    hastaEkrani ..> bildirim : deneme bildirimi istenirse
    defter --> hafiza : kalıcı olarak buraya yazar
```

![Nesne diyagramı — şu an ekranda ne var](diyagramlar/01_nesne_ekranda_ne_var.png)

### Koddaki karşılıkları

| Diyagramdaki Türkçe ad | Koddaki karşılığı |
|---|---|
| Uygulama | `MedicationApp` |
| Ana Ekran | `HomeShell` / `_HomeShellState` |
| Hasta Ekranı | `PatientPage` / `_PatientPageState` |
| Yakın Ekranı | `CaregiverPage` |
| Doz Kartı | `DemoDose` |
| Doz Kayıt Defteri | `DoseStorage.instance` |
| Bildirim Gönderici | `NotificationService.instance` |
| Telefonun Hafızası | `SharedPreferences` (`taken_2026-10-26`) |

---

## 2. Nesne Diyagramı — "Karekod okuturken ne var?"

### Sözel anlatım

Hasta "Karekod / İlaç Okut" düğmesine bastı. Ana ekran yerinde duruyor ama
**üstüne kamera ekranı açıldı** ve ana ekran cevabı bekliyor.

Kamera ekranının elinde bir "okudum mu?" bayrağı var. Bayrak **inik** olduğu
sürece kamera yeni kod kabul eder; ilk geçerli kod okunduğunda bayrak kalkar ve
aynı kod ikinci kez gönderilmez.

Kamera okuyamazsa diye bir **yedek yol** var: "Kodu elle gir" penceresi.
Diyagramdaki anda hasta 13 hane yazmış, 14 olması gerekiyor; bu yüzden pencere
uyarı gösteriyor ve kodu kabul etmiyor.

### Diyagram

```mermaid
classDiagram
    direction TB

    class anaEkran2["Ana Ekran : cevap bekliyor"] {
        Durum = kamera ekranından sonuç bekleniyor
    }
    class kameraEkrani["Kamera Ekranı : DataMatrix okut"] {
        Okudum bayrağı = inik
        Yani = yeni kod kabul edilebilir
    }
    class elleGiris["Elle Giriş Penceresi"] {
        Yazılan = 13 hane
        Uyarı = 14 haneli geçerli bir kod girin
    }
    class kamera["Telefon Kamerası"] {
        Görevi = kutudaki karekodu görüntülemek
    }

    anaEkran2 --> kameraEkrani : üstüne açtı
    kameraEkrani --> kamera : görüntüyü alır
    kameraEkrani --> elleGiris : kamera okuyamazsa yedek yol
```

![Nesne diyagramı — karekod okutma anı](diyagramlar/02_nesne_karekod_aninda.png)

### Koddaki karşılıkları

| Diyagramdaki Türkçe ad | Koddaki karşılığı |
|---|---|
| Kamera Ekranı | `ScannerPage` / `_ScannerPageState` |
| Okudum bayrağı | `handled` |
| Elle Giriş Penceresi | `_ManualGtinDialog` |
| Telefon Kamerası | `MobileScanner` |

---

## 3. Sıralama Diyagramı — "İçtim" dendiğinde ne oluyor?

### Sözel anlatım

Bu diyagram, **uygulama açılışından bir dozun onaylanmasına kadar** geçen yolu
adım adım gösterir. Yukarıdan aşağı okunur; her ok bir isteği, kesikli ok
dönen cevabı gösterir.

Özetle dört aşama var:

1. **Açılış.** Uygulama başlar. Sunucu bağlantısı henüz kurulmadığı için bu
   adım atlanır ve DEMO ekranı doğrudan açılır.
2. **Hatırlama.** Hasta Ekranı açılır açılmaz Kayıt Defteri'ne sorar:
   "Bugün hangi dozlar onaylanmıştı?" Defter telefonun hafızasına bakar ve
   `1 ve 3` cevabını verir. Ekran o kartları onaylı işaretler. Hastanın
   dünkü/bugünkü onayları böylece kaybolmaz.
3. **Onaylama.** Hasta "İçtim" der. Ekran **önce** kartı yeşile çevirir
   (kullanıcı beklemesin diye), **sonra** yeni listeyi defter aracılığıyla
   hafızaya yazar.
4. **Sonuç.** Üstteki özet "Bugün 3 / 4 doz onaylandı" olur.

Bilinçli olarak böyle yaptık ve bilinen sınırı şudur: ekran hemen güncellendiği
için, yazma işlemi başarısız olursa ekran ile hafıza kısa süre ayrışabilir.
Sprint 1'de ele alınacaktır.

### Diyagram

```mermaid
sequenceDiagram
    autonumber
    actor Hasta
    participant Uygulama as Uygulama
    participant Ekran as Hasta Ekranı
    participant Defter as Doz Kayıt Defteri
    participant Hafiza as Telefonun Hafızası

    rect rgb(238, 245, 255)
    Note over Hasta,Hafiza: 1) AÇILIŞ
    Hasta->>Uygulama: Uygulamayı açar
    Uygulama->>Uygulama: Sunucu bağlantısı yok, DEMO olarak devam eder
    Uygulama->>Ekran: Hasta sekmesini gösterir
    end

    rect rgb(238, 250, 242)
    Note over Hasta,Hafiza: 2) ÖNCEKİ ONAYLARI HATIRLAMA
    Ekran->>Defter: Bugün hangi dozlar onaylanmıştı?
    Defter->>Hafiza: 26 Ekim gününün kaydını oku
    Hafiza-->>Defter: 1. ve 3. dozlar onaylanmış
    Defter-->>Ekran: 1 ve 3
    Ekran-->>Hasta: Bugün 2 / 4 doz onaylandı
    end

    rect rgb(255, 248, 236)
    Note over Hasta,Hafiza: 3) YENİ BİR DOZU ONAYLAMA
    Hasta->>Ekran: 2. doz kartında İçtim düğmesine basar
    Ekran->>Ekran: Kartı hemen onaylı göster
    Ekran->>Defter: Onaylı dozlar artık 1, 2 ve 3
    Defter->>Hafiza: 26 Ekim gününe 1, 2, 3 yaz
    Hafiza-->>Defter: Yazıldı
    Defter-->>Ekran: Tamam
    Ekran-->>Hasta: Bugün 3 / 4 doz onaylandı
    end

    Note over Hasta,Hafiza: Kayıt yalnızca bu telefonda tutulur. Yakına bildirim gitmez, sunucuya gönderilmez.
```

![Sıralama diyagramı — İçtim onayı](diyagramlar/03_siralama_ictim_onayi.png)

---

## 4. Sıralama Diyagramı — Karekod okutma

### Sözel anlatım

Hasta ilaç kutusunun üzerindeki karekodu okutmak ister. İki yol vardır:

- **Kamera yolu:** Kutudaki karekod kameraya tutulur, okunan kod ana ekrana döner.
- **Elle giriş yolu:** Kamera okuyamazsa hasta 14 haneli numarayı yazar.

Her iki yolda da kod, ana ekrana dönmeden önce **kontrol edilir**: numaranın
son hanesi, GS1 standardının "kontrol hanesi" hesabıyla tutmalıdır. Tutmuyorsa
kod kabul edilmez ve hastaya uyarı gösterilir — böylece yanlış okunmuş veya
silik bir kutudan uydurma bir ilaç numarası üretilmez.

Önemli sınır: bu işlem yalnızca **numaranın biçimsel geçerliliğini** gösterir.
İlacın gerçekten o ilaç olduğunu, doğru ilaç olduğunu veya güvenli olduğunu
**kanıtlamaz**. Ürün eşleştirme ve etkileşim kontrolü henüz bağlı değildir ve
ekrandaki mesaj da bunu açıkça söyler.

### Diyagram

```mermaid
sequenceDiagram
    autonumber
    actor Hasta
    participant Ekran as Ana Ekran
    participant Kamera as Kamera Ekranı
    participant Kontrol as Kod Kontrolcüsü

    Hasta->>Ekran: Karekod / İlaç Okut düğmesine basar
    Ekran->>Kamera: Kamera ekranını açar

    alt Kamera kodu okuyabildi
        Hasta->>Kamera: Kutudaki karekodu kameraya tutar
        Kamera->>Kamera: Aynı kodu ikinci kez göndermemek için işaretler
        Kamera-->>Ekran: Okunan kodu geri verir
    else Kamera okuyamadı, elle giriş
        Hasta->>Kamera: Kodu elle gir seçeneğine basar
        Hasta->>Kamera: 14 haneli numarayı yazar ve Onayla der
        Kamera->>Kontrol: Bu numara geçerli mi?
        alt Numara geçersiz
            Kontrol-->>Kamera: Geçersiz
            Kamera-->>Hasta: 14 haneli geçerli bir kod girin
        else Numara geçerli
            Kontrol-->>Kamera: Geçerli
            Kamera-->>Ekran: Kodu geri verir
        end
    end

    Ekran->>Kontrol: Koddan ilaç numarasını ayıkla
    Kontrol-->>Ekran: İlaç numarası veya ayıklanamadı

    alt İlaç numarası okundu
        Ekran-->>Hasta: Numara okundu. Ürün eşleştirme ve tıbbi kontrol henüz bağlı değil.
    else Ayıklanamadı
        Ekran-->>Hasta: Kod okundu fakat numara ayrıştırılamadı. Ürün doğrulanmadı.
    end
```

![Sıralama diyagramı — karekod okutma](diyagramlar/04_siralama_karekod_okutma.png)

### Koddaki karşılıkları

| Diyagramdaki Türkçe ad | Koddaki karşılığı |
|---|---|
| Kod Kontrolcüsü | `gs1_parser.dart` |
| Numara geçerli mi? | `normalizeManualGtin()` + `isValidGtin14()` |
| İlaç numarasını ayıkla | `extractGtin()` |
| İlaç numarası | GS1 GTIN-14 |

---

## 5. Sıralama Diyagramı — Deneme bildirimi

### Sözel anlatım

Sprint 0'da gerçek ilaç hatırlatması **yoktur**. Yalnızca "telefon bildirimi
gösterebiliyor muyuz?" sorusunu sınayan bir deneme düğmesi vardır.

Buradaki asıl mesele **izin**: telefon, bildirim göstermek için kullanıcıdan
izin ister. Kullanıcı izin vermezse bildirim gösterilemez. Böyle bir durumda
uygulamanın "gönderildi" demesi yanıltıcı olurdu — bu yüzden iki durumu
ayırıyoruz ve izin yoksa hastaya ayarlardan izni açmasını söylüyoruz.

### Diyagram

```mermaid
sequenceDiagram
    autonumber
    actor Hasta
    participant Ekran as Hasta Ekranı
    participant Gonderici as Bildirim Gönderici
    participant Telefon as Telefon İşletim Sistemi

    Hasta->>Ekran: Telefonuma deneme bildirimi gönder
    Ekran->>Gonderici: Deneme bildirimi göster
    Gonderici->>Telefon: Bildirim izni var mı?

    alt İzin verilmedi
        Telefon-->>Gonderici: İzin yok
        Gonderici-->>Ekran: Gösterilemedi
        Ekran-->>Hasta: Bildirim izni verilmedi. Telefon ayarlarından izni açın.
    else İzin verildi
        Telefon-->>Gonderici: İzin var
        Gonderici->>Telefon: DEMO bildirimini göster
        Telefon-->>Hasta: İlaç Hatırlatıcısı — DEMO bildirimi görünür
        Gonderici-->>Ekran: Gösterildi
        Ekran-->>Hasta: Deneme bildirimi gönderildi.
    end

    Note over Hasta,Telefon: Bu bir deneme bildirimidir. Saatli ilaç hatırlatma planı Sprint 0'da yoktur.
```

![Sıralama diyagramı — deneme bildirimi](diyagramlar/05_siralama_deneme_bildirimi.png)

---

## Hepsini bir cümleyle toparlarsak

Sprint 0'da yaptığımız şey şudur: hastanın **bugünkü dozlarını listeleyen**,
"İçtim" onayını **telefonda kalıcı olarak saklayan**, ilaç kutusundaki karekodu
**biçimsel olarak doğrulayarak okuyan** ve telefonun **bildirim gösterebildiğini
sınayan** bir DEMO uygulama. Sunucu, hesap girişi, gerçek hatırlatma planı ve
ilaç etkileşim kontrolü sonraki sprintlerin işidir.
