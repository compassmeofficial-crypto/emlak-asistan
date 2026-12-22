import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../cevre_analizi.dart';
import '../foto.dart';
import '../kesif.dart';
import '../l10n.dart';
import '../matching.dart';
import '../models.dart';
import '../widgets.dart';
import 'kabuk.dart';
import 'ortak.dart';

/// OSM sokak haritasını koyu temaya çeviren renk matrisi (ters çevir + mavi ton).
const _gece = ColorFilter.matrix(<double>[
  -0.55, -0.25, -0.05, 0, 205, //
  -0.25, -0.50, -0.05, 0, 210, //
  -0.20, -0.25, -0.30, 0, 225, //
  0, 0, 0, 1, 0,
]);

Color _pinRengi(Mulk m) =>
    m.kapandi ? const Color(0xFF64748B) : (m.islem == 'kiralik' ? const Color(0xFFE0457B) : renkTek(m.id ?? m.baslik));

/// Masaüstü harita: portföy fiyat etiketleriyle, seçili mülkün 1 km çevresi ve emsaller.
class MHarita extends StatefulWidget {
  const MHarita({super.key});
  @override
  State<MHarita> createState() => _MHaritaState();
}

class _MHaritaState extends State<MHarita> {
  final _harita = MapController();
  final _ara = TextEditingController();
  bool _uydu = false;
  bool _cevre = true;
  String _filtre = 'tumu';

  @override
  void initState() {
    super.initState();
    kesifAcildi(context, 'harita');
    MasaustuSecim.mulk.addListener(_disSecim);
  }

  @override
  void dispose() {
    MasaustuSecim.mulk.removeListener(_disSecim);
    _ara.dispose();
    super.dispose();
  }

  /// Başka sayfada seçilen mülke harita kendiliğinden gider.
  void _disSecim() {
    final m = context.read<AppState>().mulkById(MasaustuSecim.mulk.value);
    if (m?.enlem == null || m?.boylam == null) return;
    try {
      _harita.move(LatLng(m!.enlem!, m.boylam!), _harita.camera.zoom < 13 ? 14 : _harita.camera.zoom);
    } catch (_) {
      // Harita henüz çizilmediyse ilk açılışta zaten seçili mülkte başlar.
    }
  }

