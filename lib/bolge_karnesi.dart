import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'app_state.dart';
import 'arazi_uc.dart';
import 'cevre_analizi.dart';
import 'ilan_metni.dart';
import 'kat_bolgesi.dart';
import 'l10n.dart';
import 'masaustu_kaydet.dart';
import 'screens/paywall.dart';
import 'theme.dart';
import 'widgets.dart';
import 'yer_bilgisi.dart';

const _denizRengi = Color(0xFF0E86B8);
const _altin = Color(0xFFE9B94E);
const _lacivert = Color(0xFF0B1F3A);

/// Kendi harita verimizin adı; çevrilmez.
const rainaCore = 'Raina Core AI';

class _RainaCore extends StatelessWidget {
  const _RainaCore();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: _lacivert, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, textDirection: TextDirection.ltr, children: [
          Image.asset('assets/logo/raina_core.png', height: 44),
          const SizedBox(width: 12),
          const Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Powered by', style: TextStyle(color: Color(0xFF9DB0CC), fontSize: 10.5, letterSpacing: 0.6)),
                Text(rainaCore,
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
              ]),
            ),
          ),
        ]),
      );
}

/// Haritadaki bir okul.
class KarneOkulu {
  const KarneOkulu(this.ad, this.tur, this.uzak);

  /// Haritada adı yoksa boş.
  final String ad;

  /// 'okul', 'anaokulu' ya da 'universite'.
  final String tur;
  final double uzak;
}

/// Haritada dokunulan noktanın çevresi: 1 km içindeki yerler, okullar ve denize uzaklık (OpenStreetMap).
class BolgeKarnesi {
  const BolgeKarnesi(this.ogeler, this.okullar, this.deniz, [this.bilgi = const YerBilgisi()]);
  final Map<String, CevreOgesi> ogeler;
  final List<KarneOkulu> okullar;

  /// Mahalle, arazi ve dikkat edilecekler; ulaşılamazsa boş.
  final YerBilgisi bilgi;

  /// En yakın kıyı (m, kuş uçuşu); [denizSiniri] içinde kıyı yoksa null.
  final double? deniz;

  static const denizSiniri = 10000;

  /// Yalnızca karnede gösterilenler; mülk sayfasındaki çevre analizine girmez.
  static const ekKategoriler = ['park', 'plaj', 'yeme', 'banka'];

  @visibleForTesting
  static String? ekKategori(Map t) {
    final amenity = t['amenity'], leisure = t['leisure'];
    if (leisure == 'park' || leisure == 'playground') return 'park';
    if (t['natural'] == 'beach' || leisure == 'beach_resort') return 'plaj';
    if (const ['cafe', 'restaurant', 'fast_food'].contains(amenity)) return 'yeme';
    if (amenity == 'bank' || amenity == 'atm') return 'banka';
    return null;
  }

  static final _onbellek = <String, BolgeKarnesi>{};
  static String _anahtar(double e, double b) => '${e.toStringAsFixed(4)},${b.toStringAsFixed(4)}';
  static BolgeKarnesi? kayitli(double e, double b) => _onbellek[_anahtar(e, b)];

  @visibleForTesting
  static void kaydet(double e, double b, BolgeKarnesi k) => _onbellek[_anahtar(e, b)] = k;

  /// Çevre analizi sorgusuna karnenin ek yerlerini ve yakındaki kıyı çizgisini ekler; kıyı yalnızca gereken dikdörtgen kadar iner.
  @visibleForTesting
  static String sorgu(double e, double b) {
    const de = denizSiniri / 111000;
    final db = de / math.cos(e * math.pi / 180);
    String s(double v) => v.toStringAsFixed(5);
    final a = 'around:${CevreAnalizi.yaricap},$e,$b';
    return '${CevreAnalizi.sorgu(e, b)}'
        '(nwr["leisure"~"^(park|playground|beach_resort)\$"]($a);'
        'nwr["natural"="beach"]($a);'
        'nwr["amenity"~"^(cafe|restaurant|fast_food|bank|atm)\$"]($a);'
        ');out center;'
        'way["natural"="coastline"](around:$denizSiniri,$e,$b);'
        'out geom(${s(e - de)},${s(b - db)},${s(e + de)},${s(b + db)});';
  }

