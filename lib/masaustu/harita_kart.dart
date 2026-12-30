import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../foto.dart';
import '../l10n.dart';
import '../matching.dart' show trContains, trNorm;
import '../models.dart';
import '../screens/customers_screen.dart' show MusteriFormScreen;
import 'ag/ag_motor.dart';
import 'kabuk.dart';
import 'ortak.dart';

/// Bir portföyle bağı olan müşteri. [kaldirilir]: bağ yalnızca haritadan eklendiyse çarpıyla kaldırılabilir.
class MulkMusterisi {
  const MulkMusterisi(this.musteri, this.bag, {this.tarih, this.kaldirilir = false});
  final Musteri musteri;

  /// sahip | randevu | ilgi
  final String bag;
  final DateTime? tarih;
  final bool kaldirilir;
}

/// Portföyün müşterileri: önce mal sahibi, sonra yaklaşan randevusu olanlar (yakın olan önce), sonra ilgilenenler.
/// Bu bilgisayarda görünmeyen (yetki) müşteriler sayılmaz.
List<MulkMusterisi> mulkMusterileri(AppState s, Mulk m, {DateTime? simdi}) {
  final t = simdi ?? DateTime.now();
  final l = <int, MulkMusterisi>{};
  void ekle(int? id, String bag, {DateTime? tarih, bool kaldirilir = false}) {
    if (id == null || l.containsKey(id)) return;
    final k = s.musteriById(id);
    if (k != null) l[id] = MulkMusterisi(k, bag, tarih: tarih, kaldirilir: kaldirilir);
  }

  ekle(m.sahipMusteriId, 'sahip');
  final r = [for (final r in s.randevular) if (r.mulkId == m.id && r.musteriId != null) r];
  for (final x in r.where((x) => x.bitis.isAfter(t)).toList()..sort((a, b) => a.baslangic.compareTo(b.baslangic))) {
    ekle(x.musteriId, 'randevu', tarih: x.baslangic);
  }
  for (final x in r) {
    ekle(x.musteriId, 'ilgi');
  }
  for (final e in (s.mulkIlgi[m.id] ?? const <int, bool>{}).entries) {
    ekle(e.key, 'ilgi', kaldirilir: e.value);
  }
  return l.values.toList();
}

String _kisaFiyat(Mulk m) {
  final f = kisaTl(m.fiyat).replaceAll(' ₺', '');
  return m.islem == 'kiralik' ? '$f/${L.t('masaustu.ay_kisa')}' : f;
}

Color _renk(Mulk m) =>
    m.kapandi ? const Color(0xFF64748B) : (m.islem == 'kiralik' ? const Color(0xFFE0457B) : renkTek(m.id ?? m.baslik));

class _Foto extends StatelessWidget {
  const _Foto(this.m, this.boyut);
  final Mulk m;
  final double boyut;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(boyut * 0.18),
    child: SizedBox(
      width: boyut,
      height: boyut,
      child:
          m.fotolar.isEmpty
              ? DecoratedBox(
                decoration: BoxDecoration(gradient: renkGradyan(m.id ?? m.baslik)),
                child: Icon(Icons.home_work_outlined, color: Colors.white, size: boyut * 0.5),
              )
              : MulkFoto(m.fotolar.first.ad, onizleme: true),
    ),
  );
}

class _Sayi extends StatelessWidget {
  const _Sayi(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(color: MR.lacivert, borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.person_rounded, size: 11, color: MR.altinAcik),
        const SizedBox(width: 2),
        Text('$n', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: MR.altinAcik)),
      ],
    ),
  );
}

/// Portföylerin haritadaki işaretleri. Yer varsa her portföy fareyi beklemeden küçük kart olarak görünür;
/// üst üste binecekse ya da harita uzaksa fiyat etiketine, o da sığmazsa ev simgesine kısalır.
/// Hiçbir portföy işaretsiz kalmaz.
class MulkIsaretleri extends StatelessWidget {
  const MulkIsaretleri({
    super.key,
    required this.mulkler,
    required this.musteriler,
    required this.secili,
    required this.acik,
    required this.onTap,
    required this.onUzerinde,
  });
  final List<Mulk> mulkler;
  final Map<int, int> musteriler;
  final int? secili, acik;
  final ValueChanged<Mulk> onTap;
  final void Function(Mulk m, bool uzerinde) onUzerinde;

