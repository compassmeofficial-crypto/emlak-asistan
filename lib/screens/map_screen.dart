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
import '../suc.dart';
import '../theme.dart';
import '../ulke.dart';
import '../widgets.dart';
import '../tutar.dart';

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
    if (Ulke.ispanya) {
      Future.wait([SucVeri.yukle(), ilSinirYukle(), ilceYukle()]).then((v) {
        if (!mounted) return;
        setState(() {
          _suc = v[0] as SucVeri;
          _iller = (v[1] as IlceVeri).halkalar();
          _ilceler = v[2] as IlceVeri;
        });
      }).catchError((Object _) {}); // renkler gelmezse harita yine çalışır
    }
  }

  // İspanya: iller suç oranına göre boyanır, dokunulan belediyenin sınırı kendi rengiyle belirir.
  SucVeri? _suc;
  List<(String, String, List<(double, double)>)> _iller = const [];
  IlceVeri? _ilceler;
  bool _sucKatmani = true;

  List<Polygon> _sucPoligonlari() {
    final v = _suc!;
    Polygon cokgen(List<(double, double)> h, Color r, double dolgu, double kalem) => Polygon(
          points: [for (final p in h) LatLng(p.$1, p.$2)],
          color: r.withValues(alpha: dolgu),
          borderColor: r.withValues(alpha: 0.9),
          borderStrokeWidth: kalem,
        );
    final k = _konum;
    final s = k == null ? null : v.bul(k);
    return [
      for (final i in _iller)
        if (v.il(i.$1) != null) cokgen(i.$3, v.renk(v.il(i.$1)!), 0.22, 0.8),
      if (k != null && s != null)
        for (final h in _ilceler?.halkalar(k) ?? const <(String, String, List<(double, double)>)>[])
          cokgen(h.$3, v.renk(s.oran), 0.35, 3),
    ];
  }

  final _controller = MapController();
  final _m2 = TextEditingController();
  LatLng? _nokta;
  String _tur = 'daire';
  String _islem = 'satilik';
  String? _ilSecim;
  IlceYeri? _konum; // dokunulan noktanın ilçe/il bilgisi
  bool _uydu = false;
  int _uyduHata = 0;

  // ArcGIS anahtarı derlemede GitHub Secret'tan gelir (--dart-define).
  // Boşsa uydu düğmesi gizlenir.
  static const _arcgisAnahtar = String.fromEnvironment('ARCGIS_API_KEY');

  @override
  void dispose() {
    _m2.dispose();
    _controller.dispose();
    super.dispose();
  }

  double get _alan =>
      tutarOku(_m2.text) ?? 0;

  LatLng _baslangic(AppState s) {
    for (final m in s.mulkler) {
      if (m.enlem != null && m.boylam != null && _sinir.contains(LatLng(m.enlem!, m.boylam!))) {
        return LatLng(m.enlem!, m.boylam!);
      }
    }
    return Ulke.ispanya ? const LatLng(40.0, -3.7) : const LatLng(39.0, 35.0); // ülkenin ortası
  }

  bool _varsayilanZoom(AppState s) =>
      s.mulkler.any((m) => m.enlem != null && m.boylam != null && _sinir.contains(LatLng(m.enlem!, m.boylam!)));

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
          if (Ulke.ispanya)
            IconButton(
              key: const ValueKey('suc-katmani'),
              tooltip: L.t('suc.baslik'),
              icon: Icon(_sucKatmani ? Icons.shield_rounded : Icons.shield_outlined),
              onPressed: () => setState(() => _sucKatmani = !_sucKatmani),
            ),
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
      body: Column(
        children: [
          Expanded(
            flex: 5,
            child: Stack(children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: _baslangic(s),
                initialZoom: _varsayilanZoom(s) ? 11 : 6,
                minZoom: 5,
                // Harita veri ülkesinin dışına kaydırılamaz.
                cameraConstraint: Ulke.ispanya
                    ? CameraConstraint.containCenter(bounds: _sinir)
                    : CameraConstraint.contain(bounds: _sinir),
                onTap: (_, p) {
                  if (!_sinir.contains(p)) {
                    snack(context, L.t('map.veri_yalnizca_turkiye_icindeki_nok'));
                    return;
                  }
                  setState(() {
                    _nokta = p;
                    _ilSecim = null;
                    _konum = null;
                  });
                  ilceYukle().then((v) {
                    if (!mounted || _nokta != p) return;
                    final yer = v.bul(p.latitude, p.longitude);
                    // Dikdörtgene Portekiz, Fransa ve Fas da girer; sınır dışındaki nokta kabul edilmez.
                    if (Ulke.ispanya && yer.ilce == null) {
                      setState(() => _nokta = null);
                      snack(this.context, L.t('map.veri_yalnizca_turkiye_icindeki_nok'));
                      return;
                    }
                    setState(() => _konum = yer);
                  }).catchError((Object e) {
                    if (!mounted) return;
                    snack(this.context, L.t('map.ilce_okunamadi', {'hata': e}));
                  });
                },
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
                if (Ulke.ispanya && _sucKatmani && _suc != null)
                  PolygonLayer(polygons: _sucPoligonlari()),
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
                    if (Ulke.ispanya) TextSourceAttribution(L.t('suc.atif'), prependCopyright: false),
                  ],
                ),
              ],
            ),
            if (Ulke.ispanya && _sucKatmani && _suc != null)
              const Positioned(left: 8, bottom: 46, child: SucAciklamasi()),
            Positioned(
              left: 12,
              top: 12,
              right: 12,
              child: _AramaCubugu(onSec: _yereGit),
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
            ]),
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
            child: ListView(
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
                const SizedBox(height: 12),
                if (nokta == null)
                  Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        L.t('map.haritada_bir_noktaya_dokun_cevresi')),
                  )
                else ...[
                  if (Ulke.ispanya && _konum != null) SucKarti(konum: _konum!),
                  if (!kIsWeb)
                    KarneKarti(
                      enlem: nokta.latitude,
                      boylam: nokta.longitude,
                      yer: _konum?.metin ?? enYakinIl(nokta.latitude, nokta.longitude),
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
            ),
          ),
        ],
      ),
    );
  }

  /// Yakında (5 km) kayıtlı bir mülk varsa onun ili, yoksa en yakın il merkezi.
  /// Aramada seçilen il/ilçeye gidip sığacak kadar yakınlaşır.
  void _yereGit(YerSonuc y) {
    _controller.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds(LatLng(y.minLat, y.minLon), LatLng(y.maxLat, y.maxLon)),
      padding: const EdgeInsets.all(28),
      maxZoom: 13,
    ));
  }

  /// Ülkeyi kapsayan dikdörtgen (adalar ve sınır kıyıları dahil, biraz pay bırakılmış).
  static LatLngBounds get _sinir => Ulke.ispanya ? _ispanya : _turkiye;
  static final _ispanya = LatLngBounds(const LatLng(27.4, -18.5), const LatLng(44.0, 4.6));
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
