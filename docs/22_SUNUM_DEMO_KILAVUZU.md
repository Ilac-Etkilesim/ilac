# Sunum demo kılavuzu — canlı gösterim

Sunum sırasında uygulamayı bilgisayardan çalıştırmak için. **Sunumdan 15 dakika önce** 1. ve 2. adımları yapıp uygulamayı açık bırakın.

## 1. Emülatörü başlat (yaklaşık 1 dakika)

```bash
export ANDROID_HOME=/opt/android-sdk
export PATH="$PATH:/opt/android-sdk/emulator:/opt/android-sdk/platform-tools"
emulator -avd ilac_pixel -gpu swiftshader_indirect -no-snapshot -no-boot-anim &
```

Açıldığını doğrula: `adb devices` → `emulator-5554   device`

## 2. Uygulamayı kur ve başlat (ilk seferde ~2 dk, sonra ~30 sn)

```bash
cd ~/Desktop/MobilUygulama/ilac
git checkout dev && git pull
export PATH="$PATH:$HOME/fvm/default/bin"
fvm flutter run -d emulator-5554
```

Terminali kapatma: `r` ile yeniden yükler, `q` ile çıkar.

## 3. Demo akışı (sunumun 5. slaydıyla aynı sıra)

| # | Yapılacak | Söylenecek |
|---|---|---|
| 1 | Ana ekranı göster, bir ilaca **"İçtim"** bas | "Tek dokunuş, büyük buton. İşaretlendi." |
| 2 | Terminalde `q` → tekrar `fvm flutter run -d emulator-5554`, ya da emülatörde uygulamayı kapatıp aç | "Uygulamayı tamamen kapattım, açıyorum — onay duruyor." |
| 3 | **Karekod / İlaç Okut** → kamera izni çıkınca **"Don't allow"** | "Kamera çalışmadığında kullanıcı tıkanmasın istedik." |
| 4 | **"Kodu elle gir"** → `99990000000008` → **Onayla** | "Kod doğrulanıyor, kontrol basamağı tutmazsa kabul etmiyoruz." |
| 5 | Alttaki mesajı okut | "Kod okundu ama ürün eşleştirme ve tıbbi kontrol henüz bağlı değil — bunu gizlemiyoruz." |
| 6 | Aşağı kaydır → **"Telefonuma deneme bildirimi gönder"** → **Allow** | "İzin akışı. İzin verilmezse kullanıcıya açıkça söylüyoruz." |
| 7 | Bildirim çekmecesini aşağı çek | "Hatırlatma gerçekten düştü." |

## 4. Demo çökerse

- Sunumun 5. slaydında **aynı akışın dört ekran görüntüsü** var. Ekranı slayta geri alıp oradan anlat: *"Kayıtlı görüntülerden devam edeyim."* Özür dileme, akışı bozma.
- Emülatör donarsa: `adb kill-server && adb start-server`, sonra emülatörü kapatıp 1. adımı tekrarla.
- `flutter run` hata verirse: `fvm flutter clean && fvm flutter pub get` sonra tekrar dene (bu 3-4 dakika sürer — sunum sırasında deneme, ekran görüntülerine geç).

## 5. Sunum öncesi kontrol listesi

- [ ] Emülatör açık, uygulama çalışıyor
- [ ] Bildirim izni **verilmemiş** durumda (temiz demo için: emülatörde uygulamayı kaldırıp yeniden kur, ya da Ayarlar → Apps → izni kapat)
- [ ] Doz onayları temiz (bugün hiç "İçtim" basılmamış) — sıfırlamak için emülatörde: Ayarlar → Apps → İlaç ve Yakınlık Takibi → Storage → Clear data
- [ ] Ekran paylaşımında emülatör penceresi görünür ve yeterince büyük
- [ ] Sunum destesi ayrı sekmede açık, 5. slaytta bekliyor

## 6. Hatırlatma

Demoda gösterilen tüm ilaçlar ve kodlar **kurgusaldır**. Kamera ile gerçek bir ilaç kutusundan okuma testi henüz yapılmadı; soru gelirse bunu açıkça söyleyin: *"Gerçek kutuyla kamera testini önümüzdeki hafta fiziksel telefonda yapacağız."*
