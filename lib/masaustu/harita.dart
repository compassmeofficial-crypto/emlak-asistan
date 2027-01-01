import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../cevre.dart';
import '../bolge_karnesi.dart';
import '../arazi_uc.dart';
import '../cevre_analizi.dart';
import '../il_merkezleri.dart';
import '../kfe_yukle.dart' show ilceYukle;
import '../ilce_bul.dart';
import '../foto.dart';
import '../kesif.dart';
import '../l10n.dart';
import '../matching.dart';
import '../models.dart';
import '../screens/devlet_karti.dart';
import '../screens/portfolio_screen.dart' show MulkFormScreen;
import '../turkiye_uc.dart';
import '../widgets.dart';
import 'ag/ag_motor.dart';
import 'harita_kart.dart';
import 'kabuk.dart';
import 'ortak.dart';

/// OSM sokak haritasını koyu temaya çeviren renk matrisi (ters çevir + mavi ton).
const _gece = ColorFilter.matrix(<double>[
  -0.55, -0.25, -0.05, 0, 205, //
  -0.25, -0.50, -0.05, 0, 210, //
  -0.20, -0.25, -0.30, 0, 225, //
  0, 0, 0, 1, 0,
]);

/// Bölge karnesi, telefondakinin aynısı: ayrı sayfada, okunur genişlikte.
Future<void> karneAc(BuildContext context, double enlem, double boylam, String yer) => masaustuAc(
  context,
  Scaffold(
    appBar: AppBar(title: Text(yer)),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: KarneKarti(enlem: enlem, boylam: boylam, yer: yer, ucBoyut: true),
        ),
      ),
    ),
  ),
);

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
  int _uyduHata = 0;

  // ArcGIS anahtarı derlemede GitHub Secret'tan gelir (--dart-define).
  // Boşsa uydu düğmesi gizlenir.
  static const _arcgisAnahtar = String.fromEnvironment('ARCGIS_API_KEY');
  bool _cevre = true;
  String _filtre = 'tumu';

  /// Haritaya atanmış müşteriler de görünsün mü.
  bool _musteriler = true;

  /// Kartı açık olan portföy, fare altındaki portföy ve kartı açık olan müşteri konumu.
  int? _acik, _uzerinde, _acikKonum;

  /// Soldaki harita 3D mi.
  bool _uc = false;

  /// 3D haritanın uçtuğu nokta; yoksa seçili mülk.
  LatLng? _ucYer;

  /// Seçili noktayı 3D haritada gösterir.
  void _ucGoster() => setState(() {
    _uc = true;
    _ucYer = _nokta;
  });

  /// 3D haritada tıklanan mülk ya da boş yer sağ sütunda açılır.
  Widget _ucHarita(Mulk? m) {
    final y = _ucYer;
    return TurkiyeUcEkrani(
      enlem: y?.latitude ?? m?.enlem,
      boylam: y?.longitude ?? m?.boylam,
      yer: y == null ? m?.baslik : (_yer?.metin ?? L.t('uc.turkiye')),
      nokta: _nokta == null ? null : (_nokta!.latitude, _nokta!.longitude),
      fare: true,
      onMulk: _git,
      onNokta: (e, b) => _noktaSec(LatLng(e, b)),
      eylemler: [
        IconButton(
          tooltip: L.t('uc.tam_ekran'),
          icon: const Icon(Icons.fullscreen_rounded),
          onPressed:
              () => masaustuAc(
                context,
                _TamEkranUc(
                  merkez: y ?? (m?.enlem == null ? null : LatLng(m!.enlem!, m.boylam!)),
                  yer: y == null ? m?.baslik : _yer?.metin,
                  onMulk: _git,
                ),
              ),
        ),
      ],
    );
  }

  void _kartKapat() => setState(() => _acik = _acikKonum = _nokta = null);

  /// Kart açıkken haritaya tıklamak onu kapatır; kart yoksa nokta seçilir.
  void _haritaTiklandi(LatLng p) {
    if (_acik != null || _acikKonum != null) return _kartKapat();
    _noktaSec(p);
  }

  /// Haritada boş bir yere tıklanınca seçilen nokta (telefondaki bölge analizi gibi).
  LatLng? _nokta;
  IlceYeri? _yer;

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

  void _noktaSec(LatLng p) {
    if (!_turkiye.contains(p)) {
      snack(context, L.t('map.veri_yalnizca_turkiye_icindeki_nok'));
      return;
    }
    setState(() {
      _nokta = p;
      _yer = null;
    });
    ilceYukle().then((v) {
      if (!mounted || _nokta != p) return;
      setState(() => _yer = v.bul(p.latitude, p.longitude));
    }).catchError((Object _) {});
  }

  static final _turkiye = LatLngBounds(const LatLng(35.7, 25.6), const LatLng(42.3, 44.9));

  void _git(Mulk m) {
    setState(() {
      _nokta = _ucYer = _acikKonum = _uzerinde = null;
      _acik = m.id;
    });
    // Dinleyici (_disSecim) haritayı portföye götürür; zaten seçiliyse harita yerinde kalır.
    MasaustuSecim.mulk.value = m.id;
  }

  /// Haritanın üstündeki tek kart: açık portföy, müşteri, boş nokta ya da fare altındaki portföyün özeti.
  Widget? _kart(AppState s, List<Mulk> konumlu, List<(Musteri, MusteriKonumu)> kisiler) {
    final n = _nokta;
    if (n != null) {
      final yer = _yer;
      return NoktaKarti(
        harita: _harita,
        nokta: n,
        bosluk: 36,
        child: BosNoktaKarti(
          baslik: yer?.metin ?? '${n.latitude.toStringAsFixed(5)}, ${n.longitude.toStringAsFixed(5)}',
          onKapat: _kartKapat,
          onYeniMulk:
              () => masaustuAc(
                context,
                MulkFormScreen(
                  mulk: Mulk(
                    il: yer?.il ?? enYakinIl(n.latitude, n.longitude),
                    ilce: yer?.ilce ?? '',
                    enlem: n.latitude,
                    boylam: n.longitude,
                  ),
                ),
              ),
          onYerlestir: () async {
            final m = await mulkYerlestir(context, n, il: yer?.il ?? '', ilce: yer?.ilce ?? '');
            if (m != null && mounted) _git(m);
          },
          onMusteri: () async {
            await musteriAta(context, n, yer: yer?.metin ?? '', ilce: yer?.ilce ?? '');
            if (mounted) _kartKapat();
          },
        ),
      );
    }
    for (final (k, x) in kisiler) {
      if (x.id != _acikKonum || !_musteriler) continue;
      return NoktaKarti(
        harita: _harita,
        nokta: LatLng(x.enlem, x.boylam),
        bosluk: 20,
        child: MusteriKonumKarti(k: k, konum: x, onKapat: _kartKapat),
      );
    }
    for (final m in konumlu) {
      if (m.id != (_acik ?? _uzerinde)) continue;
      final p = LatLng(m.enlem!, m.boylam!);
      if (_acik != null) {
        return NoktaKarti(harita: _harita, nokta: p, bosluk: 16, child: MulkBilgiKarti(m, onKapat: _kartKapat));
      }
      // Özet fareyi kendine çekmesin: işaretten çıkılmış sayılıp yanıp sönerdi.
      return NoktaKarti(harita: _harita, nokta: p, bosluk: 28, child: IgnorePointer(child: MulkOzetKarti(m)));
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final ag = context.watch<AgMotor>();
    final kisiler = [
      for (final x in ag.musteriKonumlari)
        if (s.musteriById(x.musteri) case final k?) (k, x),
    ];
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
        final kart = _kart(s, konumlu, kisiler);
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
                        _disSecim(); // zaten seçiliyse de haritayı oraya götür
                      }
                    },
                  ),
                ),
                CizgiDugme(
                  L.t(_uc ? 'uc.duz_harita' : 'uc.harita'),
                  ikon: _uc ? Icons.map_outlined : Icons.view_in_ar_rounded,
                  onTap: () => setState(() {
                    _uc = !_uc;
                    _acik = _acikKonum = null;
                    _ucYer = _nokta;
                  }),
                ),
                if (_arcgisAnahtar.isNotEmpty && !_uc)
                  CizgiDugme(
                    _uydu ? L.t('masaustu.sokak') : L.t('masaustu.uydu'),
                    onTap: () => setState(() {
                      _uydu = !_uydu;
                      _uyduHata = 0;
                    }),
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
                      child: _uc ? _ucHarita(secili) : Stack(
                        children: [
                          FlutterMap(
                            mapController: _harita,
                            options: MapOptions(
                              initialCenter: _nokta ?? merkez,
                              initialZoom: konumlu.isEmpty ? 6 : 13,
                              minZoom: 5,
                              backgroundColor: const Color(0xFF0A1A30),
                              onTap: (_, p) => _haritaTiklandi(p),
                            ),
                            children: [
                              _uydu
                                  ? TileLayer(
                                    // ArcGIS Location Platform (anahtarlı).
                                    urlTemplate:
                                        'https://ibasemaps-api.arcgis.com/arcgis/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}?token=$_arcgisAnahtar',
                                    userAgentPackageName: 'com.compasspro.app',
                                    maxNativeZoom: 18,
                                    // Anahtar geçersizse normal haritaya dön.
                                    errorTileCallback: (_, __, ___) {
                                      if (!_uydu || ++_uyduHata < 5 || !mounted) return;
                                      setState(() => _uydu = false);
                                    },
                                  )
                                  : ColorFiltered(
                                    colorFilter: _gece,
                                    child: TileLayer(
                                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                      userAgentPackageName: 'com.compasspro.app',
                                      maxNativeZoom: 19,
                                    ),
                                  ),
                              if (_cevre && _nokta == null && secili?.enlem != null)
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
                              MulkIsaretleri(
                                mulkler: konumlu,
                                musteriler: {for (final m in konumlu) m.id!: mulkMusterileri(s, m).length},
                                secili: _nokta == null ? secili?.id : null,
                                acik: _acik,
                                onTap: _git,
                                onUzerinde: (m, u) => setState(() => _uzerinde = u ? m.id : null),
                              ),
                              MarkerLayer(
                                markers: [
                                  if (_musteriler)
                                    for (final (k, x) in kisiler)
                                      Marker(
                                        point: LatLng(x.enlem, x.boylam),
                                        width: 44,
                                        height: 44,
                                        child: MusteriIsareti(
                                          k: k,
                                          tur: x.tur,
                                          onTap: () => setState(() {
                                            _acik = _nokta = null;
                                            _acikKonum = x.id;
                                          }),
                                        ),
                                      ),
                                  if (_nokta != null)
                                    Marker(
                                      point: _nokta!,
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.topCenter,
                                      child: const Icon(Icons.location_on, color: MR.altin, size: 40),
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
                                        L.t('main.musteriler'),
                                        secili: _musteriler,
                                        onTap: () => setState(() => _musteriler = !_musteriler),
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
                          if (kart != null) kart,
                          if (konumlu.isEmpty && kart == null)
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
                        _nokta != null
                            ? _NoktaPaneli(
                              key: ValueKey(_nokta),
                              nokta: _nokta!,
                              yer: _yer,
                              onKapat: () => setState(() => _nokta = null),
                              onUc: _ucGoster,
                            )
                            : secili == null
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
              if (m.enlem != null && m.boylam != null) ...[
                const SizedBox(height: 8),
                CizgiDugme(
                  L.t('karne.baslik'),
                  ikon: Icons.fact_check_outlined,
                  onTap: () => karneAc(context, m.enlem!, m.boylam!, [m.ilce, m.il].where((x) => x.isNotEmpty).join(', ')),
                ),
              ],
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

/// Haritada seçilen noktanın bölge analizi: konum, TCMB fiyat tahmini, yakındaki emsaller ve
/// portföy. Telefondaki haritanın masaüstü karşılığı.
class _NoktaPaneli extends StatefulWidget {
  const _NoktaPaneli({super.key, required this.nokta, required this.yer, required this.onKapat, required this.onUc});
  final LatLng nokta;
  final IlceYeri? yer;
  final VoidCallback onKapat;

  /// Ufak maket tıklanınca.
  final VoidCallback onUc;
  @override
  State<_NoktaPaneli> createState() => _NoktaPaneliState();
}

class _NoktaPaneliState extends State<_NoktaPaneli> {
  String _tur = 'daire';
  String _islem = 'satilik';
  String? _ilSecim;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = widget.nokta;
    final koord = '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
    final il = _ilSecim ?? widget.yer?.il ?? enYakinIl(p.latitude, p.longitude);
    final o = Cevre.analiz(lat: p.latitude, lon: p.longitude, tur: _tur, islem: _islem, m2: 0, pool: s.mulkler);
    Widget secim(String deger, String etiket, String grup) {
      final secili = (grup == 'tur' ? _tur : _islem) == deger;
      return Padding(
        padding: const EdgeInsets.only(right: 6, bottom: 6),
        child: Cip(etiket, secili: secili, onTap: () => setState(() => grup == 'tur' ? _tur = deger : _islem = deger)),
      );
    }

    return ListView(
      children: [
        // Noktanın ufak 3D'si: kendiliğinden açılıp döner.
        AraziOnizleme(
          enlem: p.latitude,
          boylam: p.longitude,
          yer: widget.yer?.metin ?? il,
          manzaraVar: true,
          onTap: widget.onUc,
        ),
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.location_on, color: MR.altin, size: 22),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.yer?.metin ?? il,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                  IconButton(
                    tooltip: L.t('veri.kapat'),
                    onPressed: widget.onKapat,
                    icon: const Icon(Icons.close_rounded, color: MR.soluk, size: 20),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(child: SolukYazi(L.t('map.secilen_nokta', {'koord': koord}))),
                  IconButton(
                    tooltip: L.t('map.koordinati_kopyala'),
                    icon: const Icon(Icons.copy_rounded, color: MR.soluk, size: 18),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: koord));
                      if (context.mounted) snack(context, L.t('map.koordinat_kopyalandi'));
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                children: [
                  secim('arsa', L.t('map.arsa'), 'tur'),
                  secim('daire', L.t('map.daire'), 'tur'),
                  secim('isyeri', L.t('map.isyeri'), 'tur'),
                ],
              ),
              Wrap(
                children: [
                  secim('satilik', L.t('map.satilik'), 'islem'),
                  secim('kiralik', L.t('map.kiralik'), 'islem'),
                ],
              ),
              const SizedBox(height: 8),
              CizgiDugme(
                L.t('karne.baslik'),
                ikon: Icons.fact_check_outlined,
                onTap: () => karneAc(context, p.latitude, p.longitude, widget.yer?.metin ?? il),
              ),
              const SizedBox(height: 8),
              AltinDugme(
                L.t('portfolio.yeni_mulk'),
                ikon: Icons.add_home_outlined,
                onTap:
                    () => masaustuAc(
                      context,
                      MulkFormScreen(
                        mulk: Mulk(
                          tur: _tur,
                          islem: _islem,
                          il: il,
                          ilce: widget.yer?.ilce ?? '',
                          enlem: p.latitude,
                          boylam: p.longitude,
                        ),
                      ),
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        DevletKarti(
          il: il,
          otomatikIl: _ilSecim == null,
          tur: _tur,
          islem: _islem,
          m2: 0,
          onIl: (i) => setState(() => _ilSecim = i),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (o.emsaller.isEmpty)
                Text(
                  L.t('map.bu_cevrede_kapanmis_koordinati_gir'),
                  style: const TextStyle(fontSize: 12, color: MR.soluk, height: 1.35),
                )
              else ...[
                Text(
                  L.t('map.n_emsal_3km', {'n': o.emsaller.length}),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  L.t('map.ortanca_birim', {'tutar': tl(o.medyanBirim!)}),
                  style: const TextStyle(color: MR.altin, fontWeight: FontWeight.w800, fontSize: 15),
                ),
                SolukYazi(L.t('map.aralik', {'min': tl(o.minBirim!), 'max': tl(o.maxBirim!)})),
                if (o.azVeri) SolukYazi(L.t('map.az_veri_3_emsalin_alti'), renk: MR.kirmizi),
              ],
              if (o.aktifler.isNotEmpty) ...[
                const SizedBox(height: 10),
                SolukYazi(L.t('map.yakindaki_aktif_portfoyun'), kalin: true),
                for (final a in o.aktifler.take(6))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            a.mulk.baslik,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 12.5),
                          ),
                        ),
                        SolukYazi('${a.km.toStringAsFixed(1)} km · ${tl(a.mulk.fiyat)}'),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Pencerenin tamamında 3D harita. Boş yere tıklanınca panel sağda, haritanın üstünde açılır.
class _TamEkranUc extends StatefulWidget {
  const _TamEkranUc({required this.merkez, required this.yer, required this.onMulk});
  final LatLng? merkez;
  final String? yer;
  final ValueChanged<Mulk> onMulk;
  @override
  State<_TamEkranUc> createState() => _TamEkranUcState();
}

class _TamEkranUcState extends State<_TamEkranUc> {
  late LatLng? _merkez = widget.merkez;
  LatLng? _nokta;
  IlceYeri? _yer;

  void _sec(double e, double b) {
    final p = LatLng(e, b);
    if (!_MHaritaState._turkiye.contains(p)) {
      snack(context, L.t('map.veri_yalnizca_turkiye_icindeki_nok'));
      return;
    }
    setState(() {
      _nokta = p;
      _yer = null;
    });
    ilceYukle().then((v) {
      if (mounted && _nokta == p) setState(() => _yer = v.bul(e, b));
    }).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final n = _nokta;
    return Stack(
      children: [
        TurkiyeUcEkrani(
          enlem: _merkez?.latitude,
          boylam: _merkez?.longitude,
          yer: widget.yer,
          nokta: n == null ? null : (n.latitude, n.longitude),
          fare: true,
          onMulk: (m) {
            Navigator.pop(context);
            widget.onMulk(m);
          },
          onNokta: _sec,
        ),
        if (n != null)
          Positioned(
            top: 68,
            right: 72,
            bottom: 56,
            width: 360,
            child: Material(
              type: MaterialType.transparency,
              child: _NoktaPaneli(
                key: ValueKey(n),
                nokta: n,
                yer: _yer,
                onKapat: () => setState(() => _nokta = null),
                onUc: () => setState(() => _merkez = n),
              ),
            ),
          ),
      ],
    );
  }
}