  @visibleForTesting
  static BolgeKarnesi coz(String metin, double e, double b) {
    final ogeler = CevreAnalizi.coz(metin, e, b);
    final ek = <String, List<double>>{for (final k in ekKategoriler) k: []};
    final okullar = <KarneOkulu>[];
    double? deniz;
    for (final x in ((jsonDecode(metin) as Map)['elements'] as List? ?? const [])) {
      if (x is! Map) continue;
      final t = (x['tags'] as Map?) ?? const {};
      if (t['natural'] == 'coastline') {
        final d = _kiyiUzakligi(x['geometry'], e, b);
        if (d != null && (deniz == null || d < deniz)) deniz = d;
        continue;
      }
      final lat = (x['lat'] ?? (x['center'] as Map?)?['lat']) as num?;
      final lon = (x['lon'] ?? (x['center'] as Map?)?['lon']) as num?;
      if (lat == null || lon == null) continue;
      final uzak = CevreAnalizi.mesafe(e, b, lat.toDouble(), lon.toDouble());
      ek[ekKategori(t)]?.add(uzak);
      if (CevreAnalizi.kategori(t) == 'okul') {
        okullar.add(KarneOkulu(
          '${t['name'] ?? ''}'.trim(),
          switch (t['amenity']) {
            'kindergarten' => 'anaokulu',
            'university' || 'college' => 'universite',
            _ => 'okul',
          },
          uzak,
        ));
      }
    }
    okullar.sort((a, c) => a.uzak.compareTo(c.uzak));
    // Aynı okul haritada hem nokta hem bina olarak durabilir; adı aynı olan bir kez sayılır.
    final gorulen = <String>{};
    okullar.removeWhere((o) => o.ad.isNotEmpty && !gorulen.add(o.ad.toLowerCase()));
    ogeler['okul'] = CevreOgesi(okullar.length, okullar.isEmpty ? null : okullar.first.uzak);
    for (final x in ek.entries) {
      ogeler[x.key] = CevreOgesi(x.value.length, x.value.isEmpty ? null : x.value.reduce(math.min));
    }
    return BolgeKarnesi(ogeler, okullar, deniz != null && deniz <= denizSiniri ? deniz : null);
  }

  /// Noktanın kıyı çizgisinin parçalarına en kısa uzaklığı.
  static double? _kiyiUzakligi(Object? geometri, double e, double b) {
    if (geometri is! List) return null;
    final kx = 111320 * math.cos(e * math.pi / 180);
    const ky = 110574.0;
    (double, double)? onceki;
    double? en;
    for (final g in geometri) {
      // Dikdörtgenin dışında kalan noktalar null gelir; çizgi orada kesilir.
      if (g is! Map || g['lat'] is! num || g['lon'] is! num) {
        onceki = null;
        continue;
      }
      final p = (((g['lon'] as num) - b) * kx, ((g['lat'] as num) - e) * ky);
      final o = onceki ?? p;
      final dx = p.$1 - o.$1, dy = p.$2 - o.$2;
      final boy2 = dx * dx + dy * dy;
      final t = boy2 == 0 ? 0.0 : (-(o.$1 * dx + o.$2 * dy) / boy2).clamp(0.0, 1.0);
      final x = o.$1 + t * dx, y = o.$2 + t * dy;
      final d = math.sqrt(x * x + y * y);
      if (en == null || d < en) en = d;
      onceki = p;
    }
    return en;
  }

