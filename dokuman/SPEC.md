# Borç ve alacak takibi: kurallar (spec)

Başlangıç: 26.12.2026. Kapsam: mobil uygulama (`app/`), sunucu (`backend/`), veritabanı (`backend/migrations/`).

Bu dosya sistemin **ne yapması gerektiğini** söyler. Sıra hep aynıdır: önce kural, sonra test, sonra kod. Kod ile kural çelişirse hangisinin yanlış olduğuna karar verilmeden kod değiştirilmez.

Durumlar:
- **Var**: kodu yazıldı ve sağdaki kontrolle denendi.
- **Denenmedi**: kodu var, gerçek ortamda bakılmadı.
- **Eksik**: kural belli, kodu yok.
- **Öneri**: benim fikrim, onayınız yok. Kodu yazılmadı.
- **Varsayım**: siz söylemediniz, işi yürütmek için ben seçtim. Yanlışsa söyleyin, değişir.

Kontroller: `api` = `cd backend && npm test`, `uygulama` = `cd app && flutter test`, `akış` = gerçek sunucuya bağlı uçtan uca deneme (`cd app && flutter test e2e`).

## Ürün

Vadeli satış ya da vadeli alım yapan firma, kimden ne alacağını ve kime ne borcu olduğunu tek yerde görür; vadesi gelince haber alır.

Sözlük: **cari** = borç ya da alacak ilişkisi olan kişi veya firma. **Alacak** = bize ödenecek. **Borç** = bizim ödeyeceğimiz. **Kayıt** = tek bir alacak ya da borç. **Kalan** = tutar eksi geçerli ödemeler.

## 1. Hesap (HSP)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| HSP-1 | Firma e-posta ve parolayla kaydolur. Hesap, e-postaya giden 6 haneli kod girilince açılır. | Var | api, akış |
| HSP-2 | Kayıt, giriş ve şifremi unuttum yanıtları bir e-postanın kayıtlı olup olmadığını belli etmez. E-posta zaten kayıtlıysa ekrana değil, o adrese "zaten hesabınız var" yazılır. | Var | api |
| HSP-3 | Şifremi unuttum: 6 haneli kod 15 dakika geçerlidir, bir kez kullanılır, 5 yanlış denemede ölür. | Var | api, akış |
| HSP-4 | Parola sıfırlanınca bütün cihazlardaki oturumlar kapanır. | Var | api |
| HSP-5 | Parola değiştirmek eski parolayı ister; diğer cihazlar kapanır, bu cihaz açık kalır. | Var | api |
| HSP-6 | Parola en az 8, en çok 128 karakterdir; çok bilinen parolalar ve e-postanın kendisi kabul edilmez. | Var | api |
| HSP-7 | Her firmanın tek kullanıcısı vardır: sahibi. | Varsayım | |
| HSP-8 | Kullanıcı hesabını uygulama içinden kapatabilir. Mağazalar bunu zorunlu tutuyor. | Eksik | |

## 2. Giriş takibi ve oturum (OTR)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| OTR-1 | Başarılı ve başarısız her giriş kayda geçer: kim, ne zaman, hangi cihaz, hangi IP, sonuç. Kullanıcı kendi geçmişini Ayarlar'da görür. | Var | api |
| OTR-2 | Aynı e-posta ve IP için 15 dakikada 5, aynı e-posta için toplam 20 yanlış denemeden sonra giriş 15 dakika durur. Olmayan hesapta da aynı davranır. Aynı anda gönderilen denemeler sınırı aşamaz. | Var | api |
| OTR-3 | Erişim anahtarı 15 dakika, yenileme anahtarı 60 gün geçerlidir. Her yenilemede ikisi de değişir. | Var | api |
| OTR-4 | Kullanılıp değişmiş bir yenileme anahtarı tekrar gelirse çalınmış sayılır, oturum kapanır. Yanıt yolda kaybolduysa aynı anahtarla yeniden denenebilir. | Var | api |
| OTR-5 | Kullanıcı açık cihazlarını görür, istediğini ya da diğerlerinin tümünü kapatır. Kapatılan oturum hemen geçersiz olur. | Var | api |
| OTR-6 | Çıkışta sunucudaki oturum kapanır, cihazdaki anahtar ve bildirimler silinir. | Var | api, uygulama, akış |
| OTR-7 | Oturum anahtarı telefonun güvenli deposunda durur. | Denenmedi: kodu var, gerçek telefonda bakılmadı |  |

