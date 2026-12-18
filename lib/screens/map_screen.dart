import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../cevre.dart';
import '../emsal_bank.dart';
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
  String _tur = 'arsa';
  String _islem = 'satilik';
  String? _not;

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
      appBar: AppBar(title: const Text('Harita ve çevre analizi')),
      body: Column(
        children: [
          Expanded(
            flex: 5,
            child: FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: _baslangic(s),
                initialZoom: _varsayilanZoom(s) ? 11 : 6,
                onTap: (_, p) {
                  final havuz = context.read<AppState>().mulkler;
                  setState(() {
                    _nokta = p;
                    _not = null;
                    // Seçili tür/işlemde emsal yoksa, çevrede en çok emsali
                    // olan türe kendiliğinden geç; kullanıcıdan emsal isteme.
                    int say(String t, String i) => Cevre.analiz(
                            lat: p.latitude, lon: p.longitude,
                            tur: t, islem: i, m2: _alan, pool: havuz)
                        .emsaller
                        .length;
                    if (say(_tur, _islem) == 0) {
                      var en = 0;
                      var enT = _tur, enI = _islem;
                      for (final t in ['daire', 'arsa', 'isyeri']) {
                        for (final i in ['satilik', 'kiralik']) {
                          final n = say(t, i);
                          if (n > en) {
                            en = n;
                            enT = t;
                            enI = i;
                          }
                        }
                      }
                      if (en > 0) {
                        _tur = enT;
                        _islem = enI;
                        const ad = {'daire': 'daire', 'arsa': 'arsa', 'isyeri': 'işyeri'};
                        _not = 'Seçtiğin türde bu çevrede emsal yoktu; en çok emsali olan '
                            '${ad[enT]} / ${enI == 'satilik' ? 'satılık' : 'kiralık'} gösteriliyor.';
                      }
                    }
                  });
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.emlak_asistan',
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
                const RichAttributionWidget(attributions: [
                  TextSourceAttribution('© OpenStreetMap katkıda bulunanlar'),
                ]),
              ],
            ),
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
                      onSelectionChanged: (v) => setState(() {
                        _tur = v.first;
                        _not = null;
                      }),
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
                          setState(() {
                            _islem = v.first;
                            _not = null;
                          }),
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
                          labelText: 'm² (isteğe bağlı)',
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
                else
                  ..._ozet(context, nokta, ozet!),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _ozet(BuildContext context, LatLng p, CevreOzet o) {
    final koord = '${p.latitude.toStringAsFixed(5)}, '
        '${p.longitude.toStringAsFixed(5)}';
    return [
      if (_not != null)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_not!),
          ),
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
                'Bu çevrede hiçbir türde kapanmış, koordinatı girilmiş emsal yok. '
                'Fiyat tahmini üretemem; emsal ekledikçe burası dolar.'),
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