  /// Karneyi getirir; ulaşılamazsa null. Aynı nokta uygulama açıkken bir kez sorulur.
  static Future<BolgeKarnesi?> getir(double e, double b, {@visibleForTesting List<String>? sunucular}) async {
    final eski = kayitli(e, b);
    if (eski != null) return eski;
    final bilgi = sunucular == null ? YerBilgisi.getir(e, b) : Future.value(const YerBilgisi());
    final k = await CevreAnalizi.getir(e, b, sorgu(e, b), (t) => coz(t, e, b), sunucular: sunucular);
    if (k == null) return null;
    final tam = BolgeKarnesi(k.ogeler, k.okullar, k.deniz, await bilgi);
    kaydet(e, b, tam);
    return tam;
  }

  /// Karnedeki satırlar: anahtar, ad, sayı (denizde yok), en yakın uzaklık.
  List<(String, String, int?, double?)> get satirlar => [
        for (final k in CevreAnalizi.kategoriler) (k, CevreAnalizi.ad(k), ogeler[k]!.sayi, ogeler[k]!.enYakin),
        for (final k in ekKategoriler)
          // Denizi olmayan yerde "0 plaj" yazılmaz.
          if (ogeler[k] case final o? when k != 'plaj' || deniz != null || o.sayi > 0)
            (k, L.t('karne.$k'), o.sayi, o.enYakin),
        if (deniz != null) ('deniz', L.t('karne.deniz'), null, deniz),
      ];

  /// Denizi 10 km'den uzak yerde manzara satırı çıkmaz.
  String? get manzara => deniz == null ? null : bilgi.manzara;
  String? get manzara5 => deniz == null ? null : bilgi.manzara5;

  String yerAdi(String yer) => bilgi.mahalle == null || yer.contains(bilgi.mahalle!) ? yer : '${bilgi.mahalle}, $yer';

  /// Müşteriye giden görselin kutuları: önce deniz; bulunamayanlar yazılmaz.
  List<(String, String, int?, double?)> get dolular => [
        ...satirlar.where((s) => s.$1 == 'deniz'),
        ...satirlar.where((s) => s.$1 != 'deniz' && s.$4 != null),
      ];
}

const _ekRenkler = {
  'park': Color(0xFF4D7C0F),
  'plaj': Color(0xFFD97706),
  'yeme': Color(0xFFBE4B2A),
  'banka': Color(0xFF475569),
};
const _ekSimgeler = {
  'park': Icons.park_rounded,
  'plaj': Icons.beach_access_rounded,
  'yeme': Icons.local_cafe_rounded,
  'banka': Icons.account_balance_rounded,
};
Color _renk(String k) => cevreRenkleri[k] ?? _ekRenkler[k] ?? _denizRengi;
IconData _simge(String k) => cevreSimgeleri[k] ?? _ekSimgeler[k] ?? Icons.waves_rounded;

/// Haritanın altındaki karne kartı. Nokta değişince kısa bir bekleyişten sonra kendisi yüklenir.
class KarneKarti extends StatefulWidget {
  const KarneKarti({super.key, required this.enlem, required this.boylam, required this.yer, required this.ucBoyut});
  final double enlem, boylam;

  /// "Bodrum, Muğla"
  final String yer;

  /// 3D arazi yalnızca arsa bakılırken gösterilir.
  final bool ucBoyut;

  @override
  State<KarneKarti> createState() => _KarneKartiState();
}

class _KarneKartiState extends State<KarneKarti> {
  Timer? _bekle;
  BolgeKarnesi? _karne;
  bool _hata = false;

  @override
  void initState() {
    super.initState();
    _hazirla();
  }

  @override
  void didUpdateWidget(KarneKarti eski) {
    super.didUpdateWidget(eski);
    if (eski.enlem != widget.enlem || eski.boylam != widget.boylam) _hazirla();
  }

  @override
  void dispose() {
    _bekle?.cancel();
    super.dispose();
  }

