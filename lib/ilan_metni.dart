import 'ulke.dart';
import 'doviz.dart';
import 'l10n.dart';
import 'models.dart';

/// Bir mülkten WhatsApp/SMS'e yapıştırılmaya hazır ilan metni üretir.
///
/// Bilerek dışarıda bırakılanlar: dahili notlar (mülk sahibiyle ilgili özel
/// bilgi içerebilir) ve ada/parsel (müşteriyle paylaşılmaz).
class IlanMetni {
  static String get imzaMetni => L.t('ilan_metni.compass_pro_ile_hazirlandi');


  /// 5250000 -> "5.250.000 ₺"
  static String tlMetin(num v) {
    final s = v.round().abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return '${v < 0 ? '-' : ''}$b ${Para.simge}';
  }

  static String _kat(Mulk m) {
    final ad = m.kat < 0
        ? L.t('ilan_metni.bodrum_kat')
        : m.kat == 0
            ? L.t('ilan_metni.zemin_kat')
            : L.t('ilan_metni.kat_n', {'n': m.kat});
    return m.toplamKat == null ? ad : L.t('ilan_metni.kat_toplam', {'kat': ad, 'n': m.toplamKat});
  }

  static String olustur(
    Mulk m, {
    required String danisman,
    required String ofis,
    required String telefon,
    required bool imza,
    String yetkiNo = '',
  }) {
    final kiralik = m.islem == 'kiralik';
    final satirlar = <String>[];

    var baslik = m.baslik.trim();
    if (baslik.isEmpty) {
      baslik = L.t('ilan_metni.baslik_varsayilan', {'islem': L.t(kiralik ? 'ortak.kiralik' : 'ortak.satilik'), 'tur': mulkTurleri[m.tur] ?? m.tur});
      if (m.ilce.isNotEmpty) baslik += ' · ${m.ilce}';
    }
    satirlar.add('🏠 $baslik');

    if (m.konum.isNotEmpty) satirlar.add('📍 ${m.konum}');
    satirlar.add('💰 ${tlMetin(m.fiyat)}${kiralik ? L.t('ortak.her_ay') : ''}');
    final doviz = Doviz.karsilik(m.fiyat);
    if (doviz != null) {
      satirlar.add('💱 $doviz');
      if (Doviz.vatandaslikEsiginde(m)) satirlar.add('🛂 ${L.t('doviz.vatandaslik')}');
    }

    final olcu = <String>['${m.m2.toStringAsFixed(0)} m²'];
    if (m.yapili && m.oda > 0) olcu.add(L.t('models.n_oda', {'n': m.oda}));
    if (m.yapili) olcu.add(_kat(m));
    satirlar.add('📐 ${olcu.join(' · ')}');

    if (m.yapili) {
      final bina = <String>[
        m.binaYasi == 0 ? L.t('ilan_metni.sifir_bina') : L.t('ilan_metni.bina_yasi_n', {'n': m.binaYasi}),
        if (m.asansor) L.t('ilan_metni.asansor'),
        if (m.otopark) L.t('ilan_metni.otopark'),
      ];
      satirlar.add('🏢 ${bina.join(' · ')}');
    }

    final iletisim =
        [danisman, ofis, telefon].where((e) => e.trim().isNotEmpty).join(' · ');
    final alt = <String>[
      if (iletisim.isNotEmpty) '📞 $iletisim',
      if (yetkiNo.trim().isNotEmpty) '📄 ${L.t('belge.yetki_no_n', {'no': yetkiNo.trim()})}',
      if (imza) imzaMetni,
    ];
    if (alt.isNotEmpty) {
      satirlar.add('');
      satirlar.addAll(alt);
    }
    return satirlar.join('\n');
  }
}
