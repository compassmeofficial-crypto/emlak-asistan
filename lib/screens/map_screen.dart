import '../l10n.dart';
import '../kesif.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../bolge_karnesi.dart';
import '../cevre.dart';
import '../il_merkezleri.dart';
import '../ilce_bul.dart';
import '../kfe_yukle.dart';
import '../models.dart';
import 'devlet_karti.dart';
import '../emsal_bank.dart';
import '../theme.dart';
import '../widgets.dart';
import '../turkiye_uc.dart';
import '../tutar.dart';
import '../yatay.dart';

/// Haritadan nokta seç, çevresindeki kendi emsal ve portföy verini gör.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  @override
  void initState() {
    super.initState();
    kesifAcildi(context, 'harita');
  }

  final _controller = MapController();
  final _m2 = TextEditingController();
  LatLng? _nokta;
  String _tur = 'daire';
  String _islem = 'satilik';
  String? _ilSecim;
  IlceYeri? _konum; // dokunulan noktanın ilçe/il bilgisi
  bool _uydu = false;
  final _enlem = TextEditingController(), _boylam = TextEditingController();
  int _uyduHata = 0;

  // ArcGIS anahtarı derlemede GitHub Secret'tan gelir (--dart-define).
  // Boşsa uydu düğmesi gizlenir.
  static const _arcgisAnahtar = String.fromEnvironment('ARCGIS_API_KEY');

  @override
  void dispose() {
    _m2.dispose();
    _enlem.dispose();
    _boylam.dispose();
    _controller.dispose();
    super.dispose();
  }

  double get _alan =>
      tutarOku(_m2.text) ?? 0;

  LatLng _baslangic(AppState s) {
    for (final m in s.mulkler) {
      if (m.enlem != null && m.boylam != null) {
        return LatLng(m.enlem!, m.boylam!);
      }
    }
    return const LatLng(39.0, 35.0); // Türkiye'nin ortası
  }

  bool _varsayilanZoom(AppState s) =>
      s.mulkler.any((m) => m.enlem != null && m.boylam != null);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nokta = _nokta;
    final ozet = nokta == null
        ? null
        : Cevre.analiz(
            lat: nokta.latitude,
            lon: nokta.longitude,
            tur: _tur,
            islem: _islem,
            m2: _alan,
            pool: s.mulkler,
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(L.t('map.harita_analizi')),
        actions: [
          if (_arcgisAnahtar.isNotEmpty)
            IconButton(
              tooltip:
                  _uydu ? L.t('map.harita_gorunumu') : L.t('map.uydu_gorunumu'),
              icon: Icon(
                  _uydu ? Icons.map_outlined : Icons.satellite_alt_outlined),
              onPressed: () => setState(() {
                _uydu = !_uydu;
                _uyduHata = 0;
              }),
            ),
        ],
      ),
      body: Flex(
        // Yan tutulan telefonda harita solda, bilgiler sağda.
        direction: yatayTelefon(context) ? Axis.horizontal : Axis.vertical,
        children: [
          Expanded(
            flex: 5,
            child: YerineKay(ad: 'harita', child: Stack(children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: _baslangic(s),
                initialZoom: _varsayilanZoom(s) ? 11 : 6,
                minZoom: 5,
                // Harita Türkiye'nin dışına kaydırılamaz (veri yalnızca Türkiye için).
                cameraConstraint: CameraConstraint.contain(bounds: _turkiye),
                onTap: (_, p) => _sec(p),
              ),
              children: [
                TileLayer(
                  // Uydu: ArcGIS Location Platform (World Imagery, anahtarlı).
                  urlTemplate: _uydu
                      ? 'https://ibasemaps-api.arcgis.com/arcgis/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}?token=$_arcgisAnahtar'
                      : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  // Anahtar geçersiz/süresi dolmuşsa normal haritaya dön.
                  errorTileCallback: (_, __, ___) {
                    if (!_uydu || ++_uyduHata < 5 || !mounted) return;
                    setState(() => _uydu = false);
                  },
                  userAgentPackageName: 'com.rainakara.compasspro',
                  maxNativeZoom: _uydu ? 18 : 19,
                ),
                if (nokta != null)
                  CircleLayer(circles: [
                    CircleMarker(
                      point: nokta,
                      radius: EmsalBank.maxKm * 1000,
                      useRadiusInMeter: true,
                      color: Colors.blue.withOpacity(0.12),
                      borderColor: Colors.blue,
                      borderStrokeWidth: 2,
                    ),
                  ]),
                MarkerLayer(markers: [
                  for (final m in s.mulkler)
                    if (m.enlem != null && m.boylam != null)
                      Marker(
                        point: LatLng(m.enlem!, m.boylam!),
                        width: 24,
                        height: 24,
                        child: Icon(Icons.circle,
                            size: 14,
                            color: m.kapandi ? Colors.grey : Colors.green),
                      ),
                  if (nokta != null)
                    Marker(
                      point: nokta,
                      width: 40,
                      height: 40,
                      alignment: Alignment.topCenter,
                      child: const Icon(Icons.location_on,
                          size: 40, color: Colors.red),
                    ),
                ]),
                // Kaynak yazısı her zaman görünür; ayrıntısı sağ alttaki düğmede.
                Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    key: const ValueKey('harita-kaynak'),
                    margin: const EdgeInsets.fromLTRB(4, 0, 56, 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                        color: Renk.yuzey.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(6)),
                    child: Text(
                        _uydu
                            ? L.t('map.esri_maxar_earthstar_geographics')
                            : L.t('map.openstreetmap_katkida_bulunanlar'),
                        style: TextStyle(fontSize: 10, color: Renk.lacivert)),
                  ),
                ),
                RichAttributionWidget(
                  // Kütüphanenin kendi reklam satırı kapalı; kaynaklar Profil'deki
                  // "Veri kaynakları ve atıflar" ekranında da listelenir.
                  showFlutterMapAttribution: false,
                  attributions: [
                    TextSourceAttribution(
                        _uydu
                            ? L.t('map.esri_maxar_earthstar_geographics')
                            : L.t('map.openstreetmap_katkida_bulunanlar'),
                        prependCopyright: false),
                    TextSourceAttribution(
                        L.t('map.ilce_sinirlari_openstreetmap_katki'),
                        prependCopyright: false),
                  ],
                ),
              ],
            ),
            Positioned(
              left: 12,
              top: 12,
              right: 12,
              child: _AramaCubugu(onSec: _yereGit),
            ),
            if (_tur == 'arsa')
              PositionedDirectional(
                end: 12,
                top: 66,
                child: IconButton.filled(
                  key: const ValueKey('harita-3d'),
                  tooltip: L.t('uc.turkiye'),
                  style: IconButton.styleFrom(backgroundColor: Renk.lacivert, foregroundColor: Renk.yuzey, elevation: 3),
                  onPressed: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const TurkiyeUcEkrani())),
                  icon: const Icon(Icons.view_in_ar_rounded),
                ),
              ),
            if (_konum != null)
              Positioned(
                left: 12,
                top: 66,
                right: 64,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    elevation: 3,
                    color: Renk.yuzey,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.place, size: 18, color: Renk.lacivert),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(_konum!.metin,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15, color: Renk.lacivert)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ])),
          ),
          if (kIsWeb)
            Container(
              width: double.infinity,
              color: Renk.lacivertAcik,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                  L.t('map.tarayici_demosunda_harita_gorselle'),
                  style: TextStyle(fontSize: 11, color: Renk.lacivert, height: 1.3)),
            ),
          Expanded(
            flex: 6,
            child: YerineKay(ad: 'harita-bilgi', sira: 1, child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Row(children: [
                  Expanded(
                    child: SegmentedButton<String>(
                      segments: [
                        ButtonSegment(value: 'arsa', label: Text(L.t('map.arsa'))),
                        ButtonSegment(value: 'daire', label: Text(L.t('map.daire'))),
                        ButtonSegment(value: 'isyeri', label: Text(L.t('map.isyeri'))),
                      ],
                      selected: {_tur},
                      onSelectionChanged: (v) => setState(() => _tur = v.first),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: SegmentedButton<String>(
                      segments: [
                        ButtonSegment(value: 'satilik', label: Text(L.t('map.satilik'))),
                        ButtonSegment(value: 'kiralik', label: Text(L.t('map.kiralik'))),
                      ],
                      selected: {_islem},
                      onSelectionChanged: (v) =>
                          setState(() => _islem = v.first),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _m2,
                      inputFormatters: const [TutarBicimi()],
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                          labelText: L.t('valuation.m2'),
                          border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                // Koordinatla nokta atışı; haritaya dokununca kendiliğinden dolar.
                Row(children: [
                  for (final (c, ad, anahtar) in [(_enlem, 'map.enlem', 'enlem'), (_boylam, 'map.boylam', 'boylam')]) ...[
                    Expanded(
                      child: TextField(
                        key: ValueKey(anahtar),
                        controller: c,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        textDirection: TextDirection.ltr,
                        textInputAction: anahtar == 'enlem' ? TextInputAction.next : TextInputAction.go,
                        decoration: InputDecoration(
                            labelText: L.t(ad), hintText: anahtar == 'enlem' ? '41.0082' : '28.9784', border: const OutlineInputBorder(), isDense: true),
                        onChanged: anahtar == 'enlem' ? _yapistirildi : null,
                        onSubmitted: anahtar == 'boylam' ? (_) => _koordinataGit() : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  FilledButton(onPressed: _koordinataGit, child: Text(L.t('map.git'))),
                ]),
                const SizedBox(height: 12),
                if (nokta == null)
                  Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        L.t('map.haritada_bir_noktaya_dokun_cevresi')),
                  )
                else ...[
                  if (!kIsWeb)
                    KarneKarti(
                      enlem: nokta.latitude,
                      boylam: nokta.longitude,
                      yer: _konum?.metin ?? enYakinIl(nokta.latitude, nokta.longitude),
                      ucBoyut: _tur == 'arsa',
                    ),
                  DevletKarti(
                    il: _ilSecim ?? _ilBul(nokta, s.mulkler),
                    otomatikIl: _ilSecim == null,
                    tur: _tur,
                    islem: _islem,
                    m2: _alan,
                    onIl: (i) => setState(() => _ilSecim = i),
                  ),
                  ..._ozet(context, nokta, ozet!),
                ],
              ],
            )),
          ),
        ],
      ),
    );
  }

  /// Yakında (5 km) kayıtlı bir mülk varsa onun ili, yoksa en yakın il merkezi.
  /// Aramada seçilen il/ilçeye gidip sığacak kadar yakınlaşır.
  void _sec(LatLng p) {
    if (!_turkiye.contains(p)) {
      snack(context, L.t('map.veri_yalnizca_turkiye_icindeki_nok'));
      return;
    }
    _enlem.text = p.latitude.toStringAsFixed(6);
    _boylam.text = p.longitude.toStringAsFixed(6);
    setState(() {
      _nokta = p;
      _ilSecim = null;
      _konum = null;
    });
    ilceYukle().then((v) {
      if (!mounted || _nokta != p) return;
      setState(() => _konum = v.bul(p.latitude, p.longitude));
    }).catchError((Object e) {
      if (!mounted) return;
      snack(context, L.t('map.ilce_okunamadi', {'hata': e}));
    });
  }

  /// "41.0082, 28.9784" ilk kutuya yapıştırılırsa ikiye bölünür.
  void _yapistirildi(String t) {
    if (!RegExp(r'\d[,;\s]+\d.*[.,]').hasMatch(t)) return;
    final k = koordinatOku(t);
    if (k == null) return;
    _enlem.text = '${k.lat}';
    _boylam.text = '${k.lon}';
  }

  void _koordinataGit() {
    double? sayi(TextEditingController c) => double.tryParse(latinRakam(c.text.trim()).replaceAll(',', '.'));
    final e = sayi(_enlem), b = sayi(_boylam);
    if (e == null || b == null) {
      snack(context, L.t('portfolio.koordinat_bicimi_41_0082_28'));
      return;
    }
    final p = LatLng(e.clamp(-90, 90), b.clamp(-180, 180));
    FocusScope.of(context).unfocus();
    if (_turkiye.contains(p)) _controller.move(p, 15);
    _sec(p);
  }

  void _yereGit(YerSonuc y) {
    _controller.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds(LatLng(y.minLat, y.minLon), LatLng(y.maxLat, y.maxLon)),
      padding: const EdgeInsets.all(28),
      maxZoom: 13,
    ));
  }

  /// Türkiye'yi kapsayan dikdörtgen (adalar ve sınır kıyıları dahil, biraz pay bırakılmış).
  static final _turkiye = LatLngBounds(const LatLng(35.7, 25.6), const LatLng(42.3, 44.9));

  String _ilBul(LatLng p, List<Mulk> havuz) {
    Mulk? en;
    var enKm = 5.0;
    for (final m in havuz) {
      if (m.enlem == null || m.boylam == null || m.il.trim().isEmpty) continue;
      final km = haversineKm(p.latitude, p.longitude, m.enlem!, m.boylam!);
      if (km < enKm) {
        enKm = km;
        en = m;
      }
    }
    return en?.il ?? _konum?.il ?? enYakinIl(p.latitude, p.longitude);
  }

  List<Widget> _ozet(BuildContext context, LatLng p, CevreOzet o) {
    final koord = '${p.latitude.toStringAsFixed(5)}, '
        '${p.longitude.toStringAsFixed(5)}';
    return [
      if (_konum != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            const Icon(Icons.place_outlined, size: 18),
            const SizedBox(width: 6),
            Text(_konum!.metin, style: Yazi.baslik.copyWith(fontSize: 18)),
          ]),
        ),
      Row(children: [
        Expanded(child: Text(L.t('map.secilen_nokta', {'koord': koord}))),
        IconButton(
          tooltip: L.t('map.koordinati_kopyala'),
          icon: const Icon(Icons.copy),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: koord));
            if (context.mounted) snack(context, L.t('map.koordinat_kopyalandi'));
          },
        ),
      ]),
      if (o.emsaller.isEmpty)
        Card(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text(
                L.t('map.bu_cevrede_kapanmis_koordinati_gir')),
          ),
        )
      else ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(L.t('map.n_emsal_3km', {'n': o.emsaller.length}),
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(L.t('map.ortanca_birim', {'tutar': tl(o.medyanBirim!)}),
                    style: Theme.of(context).textTheme.titleMedium),
                Text(L.t('map.aralik', {'min': tl(o.minBirim!), 'max': tl(o.maxBirim!)})),
                if (o.azVeri)
                  Text(L.t('map.az_veri_3_emsalin_alti'),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
              ],
            ),
          ),
        ),
        for (final e in o.emsaller)
          ListTile(
            dense: true,
            title: Text(e.mulk.baslik.isEmpty ? e.mulk.konum : e.mulk.baslik),
            subtitle: Text('${e.comp.distanceKm.toStringAsFixed(1)} km · '
                '${e.comp.areaM2.toStringAsFixed(0)} m² · ${e.etiket}'),
            trailing: Text(tl(e.comp.price)),
          ),
      ],
      if (o.aktifler.isNotEmpty) ...[
        Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(L.t('map.yakindaki_aktif_portfoyun')),
        ),
        for (final a in o.aktifler)
          ListTile(
            dense: true,
            title: Text(a.mulk.baslik),
            subtitle: Text('${a.km.toStringAsFixed(1)} km · '
                '${a.mulk.m2.toStringAsFixed(0)} m²'),
            trailing: Text(tl(a.mulk.fiyat)),
          ),
      ],
    ];
  }
}

