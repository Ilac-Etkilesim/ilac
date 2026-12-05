# Sınıf ve Sıralama (Sequence) Diyagramları — Sprint 0

Bu diyagramlar mevcut `lib/` kodundan çıkarılmıştır (demo/Sprint 0 kapsamı).
Supabase/Auth/FCM sunucu tarafı henüz bağlı olmadığı için diyagramlarda yer almaz.

## 1. Sınıf Diyagramı

```mermaid
classDiagram
    class MedicationApp {
        +build(BuildContext) Widget
    }
    class HomeShell {
        -int selectedIndex
        -_scan() Future~void~
        +build(BuildContext) Widget
    }
    class PatientPage {
        -DoseStorage _doseStorage
        -bool _loading
        -List~DemoDose~ doses
        -_loadDoses() Future~void~
        -_toggleDose(DemoDose) Future~void~
        -_testNotification() Future~void~
        +build(BuildContext) Widget
    }
    class DemoDose {
        +int id
        +String label
        +String dose
        +String time
        +String period
        +bool taken
    }
    class CaregiverPage {
        +build(BuildContext) Widget
    }
    class ScannerPage {
        -bool handled
        -_onDetect(BarcodeCapture) void
        -_enterManually() Future~void~
        +build(BuildContext) Widget
    }
    class _ManualGtinDialog {
        -TextEditingController _controller
        -String? _error
        -_submit() void
    }
    class DoseStorage {
        <<service>>
        +instance DoseStorage$
        +dayKey(DateTime) String$
        +loadTaken(DateTime) Future~Set~int~~
        +saveTaken(DateTime, Set~int~) Future~void~
    }
    class NotificationService {
        <<service>>
        +instance NotificationService$
        -bool _initialized
        -_prepare() Future~void~
        +showTestNotification() Future~bool~
    }
    class Gs1Parser {
        <<utility>>
        +extractGtin(String?) String?$
        +normalizeManualGtin(String) String?$
        +isValidGtin14(String) bool$
    }

    MedicationApp --> HomeShell : home
    HomeShell --> PatientPage : IndexedStack[0]
    HomeShell --> CaregiverPage : IndexedStack[1]
    HomeShell --> ScannerPage : push (karekod okut)
    HomeShell ..> Gs1Parser : extractGtin(code)
    PatientPage "1" o-- "many" DemoDose : doses
    PatientPage --> DoseStorage : loadTaken / saveTaken
    PatientPage --> NotificationService : showTestNotification
    ScannerPage --> _ManualGtinDialog : showDialog
    _ManualGtinDialog ..> Gs1Parser : normalizeManualGtin
    Gs1Parser ..> Gs1Parser : isValidGtin14
```

![Sınıf diyagramı](diyagramlar/sinif_diyagrami.png)


## 2. Sıralama Diyagramı — Karekod Okutma

```mermaid
sequenceDiagram
    actor Kullanici as Hasta
    participant HomeShell
    participant ScannerPage
    participant MobileScanner
    participant Gs1Parser

    Kullanici->>HomeShell: "Karekod / İlaç Okut" dokunur
    HomeShell->>ScannerPage: Navigator.push()
    ScannerPage->>MobileScanner: kamerayı başlat
    MobileScanner-->>ScannerPage: onDetect(BarcodeCapture)
    alt DataMatrix bulundu
        ScannerPage->>ScannerPage: handled = true
        ScannerPage-->>HomeShell: Navigator.pop(rawValue)
    else kamera başarısız / kullanıcı elle girer
        Kullanici->>ScannerPage: "Kodu elle gir"
        ScannerPage->>ScannerPage: showDialog(_ManualGtinDialog)
        Kullanici->>ScannerPage: 14 haneli kod yazar + Onayla
        ScannerPage->>Gs1Parser: normalizeManualGtin(input)
        Gs1Parser->>Gs1Parser: isValidGtin14(cleaned)
        Gs1Parser-->>ScannerPage: "(01)gtin" veya null
        alt gecersiz kod
            ScannerPage-->>Kullanici: hata metni goster
        else gecerli kod
            ScannerPage-->>HomeShell: Navigator.pop(normalized)
        end
    end
    HomeShell->>Gs1Parser: extractGtin(code)
    Gs1Parser-->>HomeShell: gtin veya null
    HomeShell-->>Kullanici: SnackBar ("GTIN: ... — eşleştirme/kontrol henüz bağlı değil")
```

![Sıralama diyagramı — karekod okutma](diyagramlar/siralama_karekod_okutma.png)


## 3. Sıralama Diyagramı — Doz Onayı (İçtim)

```mermaid
sequenceDiagram
    actor Kullanici as Hasta
    participant PatientPage
    participant DoseStorage
    participant SharedPreferences

    Kullanici->>PatientPage: sayfayi acar
    PatientPage->>DoseStorage: loadTaken(bugun)
    DoseStorage->>SharedPreferences: getInstance() + getStringList(dayKey)
    SharedPreferences-->>DoseStorage: kayitli id listesi (veya null)
    DoseStorage-->>PatientPage: Set~int~ takenIds
    PatientPage-->>Kullanici: doz kartlarini isaretli/isaretsiz goster

    Kullanici->>PatientPage: "Içtim" butonuna dokunur
    PatientPage->>PatientPage: dose.taken = !dose.taken (setState)
    PatientPage->>DoseStorage: saveTaken(bugun, takenIds)
    DoseStorage->>SharedPreferences: setStringList(dayKey, ids)
    SharedPreferences-->>DoseStorage: tamamlandi
    DoseStorage-->>PatientPage: Future tamamlandi
    PatientPage-->>Kullanici: "Bugün x/4 doz onaylandı" guncellenir
```

![Sıralama diyagramı — doz onayı](diyagramlar/siralama_doz_onayi.png)


## 4. Sıralama Diyagramı — Deneme Bildirimi

```mermaid
sequenceDiagram
    actor Kullanici as Hasta
    participant PatientPage
    participant NotificationService
    participant FlutterLocalNotificationsPlugin as Plugin
    participant Isletim as "Android/iOS"

    Kullanici->>PatientPage: "Telefonuma deneme bildirimi gönder"
    PatientPage->>NotificationService: showTestNotification()
    NotificationService->>Plugin: initialize() (ilk cagri)
    NotificationService->>Isletim: requestNotificationsPermission()
    Isletim-->>NotificationService: izin verildi / reddedildi
    alt izin reddedildi
        NotificationService-->>PatientPage: false
        PatientPage-->>Kullanici: "Bildirim izni verilmedi" uyarisi
    else izin verildi
        NotificationService->>Plugin: show(id, baslik, govde)
        Plugin->>Isletim: bildirimi goster
        NotificationService-->>PatientPage: true
        PatientPage-->>Kullanici: "Deneme bildirimi gönderildi"
    end
```

![Sıralama diyagramı — deneme bildirimi](diyagramlar/siralama_deneme_bildirimi.png)

