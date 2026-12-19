import 'models.dart';

/// Bir mülkten WhatsApp/SMS'e yapıştırılmaya hazır ilan metni üretir.
///
/// Bilerek dışarıda bırakılanlar: dahili notlar (mülk sahibiyle ilgili özel
/// bilgi içerebilir) ve ada/parsel (müşteriyle paylaşılmaz).
class IlanMetni {
  static const imzaMetni = 'Emlak Asistan ile hazırlandı';

  static const _turAd = {'daire': 'daire', 'arsa': 'arsa', 'isyeri': 'işyeri'};

  /// 5250000 -> "5.250.000 ₺"
  static String tlMetin(num v) {
    final s = v.round().abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return '${v < 0 ? '-' : ''}$b ₺';
  }

  static String _kat(Mulk m) {
    final ad = m.kat < 0
        ? 'Bodrum kat'
        : m.kat == 0
            ? 'Zemin kat'
            : '${m.kat}. kat';
    return m.toplamKat == null ? ad : '$ad (${m.toplamKat} katlı)';
  }

  static String olustur(
    Mulk m, {
    required String danisman,
    required String ofis,
    required String telefon,
    required bool imza,
  }) {
    final kiralik = m.islem == 'kiralik';
    final satirlar = <String>[];

    var baslik = m.baslik.trim();
    if (baslik.isEmpty) {
      baslik = '${kiralik ? 'Kiralık' : 'Satılık'} ${_turAd[m.tur] ?? m.tur}';
      if (m.ilce.isNotEmpty) baslik += ' · ${m.ilce}';
    }
    satirlar.add('🏠 $baslik');

    if (m.konum.isNotEmpty) satirlar.add('📍 ${m.konum}');
    satirlar.add('💰 ${tlMetin(m.fiyat)}${kiralik ? ' / ay' : ''}');

    final olcu = <String>['${m.m2.toStringAsFixed(0)} m²'];
    if (m.tur == 'daire' && m.oda > 0) olcu.add('${m.oda} oda');
    if (m.tur != 'arsa') olcu.add(_kat(m));
    satirlar.add('📐 ${olcu.join(' · ')}');

    if (m.tur != 'arsa') {
      final bina = <String>[
        m.binaYasi == 0 ? 'Sıfır bina' : 'Bina yaşı ${m.binaYasi}',
        if (m.asansor) 'Asansör',
        if (m.otopark) 'Otopark',
      ];
      satirlar.add('🏢 ${bina.join(' · ')}');
    }

    final iletisim =
        [danisman, ofis, telefon].where((e) => e.trim().isNotEmpty).join(' · ');
    final alt = <String>[
      if (iletisim.isNotEmpty) '📞 $iletisim',
      if (imza) imzaMetni,
    ];
    if (alt.isNotEmpty) {
      satirlar.add('');
      satirlar.addAll(alt);
    }
    return satirlar.join('\n');
  }
}