  void _hazirla() {
    _bekle?.cancel();
    _hata = false;
    _karne = BolgeKarnesi.kayitli(widget.enlem, widget.boylam);
    // Peş peşe dokunuşlarda yalnızca son nokta sorulur.
    if (_karne == null) _bekle = Timer(const Duration(milliseconds: 900), _yukle);
  }

  Future<void> _yukle() async {
    final e = widget.enlem, b = widget.boylam;
    if (_hata) setState(() => _hata = false);
    final k = await BolgeKarnesi.getir(e, b);
    if (!mounted || e != widget.enlem || b != widget.boylam) return;
    setState(() {
      _karne = k;
      _hata = k == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = _karne;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(L.t('karne.baslik'), style: Yazi.baslik.copyWith(fontSize: 18))),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: _altin.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
              child: Text(L.t('karne.cevre'),
                  style: TextStyle(color: Renk.altinYazi, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 10),
          if (_hata) ...[
            Text(L.t('cevre.hata'), style: TextStyle(color: Renk.kirmizi, fontSize: 13)),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(onPressed: _yukle, child: Text(L.t('cevre.yenile'))),
            ),
          ] else if (k == null)
            Row(children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
              Expanded(child: Text(L.t('karne.yukleniyor'), style: TextStyle(color: Renk.soluk, fontSize: 13))),
            ])
          else ...[
            if (k.bilgi.mahalle != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(k.yerAdi(widget.yer), style: TextStyle(color: Renk.soluk, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            if (widget.ucBoyut && k.bilgi.rakim != null)
              AraziOnizleme(
                  enlem: widget.enlem, boylam: widget.boylam, yer: k.yerAdi(widget.yer), manzaraVar: k.manzara != null),
            _Kutular(k),
            const SizedBox(height: 8),
            _Arazi(k),
            _Dikkat(k, enCok: 3),
            const SizedBox(height: 2),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => KarneEkrani(karne: k, yer: widget.yer))),
                  child: Text(L.t('karne.tamami'), textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _GonderDugmesi(karne: k, yer: widget.yer)),
            ]),
            const SizedBox(height: 10),
            const _RainaCore(),
          ],
        ]),
      ),
    );
  }
}

class _Kutular extends StatelessWidget {
  const _Kutular(this.k);
  final BolgeKarnesi k;

  @override
  Widget build(BuildContext context) {
    final l = k.satirlar;
    // Uzun yazı küçülünce kutuların boyu değişmesin.
    Widget satir(double boy, String t, TextStyle stil) => SizedBox(
          height: MediaQuery.textScalerOf(context).scale(boy),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(t, style: stil)),
        );
    Widget kutu((String, String, int?, double?) s) {
      final uzak = s.$4 == null ? '–' : CevreAnalizi.mesafeMetni(s.$4!);
      return Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: Renk.zemin,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Renk.cizgi),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(_simge(s.$1), size: 18, color: _renk(s.$1)),
          const SizedBox(height: 4),
          satir(17, s.$2, TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Renk.soluk)),
          satir(25, s.$3 == null ? uzak : '${s.$3}',
              TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Renk.lacivert)),
          satir(16, s.$3 == null ? L.t('karne.en_yakin_kiyi') : (s.$4 == null ? '–' : L.t('cevre.en_yakin', {'m': uzak})),
              TextStyle(fontSize: 11, color: Renk.soluk)),
        ]),
      );
    }

    return Column(children: [
      for (var i = 0; i < l.length; i += 3) ...[
        if (i > 0) const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Son satırda eksik kalan kutuların yeri diğerlerine paylaşılır.
          for (var j = i; j < math.min(i + 3, l.length); j++) ...[
            if (j > i) const SizedBox(width: 8),
            Expanded(child: kutu(l[j])),
          ],
        ]),
      ],
    ]);
  }
}

/// Rakım, eğim ve deniz manzarası ihtimali.
class _Arazi extends StatefulWidget {
  const _Arazi(this.k);
  final BolgeKarnesi k;