  static const kart = Size(184, 52), etiket = Size(118, 30), simge = 26.0;
  static const kartYakinlik = 12.5;

  /// İşaretlerin boyu: 2 küçük kart, 1 fiyat etiketi, 0 yalnızca ev simgesi. Büyüyen işaret başka hiçbir
  /// portföyün simgesini örtmez. [sirali]: öncelikli olan önce. [kartli]: harita yeterince yakın mı.
  @visibleForTesting
  static Map<int, int> boylar(List<(int, Offset)> sirali, {bool kartli = true, int? secili}) {
    final alan = {for (final (id, o) in sirali) id: Rect.fromCenter(center: o, width: simge, height: simge)};
    final boy = {for (final (id, _) in sirali) id: 0};
    for (final (b, olcu) in [if (kartli) (2, kart), (1, etiket)]) {
      for (final (id, o) in sirali) {
        if (boy[id] != 0) continue;
        final r = Rect.fromCenter(center: o, width: olcu.width + 6, height: olcu.height + 6);
        final cakisir = alan.entries.any((e) => e.key != id && e.value.overlaps(r));
        // Seçili portföyün fiyatı her durumda okunur; en üste çizilir.
        if (cakisir && !(b == 1 && id == secili)) continue;
        alan[id] = r;
        boy[id] = b;
      }
    }
    return boy;
  }

  @override
  Widget build(BuildContext context) {
    final cam = MapCamera.of(context);
    final gorunen = Rect.fromLTWH(-100, -40, cam.size.x + 200, cam.size.y + 80);
    final l = <(Mulk, Offset)>[];
    for (final m in mulkler) {
      final p = cam.latLngToScreenPoint(LatLng(m.enlem!, m.boylam!));
      final o = Offset(p.x, p.y);
      if (gorunen.contains(o)) l.add((m, o));
    }
    // Seçili ve müşterisi olan portföyler kartı önce alır.
    int oncelik(Mulk m) => m.id == secili ? 0 : ((musteriler[m.id] ?? 0) > 0 ? 1 : 2);
    l.sort((a, b) => oncelik(a.$1).compareTo(oncelik(b.$1)));
    // Büyük kartı açık olanın bilgisi zaten görünüyor: noktasında etiket yeter.
    final boy = boylar([for (final (m, o) in l) if (m.id != acik) (m.id!, o)], kartli: cam.zoom >= kartYakinlik, secili: secili);
    return MarkerLayer(
      markers: [
        for (final (m, _) in l.reversed)
          Marker(
            point: LatLng(m.enlem!, m.boylam!),
            width: kart.width,
            height: kart.height,
            child: Center(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => onUzerinde(m, true),
                onExit: (_) => onUzerinde(m, false),
                child: GestureDetector(
                  onTap: () => onTap(m),
                  child: _isaret(m, boy[m.id] ?? 1),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _isaret(Mulk m, int boy) {
    final sec = m.id == secili, n = musteriler[m.id] ?? 0;
    const golge = [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3))];
    if (boy == 0) {
      return Container(
        key: ValueKey('simge-${m.id}'),
        width: simge,
        height: simge,
        decoration: BoxDecoration(
          color: _renk(m),
          shape: BoxShape.circle,
          border: Border.all(color: n > 0 ? MR.altinAcik : Colors.white70, width: 2),
          boxShadow: golge,
        ),
        child: const Icon(Icons.home_rounded, size: 14, color: Colors.white),
      );
    }
    if (boy == 1) {
      return Container(
        key: ValueKey('etiket-${m.id}'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: sec ? MR.altin : _renk(m),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: sec ? Colors.white : Colors.white24, width: sec ? 2 : 1),
          boxShadow: golge,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.home_rounded, size: 14, color: sec ? MR.lacivert : Colors.white),
            const SizedBox(width: 3),
            Text(
              _kisaFiyat(m),
              maxLines: 1,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: sec ? MR.lacivert : Colors.white),
            ),
            if (n > 0) ...[const SizedBox(width: 5), _Sayi(n)],
          ],
        ),
      );
    }
    return Container(
      key: ValueKey('kart-${m.id}'),
      width: kart.width,
      height: kart.height,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xF20B1C36),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sec ? MR.altin : _renk(m), width: 2),
        boxShadow: golge,
      ),
      child: Row(
        children: [
          _Foto(m, 38),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _kisaFiyat(m),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: MR.altinAcik),
                      ),
                    ),
                    if (n > 0) _Sayi(n),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  m.baslik,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Haritadaki müşteri: baş harfleri ve ne olduğunu gösteren küçük simge (aradığı bölge ya da adresi).