  void _git(Mulk m) {
    MasaustuSecim.mulk.value = m.id;
    if (m.enlem != null && m.boylam != null) {
      _harita.move(LatLng(m.enlem!, m.boylam!), _harita.camera.zoom < 13 ? 14 : _harita.camera.zoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final konumlu = [
      for (final m in s.mulkler)
        if (m.enlem != null && m.boylam != null)
          if (_filtre == 'tumu' || (_filtre == 'aktif' ? !m.kapandi : m.islem == _filtre)) m,
    ];
    return ValueListenableBuilder<int?>(
      valueListenable: MasaustuSecim.mulk,
      builder: (context, id, _) {
        final secili = s.mulkById(id) ?? (konumlu.isNotEmpty ? konumlu.first : null);
        final merkez =
            secili?.enlem != null
                ? LatLng(secili!.enlem!, secili.boylam!)
                : (konumlu.isNotEmpty ? LatLng(konumlu.first.enlem!, konumlu.first.boylam!) : const LatLng(39.0, 35.0));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SayfaBasligi(
              L.t('masaustu.harita'),
              alt: L.t('masaustu.harita_alt'),
              sag: [
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _ara,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: girisSusu(
                      ipucu: L.t('masaustu.haritada_ara'),
                      onSimge: const Icon(Icons.search_rounded, color: MR.soluk, size: 19),
                    ),
                    onSubmitted: (q) {
                      final l = konumlu.where((m) => trContains('${m.baslik} ${m.konum} ${m.ada}/${m.parsel}', q));
                      if (l.isEmpty) {
                        snack(context, L.t('masaustu.bulunamadi'));
                      } else {
                        _git(l.first);
                      }
                    },
                  ),
                ),
                CizgiDugme(
                  _uydu ? L.t('masaustu.sokak') : L.t('masaustu.uydu'),
                  onTap: () => setState(() => _uydu = !_uydu),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0x2EE9B94E)),
                      ),
                      child: Stack(
                        children: [
                          FlutterMap(
                            mapController: _harita,
                            options: MapOptions(
                              initialCenter: merkez,
                              initialZoom: konumlu.isEmpty ? 6 : 13,
                              minZoom: 5,
                              backgroundColor: const Color(0xFF0A1A30),
                            ),
                            children: [
                              _uydu
                                  ? TileLayer(
                                    urlTemplate:
                                        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                                    userAgentPackageName: 'com.compasspro.app',
                                    maxNativeZoom: 18,
                                  )
                                  : ColorFiltered(
                                    colorFilter: _gece,
                                    child: TileLayer(
                                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                      userAgentPackageName: 'com.compasspro.app',
                                      maxNativeZoom: 19,
                                    ),
                                  ),
                              if (_cevre && secili?.enlem != null)
                                CircleLayer(
                                  circles: [
                                    CircleMarker(
                                      point: LatLng(secili!.enlem!, secili.boylam!),
                                      radius: CevreAnalizi.yaricap.toDouble(),
                                      useRadiusInMeter: true,
                                      color: const Color(0x1FE9B94E),
                                      borderColor: const Color(0xCCE9B94E),
                                      borderStrokeWidth: 2,
                                    ),
                                  ],
                                ),
                              MarkerLayer(
                                markers: [
                                  for (final m in konumlu)
                                    Marker(
                                      point: LatLng(m.enlem!, m.boylam!),
                                      width: 96,
                                      height: 32,
                                      child: Center(
                                        child: _Pin(m: m, secili: m.id == secili?.id, onTap: () => _git(m)),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          Positioned(
                            top: 14,
                            right: 14,
                            child: Column(
                              children: [
                                _Yuvarlak(
                                  Icons.add_rounded,
                                  () => _harita.move(_harita.camera.center, _harita.camera.zoom + 1),
                                ),
                                const SizedBox(height: 8),
                                _Yuvarlak(
                                  Icons.remove_rounded,
                                  () => _harita.move(_harita.camera.center, _harita.camera.zoom - 1),
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            right: 14,
                            bottom: 14,
                            child: Container(
                              width: 240,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xF20B1C36),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0x33E9B94E)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    L.t('masaustu.haritada_goster'),
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      Cip(
                                        L.t('masaustu.tumu'),
                                        secili: _filtre == 'tumu',
                                        onTap: () => setState(() => _filtre = 'tumu'),
                                      ),
                                      Cip(
                                        L.t('portfolio.aktif'),
                                        secili: _filtre == 'aktif',
                                        onTap: () => setState(() => _filtre = 'aktif'),
                                      ),
                                      Cip(
                                        L.t('portfolio.satilik'),
                                        secili: _filtre == 'satilik',
                                        onTap: () => setState(() => _filtre = 'satilik'),
                                      ),
                                      Cip(
                                        L.t('portfolio.kiralik'),
                                        secili: _filtre == 'kiralik',
                                        onTap: () => setState(() => _filtre = 'kiralik'),
                                      ),
                                      Cip(
                                        L.t('masaustu.cevre_halkasi'),
                                        secili: _cevre,
                                        onTap: () => setState(() => _cevre = !_cevre),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  SolukYazi(L.t('masaustu.halka_notu'), boyut: 11.5),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 14,
                            bottom: 14,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xCC0B1C36),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _uydu
                                    ? L.t('map.esri_maxar_earthstar_geographics')
                                    : L.t('map.openstreetmap_katkida_bulunanlar'),
                                style: const TextStyle(color: MR.ikincil, fontSize: 11),
                              ),
                            ),
                          ),
                          if (konumlu.isEmpty)
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xE60B1C36),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  L.t('masaustu.konumlu_mulk_yok'),
                                  style: const TextStyle(color: MR.ikincil),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 360,
                    child:
                        secili == null
                            ? Panel(child: Bosluk(L.t('masaustu.mulk_sec'), ikon: Icons.place_outlined))
                            : _SagSutun(key: ValueKey(secili.id), m: secili),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.m, required this.secili, required this.onTap});
  final Mulk m;
  final bool secili;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: secili ? MR.altin : _pinRengi(m),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: secili ? Colors.white : Colors.white24, width: secili ? 2 : 1),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: Text(
          m.islem == 'kiralik'
              ? '${kisaTl(m.fiyat).replaceAll(' ₺', '')}/${L.t('masaustu.ay_kisa')}'
              : kisaTl(m.fiyat).replaceAll(' ₺', ''),
          maxLines: 1,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: secili ? MR.lacivert : Colors.white),
        ),
      ),
    ),
  );
}

class _Yuvarlak extends StatelessWidget {
  const _Yuvarlak(this.ikon, this.onTap);
  final IconData ikon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xE60B1C36),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: Color(0x33FFFFFF)),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: SizedBox(width: 36, height: 36, child: Icon(ikon, color: Colors.white, size: 20)),
    ),
  );
}