## 3. Yetki ve firma ayrımı (YET)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| YET-1 | Bir firma başka firmanın hiçbir kaydını göremez, değiştiremez, kendi kaydını onunkine bağlayamaz. Bunu veritabanı zorlar (satır güvenliği ve firma numaralı bağlar); sunucudaki bir hata bunu delemez. | Var | api |
| YET-2 | Sunucu firma bilgisini yalnızca oturumdan alır, istekten asla. | Var | api |
| YET-3 | Firma kayıtlarını okuyan veritabanı rolü parola ve oturum tablolarını göremez; oturum rolü de firma kayıtlarını göremez. | Var | api |

## 4. Cari (CAR)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| CAR-1 | Carinin adı zorunlu, telefonu ve notu isteğe bağlıdır. Arama Türkçe harfe takılmaz ("isik" yazınca "Işık" bulunur). | Var | api |
| CAR-2 | Cari ayrıntısında her birim için ayrı alacak ve borç kalanı görünür. Alacak ile borç birbirinden düşülmez. | Varsayım | |
| CAR-3 | Cari silinmez, arşivlenir. Kapanmamış kaydı olan cari arşivlenemez, arşivdeki cariye kayıt girilemez. | Var | api |

## 5. Borç ve alacak (KYT)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| KYT-1 | Kayıt bir cariye bağlıdır ve ya alacak ya borçtur. | Var | api, akış |
| KYT-2 | Birimler: ₺, dolar, euro, sterlin, gram altın (24 ayar) ve gram altın (22 ayar). | Varsayım | |
| KYT-3 | Tutar tam sayı tutulur: para kuruş, altın miligram olarak. Kayan noktalı sayı hiçbir yerde kullanılmaz. | Var | api |
| KYT-4 | Farklı birimler toplanmaz ve birbirine çevrilmez; toplamlar birim birim gösterilir. | Var | api |
| KYT-5 | Kaydın tutarı, birimi, yönü ve carisi sonradan değişmez. Yanlışsa neden yazılarak iptal edilir, yenisi girilir. Vade ve açıklama değişebilir. | Var | api |
| KYT-6 | Kayıt silinmez, iptal edilir. Geçerli ödemesi olan kayıt, ödemeleri iptal edilmeden iptal edilemez. | Var | api |
| KYT-7 | Ekleme, vade değişikliği, ödeme ve iptallerin hepsi işlem geçmişine kim, ne zaman, neyi bilgisiyle yazılır. Geçmiş değiştirilemez. | Var | api |

## 6. Ödeme (ODE)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| ODE-1 | Kısmi ödeme girilir ve kalandan düşer. Kalan sıfırlanınca kayıt kapanır. | Var | api, akış |
| ODE-2 | Ödeme kalandan fazla olamaz. Aynı anda iki ödeme girilse de aşılamaz. | Var | api |
| ODE-3 | Düğmeye iki kez basmak ya da bağlantı kopunca yeniden denemek ikinci bir ödeme (veya kayıt, cari) oluşturmaz. | Var | api, uygulama |
| ODE-4 | Ödeme silinmez, neden yazılarak iptal edilir; tutar kalana geri döner. | Var | api |
| ODE-5 | Ödeme, kaydın kendi birimiyle girilir (altın borcu gramla kapanır). Tahsil edilen ₺ karşılığı nota yazılabilir. | Varsayım | |
| ODE-6 | İleri tarihli ödeme girilemez. | Var | api |