class MusteriIsareti extends StatelessWidget {
  const MusteriIsareti({super.key, required this.k, required this.tur, required this.onTap});
  final Musteri k;
  final String tur;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: '${k.ad} · ${L.t('harita.$tur')}',
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              child: Avatar(k.ad, boyut: 30, anahtar: k.id),
            ),
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(shape: BoxShape.circle, color: MR.lacivert),
                child: Icon(tur == 'adres' ? Icons.home_rounded : Icons.search_rounded, size: 11, color: MR.altinAcik),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Kartı haritadaki noktanın üstünde tutar; harita kaydırılınca birlikte gider. Üstte yer yoksa alta
/// geçer, kenara gelince içeri kayar. Nokta ekrandan çıkınca kart gizlenir.
class NoktaKarti extends StatelessWidget {
  const NoktaKarti({super.key, required this.harita, required this.nokta, required this.bosluk, required this.child});
  final MapController harita;
  final LatLng nokta;

  /// Noktadaki işaretin yarı yüksekliği.
  final double bosluk;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: StreamBuilder<MapEvent>(
      stream: harita.mapEventStream,
      builder: (context, _) {
        final p = harita.camera.latLngToScreenPoint(nokta);
        final o = Offset(p.x, p.y);
        final alan = harita.camera.size;
        if (!Rect.fromLTWH(0, 0, alan.x, alan.y).contains(o)) return const SizedBox.shrink();
        return CustomMultiChildLayout(
          delegate: _KartYeri(o, bosluk),
          children: [
            LayoutId(
              id: 'ok',
              child: Transform.rotate(angle: pi / 4, child: Container(width: 14, height: 14, color: _kartKenar)),
            ),
            LayoutId(id: 'kart', child: child),
          ],
        );
      },
    ),
  );
}

const _kartKenar = Color(0xFF8A7340);

class _KartYeri extends MultiChildLayoutDelegate {
  _KartYeri(this.o, this.bosluk);
  final Offset o;
  final double bosluk;

  @override
  void performLayout(Size size) {
    const kenar = 10.0, ara = 10.0;
    final k = layoutChild('kart', BoxConstraints.loose(Size(size.width - 2 * kenar, size.height - 2 * kenar)));
    final a = layoutChild('ok', BoxConstraints.loose(size));
    final x = (o.dx - k.width / 2).clamp(kenar, max(kenar, size.width - k.width - kenar)).toDouble();
    final ust = o.dy - bosluk - ara - k.height;
    final alt = o.dy + bosluk + ara;
    // Üstte de altta da tam sığmıyorsa daha geniş olan tarafa, ekrandan taşmadan.
    final yukari = ust >= kenar || o.dy > size.height / 2;
    final y = (yukari ? ust : alt).clamp(kenar, max(kenar, size.height - k.height - kenar)).toDouble();
    positionChild('kart', Offset(x, y));
    positionChild(
      'ok',
      Offset(
        (o.dx - a.width / 2).clamp(x + 14, max(x + 14, x + k.width - 14 - a.width)).toDouble(),
        (yukari ? y + k.height : y) - a.height / 2,
      ),
    );
  }

  @override
  bool shouldRelayout(_KartYeri e) => e.o != o || e.bosluk != bosluk;
}

class _Kutu extends StatelessWidget {
  const _Kutu({required this.genislik, required this.child});
  final double genislik;
  final Widget child;
  @override
  Widget build(BuildContext context) => GestureDetector(
    // Karta tıklamak altındaki haritaya tıklamak sayılmaz.
    behavior: HitTestBehavior.opaque,
    onTap: () {},
    child: Container(
      width: genislik,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1C36),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kartKenar, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: child,
    ),
  );
}

class _Carpi extends StatelessWidget {
  const _Carpi(this.onTap, {this.ipucu});
  final VoidCallback onTap;
  final String? ipucu;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: ipucu ?? L.t('veri.kapat'),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: const Padding(padding: EdgeInsets.all(3), child: Icon(Icons.close_rounded, size: 17, color: MR.soluk)),
    ),
  );
}