  @override
  State<_Arazi> createState() => _AraziState();
}

class _AraziState extends State<_Arazi> {
  /// Alçak görünen yerde 5. kat satırını kullanıcı açar.
  bool _acik = false;

  @override
  void didUpdateWidget(_Arazi eski) {
    super.didUpdateWidget(eski);
    if (eski.k != widget.k) _acik = false;
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k, b = k.bilgi;
    if (b.rakim == null) return const SizedBox();
    final besinci = b.kat == KatDurumu.yuksek || (_acik && b.kat != KatDurumu.sinirli);
    Widget satir(IconData? simge, String ad, String deger, {Color? renk}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            if (simge == null) const SizedBox(width: 18) else Icon(simge, size: 18, color: renk ?? const Color(0xFF7A6A4F)),
            const SizedBox(width: 10),
            Expanded(child: Text(ad, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
            const SizedBox(width: 10),
            Text(deger, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: renk ?? Renk.lacivert)),
          ]),
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
          color: Renk.zemin, borderRadius: BorderRadius.circular(14), border: Border.all(color: Renk.cizgi)),
      child: Column(children: [
        satir(Icons.terrain_rounded, L.t('karne.rakim'), L.t('cevre.metre', {'n': b.rakim!})),
        satir(Icons.trending_up_rounded, L.t('karne.egim'), L.numara('%${b.egim}')),
        if (k.manzara != null) satir(Icons.waves_rounded, L.t('karne.manzara'), '', renk: _denizRengi),
        for (final (kat, m) in [(2, k.manzara), if (besinci) (5, k.manzara5)])
          if (m != null)
            satir(null, L.t('uc.kat', {'n': KatBolgesi.metre(kat)}), L.t('karne.manzara_$m'),
                renk: m == 'yok' ? Renk.soluk : _denizRengi),
        if (k.manzara != null) ...[
          if (!besinci && b.kat == KatDurumu.belirsiz && k.manzara5 != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('daha-kat'),
                style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4), foregroundColor: _denizRengi, minimumSize: const Size(0, 36)),
                onPressed: () => setState(() => _acik = true),
                icon: const Icon(Icons.expand_more_rounded, size: 18),
                label: Text(L.t('karne.daha_kat'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(L.t('karne.kat_notu'), style: TextStyle(color: Renk.soluk, fontSize: 11.5, height: 1.3)),
            ),
          ),
        ],
      ]),
    );
  }
}

const _dikkatSimgeleri = {
  'anayol': Icons.add_road_rounded,
  'demiryolu': Icons.train_rounded,
  'sanayi': Icons.factory_rounded,
  'ocak': Icons.construction_rounded,
  'copluk': Icons.delete_rounded,
  'mezarlik': Icons.park_outlined,
  'koruma': Icons.shield_rounded,
};

/// Emlakçının önceden bilmesi gerekenler; müşteriye giden görselde yer almaz.
class _Dikkat extends StatelessWidget {
  const _Dikkat(this.k, {this.enCok = 99});
  final BolgeKarnesi k;
  final int enCok;

  @override
  Widget build(BuildContext context) {
    final l = k.bilgi.dikkat;
    if (l.isEmpty) return const SizedBox();
    const renk = Color(0xFFB45309);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.warning_amber_rounded, size: 18, color: renk),
          const SizedBox(width: 8),
          Expanded(
              child: Text(L.t('karne.dikkat'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        ]),
        const SizedBox(height: 4),
        for (final (tur, uzak) in l.take(enCok))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(_dikkatSimgeleri[tur], size: 16, color: Renk.soluk),
              const SizedBox(width: 10),
              Expanded(child: Text(L.t('karne.d_$tur'), style: const TextStyle(fontSize: 13))),
              const SizedBox(width: 10),
              Text(uzak == 0 ? L.t('karne.icinde') : CevreAnalizi.mesafeMetni(uzak),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
      ]),
    );
  }
}