/// Haritanın üstündeki il/ilçe arama satırı. Liste çevrimdışı ilçe verisinden gelir.
class _AramaCubugu extends StatefulWidget {
  const _AramaCubugu({required this.onSec});
  final ValueChanged<YerSonuc> onSec;

  @override
  State<_AramaCubugu> createState() => _AramaCubuguState();
}

class _AramaCubuguState extends State<_AramaCubugu> {
  final _c = TextEditingController();
  final _odak = FocusNode();
  IlceVeri? _veri;
  List<YerSonuc> _sonuc = const [];

  @override
  void initState() {
    super.initState();
    ilceYukle().then((v) {
      if (mounted) setState(() => _veri = v);
    }).catchError((Object e) {
      if (mounted) snack(context, L.t('map.arama_okunamadi', {'hata': e}));
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _odak.dispose();
    super.dispose();
  }

  void _sec(YerSonuc y) {
    _c.text = y.metin;
    setState(() => _sonuc = const []);
    _odak.unfocus();
    widget.onSec(y);
  }

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Material(
        elevation: 3,
        color: Renk.yuzey,
        borderRadius: BorderRadius.circular(24),
        child: TextField(
          controller: _c,
          focusNode: _odak,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: L.t('map.il_veya_ilce_ara'),
            prefixIcon: IconButton(
              tooltip: L.t('map.ara'),
              icon: Icon(Icons.search, color: Renk.lacivert),
              onPressed: () {
                final r = _veri?.ara(_c.text, sinir: 1) ?? const <YerSonuc>[];
                if (r.isEmpty) {
                  snack(context, _c.text.trim().isEmpty ? L.t('map.bir_il_veya_ilce_yazin') : L.t('map.eslesen_il_veya_ilce_bulunamadi'));
                } else {
                  _sec(r.first);
                }
              },
            ),
            suffixIcon: _c.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _c.clear();
                      setState(() => _sonuc = const []);
                    },
                  ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
          onChanged: (t) => setState(() => _sonuc = _veri?.ara(t) ?? const []),
          onSubmitted: (_) {
            if (_sonuc.isNotEmpty) _sec(_sonuc.first);
          },
        ),
      ),
      if (_sonuc.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Material(
            elevation: 4,
            color: Renk.yuzey,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final y in _sonuc)
                ListTile(
                  dense: true,
                  leading: Icon(y.ilMi ? Icons.location_city : Icons.place_outlined, size: 20),
                  title: Text(y.ad),
                  subtitle: y.ilMi ? Text(L.t('map.il')) : Text(y.il),
                  onTap: () => _sec(y),
                ),
            ]),
          ),
        ),
    ]);
  }
}