class _MulkBaslik extends StatelessWidget {
  const _MulkBaslik(this.m, {this.onKapat});
  final Mulk m;
  final VoidCallback? onKapat;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Foto(m, 66),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              m.baslik,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 2),
            Text(fiyatMetni(m), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: MR.altin)),
            const SizedBox(height: 2),
            SolukYazi(
              [
                if (m.ilce.isNotEmpty) m.ilce,
                if (m.m2 > 0) '${m.m2.toStringAsFixed(0)} m²',
              ].join(' · '),
              boyut: 11.5,
            ),
          ],
        ),
      ),
      if (onKapat != null) _Carpi(onKapat!),
    ],
  );
}

/// Fare üzerine gelince: portföyün özeti ve müşterilerinin baş harfleri.
class MulkOzetKarti extends StatelessWidget {
  const MulkOzetKarti(this.m, {super.key});
  final Mulk m;
  @override
  Widget build(BuildContext context) {
    final l = mulkMusterileri(context.watch<AppState>(), m);
    return _Kutu(
      genislik: 270,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MulkBaslik(m),
          if (l.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (final k in l.take(4))
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Avatar(k.musteri.ad, boyut: 24, anahtar: k.musteri.id),
                  ),
                const SizedBox(width: 4),
                SolukYazi(L.t('harita.n_musteri', {'n': l.length}), boyut: 11.5),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Tıklayınca açılan kart: portföy, müşterileri ve müşteri ekleme.
class MulkBilgiKarti extends StatelessWidget {
  const MulkBilgiKarti(this.m, {super.key, required this.onKapat});
  final Mulk m;
  final VoidCallback onKapat;
  static const enCok = 3;

  Future<void> _ekle(BuildContext context, AppState s, List<MulkMusterisi> l) async {
    final id = await musteriSec(context, haric: {for (final k in l) k.musteri.id!});
    if (id != null) await s.ilgiEkle(id, m);
  }

  (String, Color) _bag(MulkMusterisi k) => switch (k.bag) {
    'sahip' => (L.t('portfolio.mulk_sahibi'), MR.altinAcik),
    'randevu' => (L.t('harita.randevu', {'tarih': DateFormat('d MMM', L.intlYerel).format(k.tarih!)}), const Color(0xFF6EE7B7)),
    _ => (L.t('customers.ilgi'), const Color(0xFF93C5FD)),
  };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final l = mulkMusterileri(s, m);
    return _Kutu(
      genislik: 310,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MulkBaslik(m, onKapat: onKapat),
          const Divider(height: 18, color: Color(0x1FFFFFFF)),
          Row(
            children: [
              Text(
                L.t('main.musteriler'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(width: 6),
              if (l.isNotEmpty) SolukYazi('${l.length}', boyut: 11.5),
            ],
          ),
          const SizedBox(height: 6),
          if (l.isEmpty) SolukYazi(L.t('harita.musteri_yok'), boyut: 12),
          for (final k in l.take(enCok))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => musteriyeGit(context, k.musteri),
                      child: Row(
                        children: [
                          Avatar(k.musteri.ad, boyut: 26, anahtar: k.musteri.id),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              k.musteri.ad,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Rozet(_bag(k).$1, _bag(k).$2.withValues(alpha: 0.16), _bag(k).$2),
                  if (k.kaldirilir)
                    _Carpi(() => s.ilgiKaldir(k.musteri.id!, m.id!), ipucu: L.t('profil.foto_kaldir')),
                ],
              ),
            ),
          if (l.length > enCok)
            InkWell(
              onTap: () => mulkeGit(context, m),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: SolukYazi(L.t('harita.daha', {'n': l.length - enCok}), boyut: 11.5),
              ),
            ),
          const SizedBox(height: 10),
          AltinDugme(
            L.t('customers.musteri_ekle'),
            ikon: Icons.person_add_alt_1_rounded,
            yukseklik: 36,
            onTap: () => _ekle(context, s, l),
          ),
          const SizedBox(height: 6),
          CizgiDugme(L.t('masaustu.detayi_ac'), yukseklik: 34, onTap: () => mulkeGit(context, m)),
        ],
      ),
    );
  }
}

void mulkeGit(BuildContext context, Mulk m) {
  MasaustuSecim.mulk.value = m.id;
  MasaustuKabuk.git(context, MS.portfoy);
}

void musteriyeGit(BuildContext context, Musteri k) {
  MasaustuSecim.musteri.value = k.id;
  MasaustuKabuk.git(context, MS.musteriler);
}