## 7. Vade (VAD)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| VAD-1 | "Bugün" Türkiye saatine göre belirlenir. | Var | api |
| VAD-2 | Vade günü geciken sayılmaz; ertesi gün gecikir. | Varsayım | |
| VAD-3 | Vadesi belli olmayan kayıt girilebilir; listede en sonda durur, hatırlatması olmaz. | Varsayım | |
| VAD-4 | Özet ekranında toplam alacak, toplam borç, bugün vadesi gelenler ve gecikenler görünür. | Var | api, akış |
| VAD-5 | Vade listesi kayıt sayısı ne olursa olsun tamamını gösterir (parça parça yüklenir). | Var | api |
| VAD-6 | Bir kaydın tek vadesi vardır. Taksit için her taksit ayrı kayıt girilir. | Varsayım | |

## 8. Hatırlatma (HAT)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| HAT-1 | Vade günü saat 09.00'da telefona bildirim gelir: "Ödemenizin günü geldi" ya da "Tahsilat günü geldi". | Denenmedi: hangi gün, hangi metin testli; telefonda bildirimin düştüğü görülmedi | uygulama |
| HAT-2 | Vadeden 3 gün önce ve vade geçtikten 1 gün sonra da bildirim gelir. | Öneri (uygulandı, kapatmak kolay) | |
| HAT-3 | Aynı gün birden çok vade varsa tek bildirimde toplanır. | Var | uygulama |
| HAT-4 | Kapanan ya da iptal edilen kaydın bildirimi kurulmaz. Bildirimler Ayarlar'dan kapatılabilir. | Var | uygulama |
| HAT-5 | Uygulama uzun süre açılmasa da sunucudan bildirim gider. | Eksik: Firebase hesabı ister. Şimdilik bildirimler telefonun son gördüğü listeye göre kurulur | |

## 9. Güvenlik (GUV)

| No | Kural | Durum | Kontrol |
|---|---|---|---|
| GUV-1 | Parolalar yalnızca scrypt özetiyle saklanır; hiçbir yanıtta ve günlükte yer almaz. | Var | api |
| GUV-2 | Oturum anahtarları ve kodlar veritabanında yalnızca özet olarak durur. | Var | api |
| GUV-3 | Kullanıcıya ham veritabanı hatası gösterilmez, anlaşılır Türkçe açıklama gösterilir. | Var | api |
| GUV-4 | Yayın sürümü düz HTTP ile sunucuya bağlanmaz. | Var | uygulama |
| GUV-5 | Üretimde gizli anahtar ya da e-posta sağlayıcısı yoksa sunucu açılmaz. Kodlar günlüğe yalnızca geliştirmede yazılır. | Var | api |
| GUV-6 | IP başına istek sınırı vardır. | Var | api |

## 10. Öneriler (kodu yok, onayınızı bekliyor)

| No | Fikir | Not |
|---|---|---|
| ONR-1 | Karşı tarafa bağlantı gider, borcu onaylar ya da itiraz eder. | Rakiplerde görmediğimiz özellik. Herkese açık bir web sayfası ve alan adı ister. Onay senet yerine geçmez; uygulamada böyle bir ifade kullanılmaz. |
| ONR-2 | Firmaya aylık abonelik ve deneme süresi. | Fiyat ve ödeme yolu kararı gerekir. |

## Sizde bekleyen kararlar

1. Ürünün adı. Geçici ad "Vade Defteri"; tek dosyadan değişir: `app/assets/marka.json`. Mağaza paket adı da ada göre bir kez seçilecek.
2. Altın borcu ₺ ile ödenince ne olsun: o günkü kurla mı düşsün, yoksa hep gram mı girilsin? (ODE-5)
3. Çeyrek, yarım, tam altın gibi adetli birimler gerekli mi? (KYT-2)
4. Taksitli kayıt gerekli mi? (VAD-6)
5. Firmada birden çok kişi kullanacak mı, herkes her şeyi görecek mi? (HSP-7)
6. Aynı cariyle hem borç hem alacak varsa mahsuplaşma olsun mu? (CAR-2)
7. Karşı taraf onayı yapılsın mı? (ONR-1)
8. Kodları göndermek için e-posta sağlayıcısı, sunucu için barındırma ve bildirim için Firebase hesabı.
