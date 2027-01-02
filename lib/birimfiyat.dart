import 'l10n.dart';
import 'dart:convert';

import 'matching.dart' show trNorm;
import 'models.dart';

/// TCMB EVDS il bazında birim fiyat/kira serileri.
/// - bie_birimfiyat: konut birim fiyatı (TL/m², üç aylık)
/// - bie_bk: konut birim kirası (TL/m²/ay, üç aylık)
/// - bie_dbfy: dükkan birim fiyatı (TL/m², yıllık)
/// - bie_obfy: ofis birim fiyatı (TL/m², yıllık; yalnızca bazı iller)
class BirimSeri {
  BirimSeri(this.kod, this.ad, this.veri);
  final String kod;
  final String ad;

  /// (dönem, değer): "2026-Q3" veya "2025".
  final List<(String, double)> veri;

  (String, double)? get son => veri.isEmpty ? null : veri.last;

  /// "İstanbul Konut Birim Fiyatları" -> "İstanbul".
  String get ilAdi => ad.split(RegExp(r' (Konut|Dükkan|Ofis) ')).first;
}

class BirimFiyatVeri {
  BirimFiyatVeri(this.cekilme, this.gruplar);
  final String cekilme;
  final Map<String, List<BirimSeri>> gruplar;

  static BirimFiyatVeri coz(String metin) {
    final dynamic j = jsonDecode(metin);
    if (j is! Map || j['gruplar'] is! Map) {
      throw FormatException(L.t('birimfiyat.birim_fiyat_verisi_beklenen_bicimd'));
    }
    final gruplar = <String, List<BirimSeri>>{};
    (j['gruplar'] as Map).forEach((g, l) {
      gruplar[g as String] = [
        for (final s in l as List)
          BirimSeri(s['kod'] as String, s['ad'] as String, [
            for (final p in s['veri'] as List) ('${p[0]}', (p[1] as num).toDouble())
          ]),
      ];
    });
    return BirimFiyatVeri((j['cekilme'] ?? '') as String, gruplar);
  }

  /// İl adına göre seri (büyük/küçük harf duyarsız); bulunamazsa null.
  BirimSeri? seri(String grup, String il) {
    final a = trNorm(il);
    for (final s in gruplar[grup] ?? const <BirimSeri>[]) {
      if (trNorm(s.ilAdi) == a) return s;
    }
    return null;
  }

  List<String> get iller => [
        for (final s in gruplar['bie_birimfiyat'] ?? const <BirimSeri>[])
          if (s.ilAdi != 'Türkiye') s.ilAdi
      ]..sort((a, b) => trNorm(a).compareTo(trNorm(b)));
}

/// Devlet verisine dayalı yaklaşık değer. Ekspertiz değildir.
class DevletTahmini {
  const DevletTahmini({
    this.birim,
    this.birimDusuk,
    this.birimYuksek,
    this.toplam,
    this.toplamDusuk,
    this.toplamYuksek,
    this.donem = '',
    this.kaynak = '',
    this.ilAdi = '',
    this.turkiyeOrtalamasi = false,
    this.neden,
  });
  final double? birim, birimDusuk, birimYuksek;
  final double? toplam, toplamDusuk, toplamYuksek;
  final String donem;
  final String kaynak;
  final String ilAdi;

  /// İl serisinde veri yoksa Türkiye ortalaması kullanıldı.
  final bool turkiyeOrtalamasi;
  final String? neden;
  bool get tamam => birim != null;
}

/// İl ortalaması tek bir ilçeyi/mahalleyi bilmez; bu yüzden aralık geniş tutulur.
/// Oran bir varsayımdır, ölçülmüş bir hata payı değildir.
const double belirsizlik = 0.20;

DevletTahmini devletTahmini(BirimFiyatVeri v, {required String il, required String tur, required String islem, required double m2}) {
  final asilTur = tur;
  tur = anaTur(tur); // Villa, otel gibi türler en yakın veri grubuna bağlanır.
  if (tur == 'arsa') {
    return DevletTahmini(
        neden: L.t('birimfiyat.arsa_icin_tcmb_nin_yayimladigi'));
  }
  String grup;
  String etiket;
  if (tur == 'daire' && islem == 'satilik') {
    grup = 'bie_birimfiyat';
    etiket = L.t('birimfiyat.tcmb_konut_birim_fiyati_il');
  } else if (tur == 'daire') {
    grup = 'bie_bk';
    etiket = L.t('birimfiyat.tcmb_konut_birim_kirasi_aylik');
  } else if (tur == 'isyeri' && islem == 'satilik') {
    grup = 'bie_dbfy';
    etiket = L.t('birimfiyat.tcmb_dukkan_birim_fiyati_il');
  } else {
    return DevletTahmini(neden: L.t('birimfiyat.kiralik_isyeri_icin_tcmb_serisi'));
  }
  var s = v.seri(grup, il);
  var turkiye = false;
  if (s == null || s.son == null) {
    s = v.seri(grup, 'Türkiye');
    turkiye = true;
  }
  if (s == null || s.son == null) {
    return DevletTahmini(neden: L.t('birimfiyat.bu_tur_icin_veri_bulunamadi'));
  }
  final b = s.son!.$2;
  final alan = m2 > 0 ? m2 : null;
  return DevletTahmini(
    birim: b,
    birimDusuk: b * (1 - belirsizlik),
    birimYuksek: b * (1 + belirsizlik),
    toplam: alan == null ? null : b * alan,
    toplamDusuk: alan == null ? null : b * (1 - belirsizlik) * alan,
    toplamYuksek: alan == null ? null : b * (1 + belirsizlik) * alan,
    donem: s.son!.$1,
    kaynak: asilTur == tur
        ? etiket
        : L.t('birimfiyat.yaklasik_tur', {'etiket': etiket, 'tur': mulkTurleri[asilTur] ?? asilTur}),
    ilAdi: turkiye ? L.t('birimfiyat.turkiye') : s.ilAdi,
    turkiyeOrtalamasi: turkiye,
  );
}

/// Emsalin eski fiyatını bugüne taşıyan çarpan: ilin TCMB serisinde son dönem / emsalin dönemi. Son yayımlanan
/// dönemden sonrası tahmin edilmez. Uygun seri yoksa (arsa, işyeri) null.
double Function(int gun)? bugunePayi(BirimFiyatVeri v, {required String il, required String tur, required String islem, DateTime? simdi}) {
  if (anaTur(tur) != 'daire') return null;
  final grup = islem == 'satilik' ? 'bie_birimfiyat' : 'bie_bk';
  var s = v.seri(grup, il);
  if (s == null || s.veri.length < 9) s = v.seri(grup, 'Türkiye');
  final son = s?.son;
  if (s == null || son == null || son.$2 <= 0) return null;
  final veri = {for (final x in s.veri) x.$1: x.$2};
  final bugun = simdi ?? DateTime.now();
  return (gun) {
    final t = bugun.subtract(Duration(days: gun));
    final d = '${t.year}-Q${(t.month + 2) ~/ 3}';
    final o = veri[d];
    if (o == null || o <= 0 || d.compareTo(son.$1) >= 0) return 1;
    return son.$2 / o;
  };
}