/// Haritadaki müşteri işaretine tıklayınca.
class MusteriKonumKarti extends StatelessWidget {
  const MusteriKonumKarti({super.key, required this.k, required this.konum, required this.onKapat});
  final Musteri k;
  final MusteriKonumu konum;
  final VoidCallback onKapat;
  @override
  Widget build(BuildContext context) => _Kutu(
    genislik: 260,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Avatar(k.ad, boyut: 36, anahtar: k.id),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    k.ad,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 2),
                  SolukYazi([L.t('harita.${konum.tur}'), if (konum.yer.isNotEmpty) konum.yer].join(' · '), boyut: 11.5),
                ],
              ),
            ),
            _Carpi(onKapat),
          ],
        ),
        const SizedBox(height: 10),
        AltinDugme(L.t('masaustu.detayi_ac'), yukseklik: 36, onTap: () => musteriyeGit(context, k)),
        const SizedBox(height: 6),
        CizgiDugme(
          L.t('harita.isareti_kaldir'),
          yukseklik: 34,
          onTap: () async {
            await AgMotor.ornek.konumSil(konum.id);
            onKapat();
          },
        ),
      ],
    ),
  );
}

/// Boş bir noktaya tıklayınca: yeni portföy, kayıtlı portföyü yerleştir, müşteri ata.
class BosNoktaKarti extends StatelessWidget {
  const BosNoktaKarti({
    super.key,
    required this.baslik,
    required this.onKapat,
    required this.onYeniMulk,
    required this.onYerlestir,
    required this.onMusteri,
  });
  final String baslik;
  final VoidCallback onKapat, onYeniMulk, onYerlestir, onMusteri;

  @override
  Widget build(BuildContext context) {
    Widget satir(IconData i, String ad, VoidCallback f) => InkWell(
      onTap: f,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(
          children: [
            Icon(i, size: 19, color: MR.altin),
            const SizedBox(width: 10),
            Expanded(
              child: Text(ad, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
    return _Kutu(
      genislik: 280,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox(width: 6),
              Expanded(child: SolukYazi(baslik, kalin: true)),
              _Carpi(onKapat),
            ],
          ),
          const SizedBox(height: 4),
          satir(Icons.add_home_outlined, L.t('harita.portfoy_ekle'), onYeniMulk),
          satir(Icons.push_pin_outlined, L.t('harita.yerlestir'), onYerlestir),
          satir(Icons.person_pin_circle_outlined, L.t('harita.musteri_ata'), onMusteri),
        ],
      ),
    );
  }
}

/// Aramalı seçim penceresi.
class _Sec<T> extends StatefulWidget {
  const _Sec({required this.baslik, required this.liste, required this.metin, required this.satir, this.yeni});
  final String baslik;
  final List<T> liste;
  final String Function(T) metin;
  final Widget Function(T, VoidCallback) satir;
  final (String, Future<T?> Function())? yeni;
  @override
  State<_Sec<T>> createState() => _SecState<T>();
}

class _SecState<T> extends State<_Sec<T>> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final l = [for (final e in widget.liste) if (_q.isEmpty || trContains(widget.metin(e), _q)) e];
    return AlertDialog(
      title: Text(widget.baslik),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(hintText: L.t('customers.ara'), prefixIcon: const Icon(Icons.search_rounded)),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child:
                  l.isEmpty
                      ? Center(child: Text(L.t('masaustu.bulunamadi')))
                      : ListView.builder(
                        itemCount: l.length,
                        itemBuilder: (c, i) => widget.satir(l[i], () => Navigator.pop(context, l[i])),
                      ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(L.t('ofis.vazgec'))),
        if (widget.yeni case (final ad, final f))
          FilledButton.icon(
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(ad),
            onPressed: () async {
              final y = await f();
              if (y != null && context.mounted) Navigator.pop(context, y);
            },
          ),
      ],
    );
  }
}

/// Kayıtlı ya da yeni müşteri seçtirir; numarasını döner.
Future<int?> musteriSec(BuildContext context, {Set<int> haric = const {}}) async {
  final s = context.read<AppState>();
  final k = await showDialog<Musteri>(
    context: context,
    builder:
        (ctx) => _Sec<Musteri>(
          baslik: L.t('harita.musteri_sec'),
          liste: [for (final k in s.musteriler) if (!haric.contains(k.id)) k],
          metin: (k) => '${k.ad} ${k.telefon}',
          satir:
              (k, sec) => ListTile(
                leading: Avatar(k.ad, boyut: 34, anahtar: k.id),
                title: Text(k.ad),
                subtitle: Text(musteriTurleri[k.tur] ?? ''),
                onTap: sec,
              ),
          yeni: (
            L.t('customers.yeni_musteri'),
            () async {
              final once = {for (final k in s.musteriler) k.id};
              await masaustuAc(ctx, const MusteriFormScreen());
              for (final k in s.musteriler) {
                if (!once.contains(k.id)) return k;
              }
              return null;
            },
          ),
        ),
  );
  return k?.id;
}