class _SagSutun extends StatefulWidget {
  const _SagSutun({super.key, required this.m});
  final Mulk m;
  @override
  State<_SagSutun> createState() => _SagSutunState();
}

class _SagSutunState extends State<_SagSutun> {
  bool _yukleniyor = false;

  Future<void> _analiz() async {
    setState(() => _yukleniyor = true);
    final r = await CevreAnalizi.analiz(widget.m);
    if (!mounted) return;
    setState(() => _yukleniyor = false);
    if (r == null) snack(context, L.t('cevre.hata'));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = widget.m;
    final sonuc = CevreAnalizi.sonuc(m);
    final emsaller = s.bankaEmsalleri(m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 120,
                  child:
                      m.fotolar.isEmpty
                          ? DecoratedBox(
                            decoration: BoxDecoration(gradient: renkGradyan(m.id ?? m.baslik)),
                            child: const Icon(Icons.home_work_outlined, color: Colors.white70, size: 34),
                          )
                          : MulkFoto(m.fotolar.first.ad, onizleme: true),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                m.baslik,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        fiyatMetni(m),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: MR.altin),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: SolukYazi([m.ilce, if (m.m2 > 0) '${m.m2.toStringAsFixed(0)} m²'].join(' · '), boyut: 12),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AltinDugme(L.t('masaustu.detayi_ac'), onTap: () => MasaustuKabuk.git(context, MS.portfoy)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CizgiDugme(
                      L.t('masaustu.yol_tarifi'),
                      onTap:
                          m.enlem == null
                              ? null
                              : () => openUri(
                                context,
                                Uri.https('www.google.com', '/maps/dir/', {
                                  'api': '1',
                                  'destination': '${m.enlem},${m.boylam}',
                                }),
                              ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelBaslik(
                L.t('cevre.baslik'),
                altBosluk: 10,
                sag:
                    _yukleniyor
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: MR.altin),
                        )
                        : InkWell(
                          onTap: _analiz,
                          child: Text(
                            sonuc == null ? L.t('cevre.analiz_et') : L.t('cevre.yenile'),
                            style: const TextStyle(color: MR.altin, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
              ),
              if (sonuc == null)
                SolukYazi(L.t('cevre.aciklama'))
              else
                for (final k in CevreAnalizi.kategoriler)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: _kat[k]!.$1, borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 30,
                          child: Text(
                            '${sonuc[k]?.sayi ?? 0}',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: _kat[k]!.$2),
                          ),
                        ),
                        Expanded(
                          child: Text(CevreAnalizi.ad(k), style: const TextStyle(color: Colors.white, fontSize: 13)),
                        ),
                        if (sonuc[k]?.enYakin != null)
                          Text(
                            L.t('masaustu.en_yakin', {'m': CevreAnalizi.mesafeMetni(sonuc[k]!.enYakin!)}),
                            style: const TextStyle(color: MR.ikincil, fontSize: 11.5),
                          ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Panel(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PanelBaslik(
                  L.t('masaustu.yakindaki_emsaller'),
                  altBosluk: 10,
                  sag: SolukYazi(L.t('masaustu.kapanmis_isler')),
                ),
                Expanded(
                  child:
                      emsaller.isEmpty
                          ? SolukYazi(L.t('masaustu.emsal_yok'))
                          : ListView(
                            children: [
                              for (final e in emsaller)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${e.mulk.baslik} · ${e.comp.areaM2.toStringAsFixed(0)} m²',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                            ),
                                            SolukYazi(
                                              '${L.sayi(e.comp.distanceKm, 1)} km · ${e.mulk.kapanisTarih == null ? '' : fmtDate(e.mulk.kapanisTarih!)}',
                                              boyut: 11.5,
                                            ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            kisaTl(e.comp.price),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                            ),
                                          ),
                                          if (e.comp.areaM2 > 0)
                                            SolukYazi('${L.sayi(e.comp.price / e.comp.areaM2, 0)} ₺/m²', boyut: 11.5),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static const _kat = {
    'okul': (Color(0xFF1E3A6E), Color(0xFF93C5FD)),
    'saglik': (Color(0xFF4A2235), Color(0xFFFDA4AF)),
    'eczane': (Color(0xFF123F3A), Color(0xFF6EE7B7)),
    'market': (Color(0xFF3B3324), Color(0xFFFDE68A)),
    'ulasim': (Color(0xFF2B2A5E), Color(0xFFC4B5FD)),
  };
}
