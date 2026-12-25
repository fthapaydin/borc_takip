# Borç ve alacak takibi

Vadeli çalışan firmalar için: kimden ne alınacak, kime ne ödenecek, vadesi ne zaman. Kurallar, eksikler ve bekleyen kararlar `dokuman/SPEC.md` içindedir. Çalışma düzeni `CLAUDE.md` içindedir.

- `app/`: Flutter mobil uygulama
- `backend/`: Node + PostgreSQL API

## Yerelde çalıştırma

Gerekenler: Node 22.18 veya üstü, Flutter 3.50 veya üstü. PostgreSQL ya da Docker kurmak gerekmez, `npm install` yerel bir PostgreSQL getirir.

Sunucu:

```
cd backend
npm install
npm run dev
```

API `http://localhost:4100/api/v1` adresinde açılır. Veriler `backend/.yerel/` içinde kalır; depoya girmez.

E-posta gönderilmez: kayıt ve parola kodları sunucunun penceresinde ve `backend/.yerel/posta.log` dosyasında görünür.

Uygulama (sunucu açıkken, başka bir pencerede):

```
cd app
flutter pub get
flutter run
```

Android emülatörü sunucuyu kendisi bulur. Gerçek telefonda bilgisayarın yerel ağ adresi verilir: `flutter run --dart-define=API_URL=http://BILGISAYARIN_IP_ADRESI:4100/api/v1`. Yayın derlemesi yalnızca `https://` adresini kabul eder.

## Testler

```
cd backend
npm test

cd app
flutter analyze
flutter test
```

Sunucu testleri geçici bir veritabanı açıp siler, yerel verilere dokunmaz. Tek dosya: `npm test -- tests/ledger.test.ts`.

Uçtan uca deneme gerçek yerel sunucuya bağlanır; önce `npm run dev` açık olmalı:

```
cd app
flutter test e2e
```

## Ürün adını değiştirme

`app/assets/marka.json` içindeki ad; uygulama içi başlık, Android uygulama adı ve e-postalar buradan okunur. iOS adı (`app/ios/Runner/Info.plist`) ve web başlığı (`app/web/index.html`) derleme dosyası olduğu için ayrıca değişir. Mağazaya çıkmadan önce paket adı (`app.borctakip.borc_takip`) da kesinleşmeli; yayından sonra değişmez.

## Yayına almadan önce

`backend/.env.example` içindeki ayarlar doldurulur, `npm run migrate` şemayı kurar, `npm start` sunucuyu açar. E-posta sağlayıcısı eklenmeden sunucu üretimde bilerek açılmaz.
