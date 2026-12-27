import 'ulke.dart';
import 'l10n.dart';
import 'kfe.dart';
import 'matching.dart' show trNorm;
import 'models.dart';

/// Bir ilanın, aynı bölgedeki kapanmış satışlara göre fiyat konumu.
///
/// Bu bir ekspertiz veya değerleme raporu değildir; portföydeki kapanış
/// kayıtlarına dayanan bir kıyaslamadır.
enum KonumSeviye { dusuk, alt, civar, ust, yuksek }

String seviyeAdi(KonumSeviye s) => switch (s) {
      KonumSeviye.dusuk => L.t('fiyat_konum.piyasanin_belirgin_altinda'),
      KonumSeviye.alt => L.t('fiyat_konum.piyasanin_altinda'),
      KonumSeviye.civar => L.t('fiyat_konum.piyasa_civarinda'),
      KonumSeviye.ust => L.t('fiyat_konum.piyasanin_ustunde'),
      KonumSeviye.yuksek => L.t('fiyat_konum.piyasanin_belirgin_ustunde'),
    };

class FiyatKonum {
  const FiyatKonum({
    this.seviye,
    this.sapma,
    this.ilanBirim,
    this.medyanBirim,
    this.emsalSayisi = 0,
    this.endeksliDuzeltme = false,
    this.bolgeAdi = '',
    this.bolgeBulundu = false,
    this.bolgeYillik,
    this.turkiyeYillik,
    this.neden,
  });

  final KonumSeviye? seviye;

  /// (ilan birim fiyatı / emsal medyanı) - 1. Örn. 0,12 = %12 üstünde.
  final double? sapma;
  final double? ilanBirim;
  final double? medyanBirim;
  final int emsalSayisi;

  /// Emsal tutarları TCMB endeksiyle bugüne taşındı mı.
  final bool endeksliDuzeltme;
  final String bolgeAdi;
  final bool bolgeBulundu;
  final double? bolgeYillik;
  final double? turkiyeYillik;

  /// Seviye hesaplanamadıysa nedeni.
  final String? neden;
}

const double _alanToleransi = 0.5;
const int _endeksliAzamiGun = 1095;
const int _duzeltmesizAzamiGun = 365;
const int _asgariEmsal = 3;

KonumSeviye _seviye(double sapma) {
  if (sapma < -0.15) return KonumSeviye.dusuk;
  if (sapma < -0.05) return KonumSeviye.alt;
  if (sapma <= 0.05) return KonumSeviye.civar;
  if (sapma <= 0.15) return KonumSeviye.ust;
  return KonumSeviye.yuksek;
}

double _medyan(List<double> l) {
  final s = [...l]..sort();
  final n = s.length;
  return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

FiyatKonum hesapla(Mulk m, List<Mulk> havuz, KfeVeri v, {DateTime? simdi}) {
  final bugun = simdi ?? DateTime.now();
  final bolge = v.bolgeSerisi(m.il);
  final seri = bolge ?? v.turkiye;

  final bolgeYillik = seri.degisim(12);
  final turkiyeYillik = v.turkiye.degisim(12);
  FiyatKonum sonuc({
    KonumSeviye? seviye,
    double? sapma,
    double? ilanBirim,
    double? medyan,
    int sayi = 0,
    bool duzeltme = false,
    String? neden,
  }) =>
      FiyatKonum(
        seviye: seviye,
        sapma: sapma,
        ilanBirim: ilanBirim,
        medyanBirim: medyan,
        emsalSayisi: sayi,
        endeksliDuzeltme: duzeltme,
        bolgeAdi: seri.gorunenAd.replaceAll(', ', '–'),
        bolgeBulundu: bolge != null,
        bolgeYillik: bolgeYillik,
        turkiyeYillik: turkiyeYillik,
        neden: neden,
      );

  if (m.m2 <= 0 || m.fiyat <= 0) {
    return sonuc(neden: L.t('fiyat_konum.kiyaslama_icin_metrekare_ve_fiyat'));
  }
  final ilanBirim = m.fiyat / m.m2;

  // TCMB KFE bir konut satış endeksidir: yalnızca satılık dairede kullanılır.
  // İspanya serisi yılda bir nokta içerir; kapanış ayının değeri olmadığından düzeltme yapılmaz.
  final duzeltme = !Ulke.ispanya && anaTur(m.tur) == 'daire' && m.islem == 'satilik';
  final azamiGun = duzeltme ? _endeksliAzamiGun : _duzeltmesizAzamiGun;
  final sonEndeks = seri.son?.deger;

  final adaylar = <({Mulk mulk, double birim})>[];
  for (final e in havuz) {
    if (e.id != null && e.id == m.id) continue;
    if (identical(e, m)) continue;
    if (!e.kapandi || e.tur != m.tur || e.islem != m.islem) continue;
    if (e.m2 <= 0 || e.kapanisFiyat == null || e.kapanisFiyat! <= 0) continue;
    final t = e.kapanisTarih;
    if (t == null) continue;
    if (trNorm(e.il) != trNorm(m.il)) continue;
    if ((e.m2 - m.m2).abs() / m.m2 > _alanToleransi) continue;
    if (bugun.difference(t).inDays > azamiGun) continue;

    var birim = e.kapanisFiyat! / e.m2;
    if (duzeltme) {
      if (sonEndeks == null) continue;
      final o = seri.degerAy(t.year, t.month);
      if (o == null) continue;
      birim *= sonEndeks / o;
    }
    adaylar.add((mulk: e, birim: birim));
  }

  // En az 3 emsal bulunan en dar kapsam: mahalle, yoksa ilçe, yoksa il.
  final mahalle = adaylar
      .where((a) =>
          m.ilce.trim().isNotEmpty &&
          m.mahalle.trim().isNotEmpty &&
          trNorm(a.mulk.ilce) == trNorm(m.ilce) &&
          trNorm(a.mulk.mahalle) == trNorm(m.mahalle))
      .toList();
  final ilce = adaylar
      .where((a) =>
          m.ilce.trim().isNotEmpty && trNorm(a.mulk.ilce) == trNorm(m.ilce))
      .toList();
  final secilen = mahalle.length >= _asgariEmsal
      ? mahalle
      : (ilce.length >= _asgariEmsal ? ilce : adaylar);

  if (secilen.length < _asgariEmsal) {
    return sonuc(
      ilanBirim: ilanBirim,
      sayi: secilen.length,
      duzeltme: duzeltme,
      neden: L.t('fiyat_konum.en_az_n_emsal', {'min': _asgariEmsal, 'n': secilen.length}),
    );
  }

  final medyan = _medyan([for (final a in secilen) a.birim]);
  final sapma = ilanBirim / medyan - 1;
  return sonuc(
    seviye: _seviye(sapma),
    sapma: sapma,
    ilanBirim: ilanBirim,
    medyan: medyan,
    sayi: secilen.length,
    duzeltme: duzeltme,
  );
}
