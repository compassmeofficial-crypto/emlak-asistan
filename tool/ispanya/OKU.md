# Yeni ülke ekleme notu (örnek: İspanya)

Durum: 28.12.2026'da deneme olarak yapıldı, beklemede. Ana dala birleştirilmedi, yayımlanmadı, telefonda denenmedi.

## Kodda nerede
- `lib/ulke.dart`: ülke seçimi (şimdilik dil `es` ise İspanya) ve kayıtların para birimi.
- `assets/data/es/`: ülkenin veri dosyaları. `assets/l10n/ulke_es.json`: ülkeye özgü metin katmanı.
- `lib/suc.dart`, `lib/screens/map_screen.dart`: suç oranı kartı ve harita renkleri.
- `lib/doviz.dart`: euro tabanlı kurlar (ECB, yedek ExchangeRate-API).
- `tool/es_guncelle.py` + `.github/workflows/es-guncelle.yml`: aylık kira ve faiz güncellemesi (ana dalda değilken çalışmaz).
- `test/ispanya_test.dart`: sınamalar.

## Kaynaklar
| Veri | Kaynak | İzin |
|---|---|---|
| m² fiyatı | Ministerio de Vivienda, VDP006_01.csv | CC BY 4.0 |
| Suç | Portal Estadístico de Criminalidad, 1509011 (il) ve 1509012 (belediye) | ticari kullanım serbest, kaynak ve tarih yazılır |
| Nüfus | INE 2025 (mapSpain paketi `pobmun25`) | CC BY 4.0 |
| Sınırlar | IGN (npm `es-atlas` 0.6.0) | CC BY 4.0 scne.es |
| Kira artışı | INE tablo 72975 (IRAV) | CC BY 4.0 |
| Kredi faizi | Banco de España be1901.csv, D_1T9H0000 (IRPH) | kaynak yazılır; ticari kullanım ayrıca teyit edilmeli |

`veri_kur.py` geçici klasör yollarıyla yazıldı; yeniden çalıştırmadan önce yollar ve indirilen dosyalar yenilenmeli.
`kfe.json` içindeki `bolge` adları betikten sonra eklendi. `fiyat.txt` ve `ccaa.txt` Bakanlık dosyasından alınan satırlardır.

## Üçüncü ülkeden önce
1. Ülkeyi dilden ayır: kullanıcı seçsin, dil yalnızca önersin.
2. `Ulke.ispanya` koşullarını ülke başına bir ayar nesnesine taşı.
3. Veriyi uygulamaya gömmek yerine seçilen ülkeninkini indir.

## Eksikler
Kira m² fiyatı, dükkân/ofis fiyatı, altın, bölge bölge alım vergisi, İspanya sözleşmeleri (hukukçu gerekir).
