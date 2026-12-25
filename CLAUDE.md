# Çalışma kuralları

Vadeli çalışan firmalar için borç ve alacak takibi. `app/` Flutter, `backend/` Node + PostgreSQL. Kullanıcıyla Türkçe, kısa ve sade konuş.

## Her işte sıra

1. **Kural:** `dokuman/SPEC.md` içindeki satırı bul; yoksa ya da değişecekse önce onu yaz.
2. **Test:** Kuralı sınayan test yazılır.
3. **Kod:** Testi geçiren en sade çözüm yazılır.
4. **Kontrol:** Testler çalışır; arayüz değiştiyse ekrana bakılır.
5. **Kayıt:** Spec'te satırın durumu güncellenir ve **commit atılır**.

**Her adımda commit atılır.** Bir adım tek bir anlamlı iştir; biten iş commit'lenmeden sonrakine geçilmez, ilgisiz işler aynı commit'e konmaz. Mesaj Türkçe ve kısa yazılır, varsa kural numarasıyla başlar: `ODE-2: ödeme kalandan fazla olamaz`. Commit için sormaya gerek yok.

Yalnızca denenen iş "Var" olur. Yapılmayanı ve denenmeyeni kullanıcıya açıkça söyle.

## Önce kullanıcıya sor

- Uzak depo açma, push, dağıtım, mağazaya gönderme
- Canlı veritabanına yazma
- Ücretli ya da harici hesap açma
- "Öneri" durumundaki bir şeyi yapma

## Değişmez kurallar

- Para ve altın tam sayıdır (kuruş, miligram). `double` ile hesap yapma.
- Firma ayrımını veritabanı zorlar (satır güvenliği). Yeni tablo, kuralı ve başka firmanın reddedildiği testle birlikte gelir.
- Uygulanmış migration dosyası değiştirilmez, yenisi eklenir.
- Kayıt silinmez, iptal edilir. Kalan tutar hesaplanır, saklanmaz.
- Sır (anahtar, parola, `.env`) ve gerçek müşteri verisi depoya, teste ve günlüğe girmez.
- Ürün adı yalnızca `app/assets/marka.json` içinde yazar.