/// Kayıtlı portföyü noktaya yerleştirir. Zaten konumu varsa sorar. Yerleştirilen portföyü döner.
Future<Mulk?> mulkYerlestir(BuildContext context, LatLng p, {String il = '', String ilce = ''}) async {
  final s = context.read<AppState>();
  final liste = [...s.mulkler]..sort((a, b) => (a.enlem == null ? 0 : 1).compareTo(b.enlem == null ? 0 : 1));
  final m = await showDialog<Mulk>(
    context: context,
    builder:
        (_) => _Sec<Mulk>(
          baslik: L.t('harita.portfoy_sec'),
          liste: liste,
          metin: (m) => '${m.baslik} ${m.konum} ${m.ada}/${m.parsel}',
          satir:
              (m, sec) => ListTile(
                leading: _Foto(m, 38),
                title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  [fiyatMetni(m), if (m.enlem == null) L.t('harita.konumsuz') else m.konum].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: sec,
              ),
        ),
  );
  if (m == null || !context.mounted) return null;
  if (m.enlem != null) {
    final tamam = await showDialog<bool>(
      context: context,
      builder:
          (c) => AlertDialog(
            title: Text(m.baslik),
            content: Text(L.t('harita.tasinsin')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L.t('ofis.vazgec'))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L.t('harita.tasi'))),
            ],
          ),
    );
    if (tamam != true) return null;
  }
  final y =
      Mulk.fromMap(m.toMap())
        ..enlem = p.latitude
        ..boylam = p.longitude;
  // Yazılı il/ilçe değişmez; yalnızca boşsa haritadan doldurulur.
  if (y.il.isEmpty) y.il = il;
  if (y.ilce.isEmpty) y.ilce = ilce;
  await s.saveMulk(y);
  return y;
}

/// Müşteriyi noktaya atar: ev aradığı bölge ya da kendi adresi.
Future<void> musteriAta(BuildContext context, LatLng p, {String yer = '', String ilce = ''}) async {
  final s = context.read<AppState>();
  final id = await musteriSec(context);
  final k = s.musteriById(id);
  if (k == null || !context.mounted) return;
  // Aynı ilçe için talebi yoksa açılması önerilir: eşleşme o talebe bakıyor.
  final talepOlur =
      ilce.isNotEmpty && k.tur != 'satici' && !s.taleplerOf(k.id!).any((t) => trNorm(t.ilce) == trNorm(ilce));
  var talep = talepOlur;
  final tur = await showDialog<String>(
    context: context,
    builder:
        (c) => StatefulBuilder(
          builder:
              (c, yenile) => AlertDialog(
                title: Text(k.ad),
                content: SizedBox(
                  width: 380,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        key: const ValueKey('konum-arama'),
                        leading: const Icon(Icons.search_rounded),
                        title: Text(L.t('harita.arama')),
                        subtitle: yer.isEmpty ? null : Text(yer),
                        onTap: () => Navigator.pop(c, 'arama'),
                      ),
                      if (talepOlur)
                        CheckboxListTile(
                          value: talep,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(L.t('harita.talep_ac', {'ilce': ilce})),
                          onChanged: (v) => yenile(() => talep = v ?? false),
                        ),
                      const Divider(),
                      ListTile(
                        key: const ValueKey('konum-adres'),
                        leading: const Icon(Icons.home_rounded),
                        title: Text(L.t('harita.adres')),
                        onTap: () => Navigator.pop(c, 'adres'),
                      ),
                    ],
                  ),
                ),
              ),
        ),
  );
  if (tur == null) return;
  await AgMotor.ornek.konumKaydet(k.id!, tur, p.latitude, p.longitude, yer);
  if (tur == 'arama' && talep) {
    await s.saveTalep(Talep(musteriId: k.id!, islem: k.tur == 'kiraci' ? 'kiralik' : 'satilik', ilce: ilce));
  }
}
