/// İlan sitelerinden kopyalanan yazıdan mülk bilgilerini çıkarır. İnternete çıkmaz;
/// yalnızca kullanıcının yapıştırdığı metne bakar. Bulunamayan alan boş kalır.
class IlanBilgi {
  String? baslik, tur, islem, il, ilce, mahalle, ada, parsel;
  double? fiyat, m2;
  int? oda, kat, toplamKat, binaYasi;
  bool? asansor, otopark;

  /// Dolu alan sayısı ve toplam alan sayısı.
  int get dolu =>
      [
        baslik,
        tur,
        islem,
        il,
        ilce,
        mahalle,
        ada,
        parsel,
        fiyat,
        m2,
        oda,
        kat,
        toplamKat,
        binaYasi,
        asansor,
        otopark,
      ].where((e) => e != null).length;
  static const toplam = 16;
}

class IlanAyikla {
  /// Türkçe küçük harf (İ→i, I→ı).
  static String kucuk(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  static String _buyukBas(String s) {
    String bh(String k) =>
        k.isEmpty ? k : (k[0] == 'i' ? 'İ' : (k[0] == 'ı' ? 'I' : k[0].toUpperCase())) + k.substring(1);
    return kucuk(s).split(RegExp(r'\s+')).map(bh).join(' ');
  }

  static double? _sayi(String s) {
    final t = s.replaceAll(RegExp(r'[.\s]'), '').replaceAll(',', '.');
    return double.tryParse(t);
  }

  static String? _bul(String k, String desen, [int grup = 1]) {
    final m = RegExp(desen, caseSensitive: false, unicode: true).firstMatch(k);
    return m?.group(grup)?.trim();
  }

  static IlanBilgi coz(String metin) {
    final b = IlanBilgi();
    final ham = metin.replaceAll('\r', '');
    final k = kucuk(ham);
    const ay = r'\s*[:\-]?\s*';

    // Fiyat: "12.500.000 TL" / "12.500.000 ₺"
    final f = RegExp(r'(\d{1,3}(?:[.\s]\d{3})+|\d{4,})(?:,\d+)?\s*(?:tl|₺)', caseSensitive: false).firstMatch(k);
    if (f != null) b.fiyat = _sayi(f.group(1)!);

    final brut =
        _bul(k, r'(?:m²|m2|metrekare)\s*\(?\s*brüt\s*\)?' + ay + r'(\d{1,6})') ??
        _bul(k, r'brüt\s*(?:m²|m2|metrekare|alan)?' + ay + r'(\d{1,6})') ??
        _bul(k, r'(\d{2,6})\s*(?:m²|m2(?![0-9a-zçğıöşü]))');
    if (brut != null) b.m2 = double.tryParse(brut);

    final oda =
        RegExp(r'oda\s*sayısı' + ay + r'(\d{1,2})\s*\+\s*(\d)', caseSensitive: false).firstMatch(k) ??
        RegExp(r'\b(\d{1,2})\s*\+\s*(\d)\b').firstMatch(k);
    if (oda != null) b.oda = int.tryParse(oda.group(1)!);

    final yas = _bul(k, r'bina\s*yaşı' + ay + r'(\d{1,3})');
    if (yas != null) b.binaYasi = int.tryParse(yas);

    final kat = _bul(k, r'bulunduğu\s*kat' + ay + r'([^\n·|,]+)');
    if (kat != null) {
      final n = RegExp(r'-?\d+').firstMatch(kat);
      if (n != null) {
        b.kat = int.tryParse(n.group(0)!);
        if (kat.contains('kot') || kat.contains('bodrum')) b.kat = -(b.kat!.abs());
      } else if (RegExp(r'zemin|giriş|bahçe|yüksek giriş|villa').hasMatch(kat)) {
        b.kat = 0;
      }
    }
    final top = _bul(k, r'kat\s*sayısı' + ay + r'(\d{1,3})');
    if (top != null) b.toplamKat = int.tryParse(top);

    final asn = _bul(k, r'asansör' + ay + r'(var|yok|evet|hayır)');
    if (asn != null) b.asansor = asn == 'var' || asn == 'evet';
    final otp = _bul(k, r'otopark' + ay + r'([^\n·|,]+)');
    if (otp != null) b.otopark = !(otp.startsWith('yok') || otp.startsWith('hayır'));

    final ada = _bul(k, r'\bada\s*(?:no)?' + ay + r'(\d{1,6})');
    if (ada != null) b.ada = ada;
    final parsel = _bul(k, r'\bparsel\s*(?:no)?' + ay + r'(\d{1,6})');
    if (parsel != null) b.parsel = parsel;

    // İşlem ve tür
    if (RegExp(r'kiralık').hasMatch(k)) {
      b.islem = 'kiralik';
    } else if (RegExp(r'satılık').hasMatch(k)) {
      b.islem = 'satilik';
    }
    // Etiket yoksa yalnızca başlık satırlarına bakılır: ilan metnindeki "arsa payı", "bağımsız salon"
    // gibi ifadeler türü yanlış belirlemesin.
    final tip =
        _bul(k, r'(?:emlak\s*tipi|konut\s*tipi|kategori)' + ay + r'([^\n]+)') ??
        k
            .split('\n')
            .where((x) => x.trim().isNotEmpty)
            .take(3)
            .join(' ')
            .replaceAll(RegExp(r'arsa\s*payı|bağımsız|bağlantı'), '');
    const turler = [
      ('villa', 'villa'),
      ('müstakil', 'mustakil'),
      ('arsa', 'arsa'),
      ('tarla', 'tarla'),
      ('bağ', 'tarla'),
      ('otel', 'otel'),
      ('depo', 'depo'),
      ('fabrika', 'depo'),
      ('dükkan', 'isyeri'),
      ('dükkân', 'isyeri'),
      ('işyeri', 'isyeri'),
      ('iş yeri', 'isyeri'),
      ('ofis', 'isyeri'),
      ('büro', 'isyeri'),
      ('daire', 'daire'),
      ('residence', 'daire'),
      ('rezidans', 'daire'),
    ];
    for (final (a, t) in turler) {
      if (RegExp('(?<![a-zçğıöşü])$a').hasMatch(tip)) {
        b.tur = t;
        break;
      }
    }

    // Konum: "İstanbul / Kadıköy / Caferağa Mh." ya da "İl: … İlçe: … Mahalle: …"
    final kon = RegExp(
      r'([A-ZÇĞİÖŞÜ][a-zçğıöşü]+)\s*/\s*([A-ZÇĞİÖŞÜ][a-zçğıöşü]+(?:\s[A-ZÇĞİÖŞÜ][a-zçğıöşü]+)?)\s*/\s*([^\n/]+?)(?:\s+(?:mah\.?|mh\.?|mahallesi))?\s*(?:\n|$)',
      caseSensitive: true,
    ).firstMatch(ham);
    if (kon != null) {
      b.il = kon.group(1);
      b.ilce = kon.group(2);
      b.mahalle = kon.group(3)!.replaceAll(RegExp(r'\s+(Mah\.?|Mh\.?|Mahallesi)$', caseSensitive: false), '').trim();
    } else {
      String? etiket(String ad, String deger) =>
          RegExp('(?:^|\\n)\\s*$ad\\s*[:\\-]?\\s*$deger', multiLine: true).firstMatch(ham)?.group(1)?.trim();
      final il = etiket('İl', '([A-ZÇĞİÖŞÜ][a-zçğıöşü]+)');
      final ilce = etiket('İlçe', '([A-ZÇĞİÖŞÜ][a-zçğıöşü]+)');
      final mah = etiket('Mahalle', '([^\\n]+?)(?:\\s+(?:Mah\\.?|Mh\\.?|Mahallesi))?\\s*(?:\\n|\$)');
      b.il = il;
      b.ilce = ilce;
      b.mahalle = mah;
    }

    // Başlık: anlamlı ilk satır (fiyat, sitenin adı ya da konum satırı değil).
    for (final satir in ham.split('\n')) {
      final t = satir.trim();
      final kt = kucuk(t);
      if (t.length < 12 || t.length > 90) continue;
      if (RegExp(r'(tl|₺)\s*$').hasMatch(kt) || kt.contains('/') || kt.contains('ilan no')) continue;
      if (RegExp(r'sahibinden|hepsiemlak|emlakjet|zingat').hasMatch(kt) && t.length < 25) continue;
      if (kt.contains(':')) continue;
      final harf = t.replaceAll(RegExp(r'[^A-Za-zÇĞİÖŞÜçğıöşü]'), '');
      b.baslik = harf.isNotEmpty && harf == harf.toUpperCase() ? _buyukBas(t) : t;
      break;
    }
    return b;
  }
}
