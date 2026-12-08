\# Haftalık Liderlik Raporu — Sprint 3



\*\*Dönem:\*\* 23–29 Kasım 2026  

\*\*Sprint lideri:\*\* Gizem  

\*\*Devralınan lider:\*\* Metehan (Sprint 2)  

\*\*Devralan lider:\*\* Metehan (Sprint 4)  

\*\*İlgili Issue:\*\* #29  

\*\*Rapor tarihi:\*\* 9 Aralık 2026



Bu rapor Sprint 3 çalışmalarının geriye dönük değerlendirilmesi amacıyla hazırlanmıştır. GitHub üzerinden doğrulanan bilgiler esas alınmıştır.



\## 1. Sprint amacı



Sprint 3 kapsamında karekod okuma sisteminin ilaç kataloğuyla birleştirilmesi, GTIN üzerinden ürün adı ve etken madde bilgilerinin sorgulanması ve sonuçların kullanıcıya gösterilmesi hedeflenmiştir.



\## 2. Görev takibi



| Issue | Sorumlu | Görev | Güncel durum |

|---|---|---|---|

| #30 | Ali | GTIN ile katalog sorgusu | Kapalı |

| #31 | Melike | Flutter katalog servisi | Kapalı |

| #32 | Afra | Tarama sonuç ekranı | Kapalı |

| #33 | Metehan | Katalog erişim yetkileri ve RLS | Kapalı |

| #34 | Eray | CI ve APK derleme | Kapalı |

| #35 | Ahmet | Fiziksel Android cihaz testi | Açık |

| #36 | Merve | Zamanlanmış yerel hatırlatma | Kapalı |



Rapor tarihi itibarıyla yedi teknik görevin altısı kapatılmıştır. Issue kapanışları, bütün kabul kriterlerinin bağımsız olarak doğrulandığı anlamına gelmemektedir.



\## 3. PR ve geliştirme süreci



\- PR #37: Flutter katalog servisi geliştirildi.

\- PR #41: Tarama sonucunda ürün adı ve etken madde gösterimi eklendi.

\- PR #43: FNC1 ayrıştırma, desteklenmeyen barkod uyarısı ve flaş desteği geliştirildi.



Bu üç PR, Sprint 4 döneminde 4 Aralık 2026 tarihinde dev dalına birleştirildi.



Teknik inceleme ve liderin süreç onayının ayrı ayrı kaydedilmesi hedeflenmiştir. Sprint 3 dönemindeki bütün süreç onayları doğrulanamamıştır.



\## 4. Karşılaşılan sorunlar



\- Fiziksel Android cihaz erişimi ve ortak test oturumu.

\- Karekod ayrıştırma sırasında karşılaşılan FNC1 problemi.

\- Katalog servisi ile sonuç ekranı arasındaki geliştirme bağımlılıkları.

\- PR inceleme ve birleştirme süreçlerinin sonraki sprinte uzaması.

\- Sprint 2 liderlik raporunun eksik olması.



FNC1 problemi PR #43 kapsamında ele alınmıştır.



\## 5. Cihaz testi



Fiziksel Android telefonla ortak test oturumunun tarih, saat ve katılımcı bilgileri doğrulanamamıştır.



Emülatör testleri fiziksel cihaz testinin yerine tamamlanmış kabul edilmemiştir. İlgili doğrulamalar #7 ve #35 üzerinden takip edilmelidir.



\## 6. Liderlik kabul kriterleri



| Kabul kriteri | Durum |

|---|---|

| Yedi teknik görevin değerlendirilmesi | Tamamlandı |

| Sprint içinde tıkanan işlerin bölünmesi veya devredilmesi | Doğrulanamadı |

| PR süreç onayları | Kısmen doğrulandı |

| Fiziksel cihaz ortak test planı | Doğrulanamadı |

| Sprint 2 liderlik devrinin kapatılması | Doğrulanamadı |

| Sprint 3 liderlik raporunun hazırlanması | Tamamlandı |

| Raporun Sprint 4 liderine iletilmesi | Bekliyor |



\## 7. Sprint 4 devir notları



\- Katalog sorgusunun etkileşim kontrol servisine bağlanması.

\- GTIN doğrulama ve manuel giriş hata mesajlarının iyileştirilmesi.

\- Fiziksel Android cihaz testlerinin tamamlanması.

\- Açık PR ve Issue'ların takip edilmesi.

\- Eksik veri ve sorgulama hatalarının kullanıcıya açık biçimde gösterilmesi.



\## 8. Sonuç



Sprint 3 kapsamında hedeflenen katalog sorgusu ve tarama sonuç ekranı geliştirmeleri sonraki sprintte dev dalına alınmıştır.



Fiziksel cihaz testi ve bazı liderlik süreçlerine ilişkin doğrulamalar eksik kalmıştır. Bu eksiklikler raporda açıkça belirtilmiştir.



\## 9. Kanıtlar



\- Issue #29–#36

\- Issue #7

\- PR #37, #41 ve #43

\- docs/18\_HAFTALIK\_LIDERLIK\_RAPORU\_2026-12-06.md



\*\*Tıbbi sınır:\*\* Ürün bilgilerinin katalogda bulunması, ilacın güvenli olduğunu veya etkileşim bulunmadığını göstermez.