class _GonderDugmesi extends StatefulWidget {
  const _GonderDugmesi({required this.karne, required this.yer});
  final BolgeKarnesi karne;
  final String yer;

  @override
  State<_GonderDugmesi> createState() => _GonderDugmesiState();
}

class _GonderDugmesiState extends State<_GonderDugmesi> {
  bool _calisiyor = false;

  Future<void> _gonder() async {
    final s = context.read<AppState>();
    setState(() => _calisiyor = true);
    try {
      final b = await KarneGorseli.olustur(widget.karne, widget.yer,
          danisman: s.adSoyad, ofis: s.ofis, telefon: s.telefon, yetkiNo: s.yetkiNo, pro: s.isPro);
      // Windows'un paylaş penceresi güvenilir değil: dosya kaydedilip açılır.
      if (MasaustuKaydet.gerekli) {
        await MasaustuKaydet.kaydet(Uint8List.fromList(b), 'Compass Pro Bölge Karnesi.png');
        return;
      }
      final dosya = File('${(await getTemporaryDirectory()).path}/compass_pro_bolge.png');
      await dosya.writeAsBytes(b);
      await Share.shareXFiles([XFile(dosya.path, mimeType: 'image/png')]);
    } catch (e) {
      if (mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(backgroundColor: _altin, foregroundColor: _lacivert),
        onPressed: _calisiyor || widget.karne.dolular.isEmpty ? null : _gonder,
        child: Text(L.t('karne.gonder'), textAlign: TextAlign.center),
      );
}

/// Karnenin tamamı: okullar tek tek, günlük yaşam ve paylaşım.
class KarneEkrani extends StatelessWidget {
  const KarneEkrani({super.key, required this.karne, required this.yer});
  final BolgeKarnesi karne;
  final String yer;

  @override
  Widget build(BuildContext context) {
    final pro = context.watch<AppState>().isPro;
    Widget baslik(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        );
    Widget uzaklik(double? m) => Text(m == null ? '–' : CevreAnalizi.mesafeMetni(m),
        style: const TextStyle(fontWeight: FontWeight.w700));
    return Scaffold(
      appBar: AppBar(title: Text(L.t('karne.baslik'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: _lacivert, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Image.asset('assets/logo/amblem_ikon.png', width: 58),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(karne.yerAdi(yer), style: Yazi.baslik.copyWith(color: Colors.white, fontSize: 19)),
                const SizedBox(height: 4),
                Text(L.t('karne.cevre'), style: const TextStyle(color: _altin, fontSize: 13)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              baslik(L.t('karne.okullar')),
              if (karne.okullar.isEmpty)
                Text(L.t('karne.okul_yok'), style: TextStyle(color: Renk.soluk, fontSize: 13)),
              for (final o in karne.okullar.take(12))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(o.ad.isEmpty ? L.t('karne.tur_${o.tur}') : o.ad,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (o.ad.isNotEmpty)
                          Text(L.t('karne.tur_${o.tur}'), style: TextStyle(color: Renk.soluk, fontSize: 12)),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    uzaklik(o.uzak),
                  ]),
                ),
            ]),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              baslik(L.t('karne.gunluk')),
              for (final s in karne.satirlar.where((s) => s.$1 != 'okul'))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(_simge(s.$1), size: 20, color: _renk(s.$1)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s.$2, style: const TextStyle(fontWeight: FontWeight.w600))),
                    if (s.$3 != null) Text('${s.$3}', style: TextStyle(color: Renk.soluk)),
                    const SizedBox(width: 16),
                    uzaklik(s.$4),
                  ]),
                ),
            ]),
          ),
        ),
        if (!karne.bilgi.bos) ...[const SizedBox(height: 8), _Arazi(karne), _Dikkat(karne)],
        const SizedBox(height: 10),
        _GonderDugmesi(karne: karne, yer: yer),
        if (!pro)
          TextButton(
            onPressed: () => showPaywall(context),
            child: Text(L.t('karne.pro_notu'), textAlign: TextAlign.center),
          ),
        const SizedBox(height: 6),
        const _RainaCore(),
        const SizedBox(height: 6),
        Text('${L.t('karne.kus_ucusu')} ${L.t('karne.eksik')}${karne.bilgi.rakim == null ? '' : ' ${L.t('karne.arazi_notu')}'}\n${L.t('cevre.kaynak')}',
            textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk, fontSize: 11, height: 1.4)),
      ]),
    );
  }
}

