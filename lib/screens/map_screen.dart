import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../cevre.dart';
import '../il_merkezleri.dart';
import '../ilce_bul.dart';
import '../kfe_yukle.dart';
import '../models.dart';
import 'devlet_karti.dart';
import '../emsal_bank.dart';
import '../theme.dart';
import '../widgets.dart';

/// Haritadan nokta seç, çevresindeki kendi emsal ve portföy verini gör.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _controller = MapController();
  final _m2 = TextEditingController();
  LatLng? _nokta;
  String _tur = 'daire';
  String _islem = 'satilik';
  String? _ilSecim;
  IlceYeri? _konum; // dokunulan noktanın ilçe/il bilgisi
  bool _uydu = false;

  @override
  void dispose() {
    _m2.dispose();
    _controller.dispose();
    super.dispose();
  }

  double get _alan =>
      double.tryParse(_m2.text.trim().replaceAll(',', '.')) ?? 0;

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
        title: const Text('Harita analizi'),
        actions: [
          IconButton(
            tooltip: _uydu ? 'Harita görünümü' : 'Uydu görünümü',
            icon: Icon(_uydu ? Icons.map_outlined : Icons.satellite_alt_outlined),
            onPressed: () => setState(() => _uydu = !_uydu),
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
                // Harita Türkiye'nin dışına kaydırılamaz (veri yalnızca Türkiye için).
                cameraConstraint: CameraConstraint.contain(bounds: _turkiye),
                onTap: (_, p) {
                  if (!_turkiye.contains(p)) {
                    snack(context, 'Veri yalnızca Türkiye içindeki noktalar için var.');
                    return;
                  }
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
                    snack(this.context, 'İlçe verisi okunamadı: $e');
                  });
                },
              ),
              children: [
                TileLayer(
                  // Uydu: Esri World Imagery. Yayına almadan önce Esri kullanım
                  // koşulları (ticari kullanım/anahtar) kontrol edilmelidir.
                  urlTemplate: _uydu
                      ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                      : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.compasspro.app',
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
                RichAttributionWidget(
                  // Kütüphanenin kendi reklam satırı kapalı; kaynaklar Profil'deki
                  // "Veri kaynakları ve atıflar" ekranında da listelenir.
                  showFlutterMapAttribution: false,
                  attributions: [
                    TextSourceAttribution(
                        _uydu
                            ? '© Esri, Maxar, Earthstar Geographics'
                            : '© OpenStreetMap katkıda bulunanlar',
                        prependCopyright: false),
                    const TextSourceAttribution(
                        'İlçe sınırları: © OpenStreetMap katkıda bulunanlar, Overture Maps Foundation (ODbL 1.0)',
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
            if (_konum != null)
              Positioned(
                left: 12,
                top: 66,
                right: 64,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    elevation: 3,
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.place, size: 18, color: Renk.lacivert),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(_konum!.metin,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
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
              child: const Text(
                  'Tarayıcı demosunda harita görselleri yüklenmeyebilir (sayfa dış görsellere izin vermez). Telefon uygulamasında yüklenir.',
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
                      segments: const [
                        ButtonSegment(value: 'arsa', label: Text('Arsa')),
                        ButtonSegment(value: 'daire', label: Text('Daire')),
                        ButtonSegment(value: 'isyeri', label: Text('İşyeri')),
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
                      segments: const [
                        ButtonSegment(value: 'satilik', label: Text('Satılık')),
                        ButtonSegment(value: 'kiralik', label: Text('Kiralık')),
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
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                          labelText: 'm² (ops.)',
                          border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                if (nokta == null)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        'Haritada bir noktaya dokun. Çevresindeki 3 km içinde '
                        'kapattığın işleri ve portföyünü burada göstereceğim.'),
                  )
                else ...[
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
        Expanded(child: Text('Seçilen nokta: $koord')),
        IconButton(
          tooltip: 'Koordinatı kopyala',
          icon: const Icon(Icons.copy),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: koord));
            if (context.mounted) snack(context, 'Koordinat kopyalandı');
          },
        ),
      ]),
      if (o.emsaller.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text(
                'Bu çevrede kapanmış, koordinatı girilmiş emsal yok. Yukarıdaki devlet '
                'verisi tahmini il ortalamasıdır; kendi kapanışlarını girdikçe '
                'çevreye özel emsal analizi de dolar.'),
          ),
        )
      else ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${o.emsaller.length} emsal · 3 km içinde',
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text('Ortanca birim fiyat: ${tl(o.medyanBirim!)} / m²',
                    style: Theme.of(context).textTheme.titleMedium),
                Text('Aralık: ${tl(o.minBirim!)} – ${tl(o.maxBirim!)} / m²'),
                if (o.azVeri)
                  Text('Az veri: 3 emsalin altı güvenilir bir ölçü değildir.',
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
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Yakındaki aktif portföyün'),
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
      if (mounted) snack(context, 'Arama verisi okunamadı: $e');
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        child: TextField(
          controller: _c,
          focusNode: _odak,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'İl veya ilçe ara',
            prefixIcon: IconButton(
              tooltip: 'Ara',
              icon: const Icon(Icons.search, color: Renk.lacivert),
              onPressed: () {
                final r = _veri?.ara(_c.text, sinir: 1) ?? const <YerSonuc>[];
                if (r.isEmpty) {
                  snack(context, _c.text.trim().isEmpty ? 'Bir il veya ilçe yazın.' : 'Eşleşen il veya ilçe bulunamadı.');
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
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final y in _sonuc)
                ListTile(
                  dense: true,
                  leading: Icon(y.ilMi ? Icons.location_city : Icons.place_outlined, size: 20),
                  title: Text(y.ad),
                  subtitle: y.ilMi ? const Text('İl') : Text(y.il),
                  onTap: () => _sec(y),
                ),
            ]),
          ),
        ),
    ]);
  }
}
