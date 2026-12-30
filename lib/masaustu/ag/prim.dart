/// Danışman primi. Ofis hizmet bedelini alıcıdan ve satıcıdan ayrı ayrı alır; her danışman kendi
/// hizmet verdiği tarafın bedelinden, yöneticiyle anlaştığı oranda prim alır. Yönetici isterse oranı
/// bedel yerine doğrudan satış fiyatından (bindelik) verir. Kalan ofisindir.
class PrimOrani {
  const PrimOrani(this.oran, {this.binde = false});
  final double oran;

  /// true: satış fiyatının bindesi, false: hizmet bedelinin yüzdesi.
  final bool binde;
}

/// Bir kapanışın prim kaydı. Kiralamada alıcı kiracı, satıcı mal sahibidir.
class Prim {
  const Prim({
    required this.alici,
    required this.satici,
    required this.aliciBedel,
    required this.saticiBedel,
    this.aliciOran = const PrimOrani(0),
    this.saticiOran = const PrimOrani(0),
  });

  /// Danışmanların kullanıcı adları; boşsa o tarafa ofis bakmıştır, prim yoktur.
  final String alici, satici;

  /// Hizmet bedeli: satışta fiyatın yüzdesi, kiralamada kaç aylık kira.
  final double aliciBedel, saticiBedel;
  final PrimOrani aliciOran, saticiOran;

  /// Bindelik satış fiyatından bir kez alınır: iki tarafa da aynı danışman baktıysa iki kez yazılmaz.
  bool get tekBindelik => alici.isNotEmpty && alici == satici && aliciOran.binde && saticiOran.binde;

  /// [tutar]: anlaşılan toplam hizmet bedeli. Sonradan indirim yapıldıysa bedelden alınan primler de
  /// aynı oranda değişir. Verilmezse iki tarafın bedelinin toplamıdır.
  PrimSonuc hesapla(double fiyat, {required bool kira, double? tutar}) {
    double bedel(double b) => kira ? fiyat * b : fiyat * b / 100;
    final a = bedel(aliciBedel), s = bedel(saticiBedel);
    final toplam = a + s;
    final son = tutar ?? toplam;
    final kat = toplam > 0 ? son / toplam : 0.0;
    double prim(String kim, double b, PrimOrani o) =>
        kim.isEmpty ? 0 : (o.binde ? fiyat * o.oran / 1000 : b * kat * o.oran / 100);
    var ap = prim(alici, a, aliciOran), sp = prim(satici, s, saticiOran);
    if (tekBindelik) {
      ap = ap > sp ? ap : sp;
      sp = 0;
    }
    return PrimSonuc(aliciBedel: a * kat, saticiBedel: s * kat, aliciPrim: ap, saticiPrim: sp, toplam: son);
  }

  Map<String, Object?> satir(int mulk) => {
    'id': mulk,
    'alici': alici,
    'satici': satici,
    'alici_bedel': aliciBedel,
    'satici_bedel': saticiBedel,
    'alici_oran': aliciOran.oran,
    'satici_oran': saticiOran.oran,
    'alici_binde': aliciOran.binde ? 1 : 0,
    'satici_binde': saticiOran.binde ? 1 : 0,
  };

  factory Prim.satirdan(Map<String, Object?> r) {
    double n(String k) => (r[k] as num?)?.toDouble() ?? 0;
    return Prim(
      alici: (r['alici'] as String?) ?? '',
      satici: (r['satici'] as String?) ?? '',
      aliciBedel: n('alici_bedel'),
      saticiBedel: n('satici_bedel'),
      aliciOran: PrimOrani(n('alici_oran'), binde: r['alici_binde'] == 1),
      saticiOran: PrimOrani(n('satici_oran'), binde: r['satici_binde'] == 1),
    );
  }

  /// Komisyon yetkisi olmayan danışmana giden kayıt: kendi primi durur, öteki danışmanın oranı gitmez.
  /// Kendisiyle ilgisi olmayan kayıt hiç gitmez (null).
  static Map<String, Object?>? suz(Map<String, Object?> r, String kullanici) {
    if (r['alici'] != kullanici && r['satici'] != kullanici) return null;
    return {
      ...r,
      if (r['alici'] != kullanici) ...{'alici_oran': 0.0, 'alici_binde': 0},
      if (r['satici'] != kullanici) ...{'satici_oran': 0.0, 'satici_binde': 0},
    };
  }
}

class PrimSonuc {
  const PrimSonuc({
    required this.aliciBedel,
    required this.saticiBedel,
    required this.aliciPrim,
    required this.saticiPrim,
    required this.toplam,
  });
  final double aliciBedel, saticiBedel, aliciPrim, saticiPrim, toplam;
  double get ofis => toplam - aliciPrim - saticiPrim;
}