/// Müşteriye giden 1080x1350 görsel. Ücretsizde Compass Pro imzası, Pro'da danışmanın bilgileri durur.
class KarneGorseli {
  static const genislik = 1080.0, yukseklik = 1350.0;

  static Future<List<int>> olustur(
    BolgeKarnesi k,
    String yer, {
    required String danisman,
    required String ofis,
    required String telefon,
    required String yetkiNo,
    required bool pro,
  }) async {
    final kayit = ui.PictureRecorder();
    final c = Canvas(kayit);
    final ters = L.yon == TextDirection.rtl;
    c.drawRect(const Rect.fromLTWH(0, 0, genislik, yukseklik), Paint()..color = _lacivert);

    // Kutu: soldan sağa düzende verilir, sağdan sola dillerde aynalanır.
    Rect r(double x, double y, double w, double h) => Rect.fromLTWH(ters ? genislik - x - w : x, y, w, h);
    void yaz(String t, Rect k, double boy,
        {Color renk = Colors.white, bool kalin = false, bool serif = false, int satir = 1}) {
      if (t.trim().isEmpty) return;
      TextPainter tp;
      var b = boy;
      // Uzun dillerde yazı kesilmesin diye sığana kadar küçülür.
      while (true) {
        tp = TextPainter(
          text: TextSpan(
              text: t,
              style: TextStyle(
                  color: renk,
                  fontSize: b,
                  height: 1.2,
                  fontWeight: kalin ? FontWeight.w700 : FontWeight.w400,
                  fontFamily: serif ? Yazi.serif : Yazi.sans)),
          textDirection: L.yon,
          maxLines: satir,
          ellipsis: '…',
        )..layout(maxWidth: k.width);
        if ((!tp.didExceedMaxLines && tp.height <= k.height) || b <= boy * 0.55) break;
        b -= 2;
      }
      tp.paint(c, Offset(ters ? k.right - tp.width : k.left, k.top));
    }

    const kenar = 64.0;
    yaz(L.t('karne.neler'), r(kenar, 74, 700, 44), 30, renk: _altin);
    yaz(k.yerAdi(yer), r(kenar, 124, 700, 150), 62, kalin: true, serif: true, satir: 2);
    final codec = await ui.instantiateImageCodec(
        (await rootBundle.load('assets/logo/amblem_ikon.png')).buffer.asUint8List());
    final amblem = (await codec.getNextFrame()).image;
    final aw = 210.0, ah = aw * amblem.height / amblem.width;
    c.drawImageRect(amblem, Offset.zero & Size(amblem.width.toDouble(), amblem.height.toDouble()),
        r(genislik - kenar - aw, 62, aw, ah), Paint()..filterQuality = FilterQuality.high);
    amblem.dispose();

    final l = k.dolular;
    const ara = 24.0, alan = genislik - 2 * kenar;
    // Altı kutuya kadar iki, fazlasında üç sütun. Artan kutular ilk satırı doldurur (deniz başta geniş durur).
    final sutun = l.length <= 6 ? 2 : 3;
    final ilk = l.length % sutun == 0 ? sutun : l.length % sutun;
    final satirSayisi = (l.length / sutun).ceil();
    final kh = math.min(218.0, (724 - (satirSayisi - 1) * ara) / math.max(1, satirSayisi));
    final o = kh / 218;
    for (var i = 0; i < l.length; i++) {
      final s = l[i];
      final satir = i < ilk ? 0 : 1 + (i - ilk) ~/ sutun;
      final adet = satir == 0 ? ilk : sutun;
      final sira = satir == 0 ? i : (i - ilk) % sutun;
      final kw = (alan - (adet - 1) * ara) / adet;
      final kutu = r(kenar + sira * (kw + ara), 316 + satir * (kh + ara), kw, kh);
      c.drawRRect(RRect.fromRectAndRadius(kutu, Radius.circular(32 * o)), Paint()..color = const Color(0xFF14305A));
      final ic = Rect.fromLTWH(kutu.left + 32 * o, kutu.top, kutu.width - 64 * o, kutu.height);
      // Kutu alçaldıkça yazı onun kadar küçülmez, okunur kalır.
      final yazi = (1 + o) / 2;
      yaz(s.$2, Rect.fromLTWH(ic.left, ic.top + 28 * o, ic.width, 40 * yazi), 30 * yazi, renk: const Color(0xFFC9D4E4));
      yaz(s.$4 == null ? '–' : CevreAnalizi.mesafeMetni(s.$4!),
          Rect.fromLTWH(ic.left, ic.top + 78 * o, ic.width, 72 * o), 54 * o,
          kalin: true);
      yaz(s.$3 == null ? L.t('karne.en_yakin_kiyi') : L.t('karne.n_icinde', {'n': s.$3!}),
          Rect.fromLTWH(ic.left, ic.top + 154 * o, ic.width, 40 * yazi), 28 * yazi, renk: const Color(0xFFC9D4E4));
    }

    c.drawRect(r(kenar, 1080, 120, 5), Paint()..color = _altin);
    if (pro) {
      yaz([danisman, ofis].where((e) => e.trim().isNotEmpty).join(' · '), r(kenar, 1108, genislik - 2 * kenar, 50), 36,
          kalin: true);
      // Numara sağdan sola yazıda ters dizilmesin diye soldan sağa kilitlenir.
      yaz([if (telefon.trim().isNotEmpty) L.numara(telefon.trim()), if (yetkiNo.trim().isNotEmpty) L.t('belge.yetki_no_n', {'no': yetkiNo.trim()})]
          .where((e) => e.trim().isNotEmpty).join(' · '), r(kenar, 1162, genislik - 2 * kenar, 44), 30,
          renk: const Color(0xFFC9D4E4));
    } else {
      yaz(IlanMetni.imzaMetni, r(kenar, 1112, 450, 90), 34, kalin: true, satir: 2);
      final rl = (await (await ui.instantiateImageCodec(
                  (await rootBundle.load('assets/logo/raina_core.png')).buffer.asUint8List()))
              .getNextFrame())
          .image;
      const rh = 112.0;
      final rw = rh * rl.width / rl.height;
      c.drawImageRect(rl, Offset.zero & Size(rl.width.toDouble(), rl.height.toDouble()),
          r(genislik - kenar - 250 - rw, 1096, rw, rh), Paint()..filterQuality = FilterQuality.high);
      rl.dispose();
      yaz('Powered by', r(genislik - kenar - 232, 1116, 232, 30), 22, renk: const Color(0xFF9DB0CC));
      yaz(rainaCore, r(genislik - kenar - 232, 1144, 232, 46), 32, kalin: true);
    }
    yaz('${L.t('karne.kus_ucusu')} ${L.t('cevre.kaynak')}', r(kenar, 1254, genislik - 2 * kenar, 60), 22,
        renk: const Color(0xFF9DB0CC), satir: 2);

    final resim = await kayit.endRecording().toImage(genislik.toInt(), yukseklik.toInt());
    final b = await resim.toByteData(format: ui.ImageByteFormat.png);
    resim.dispose();
    return b!.buffer.asUint8List();
  }
}
