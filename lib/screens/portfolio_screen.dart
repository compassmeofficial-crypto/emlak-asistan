import '../filigran.dart';
import '../foto.dart';
import '../foto_baslik.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../adres.dart';
import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../services/pdf_service.dart';
import '../widgets.dart';
import 'customers_screen.dart';
import 'fiyat_konum_karti.dart';
import 'paywall.dart';
import '../emsal_bank.dart';
import '../ilan_metni.dart';
import '../matching.dart';
import 'valuation_screen.dart';
import 'yatirim_screen.dart';

const _turlar = mulkTurleri;
const _islemler = {'satilik': 'Satılık', 'kiralik': 'Kiralık'};
const _durumlar = {
  'aktif': 'Aktif',
  'satildi': 'Satıldı',
  'kiralandi': 'Kiralandı',
  'pasif': 'Pasif',
};

String _numText(double v) =>
    v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());

/// Portföy sıralama seçenekleri (kod -> menüde görünen ad).
const portfoySiralari = {
  'yeni': 'Önce en yeni',
  'eski': 'Önce en eski',
  'fiyat_art': 'Fiyat: düşükten yükseğe',
  'fiyat_azal': 'Fiyat: yüksekten düşüğe',
  'm2_azal': 'Büyüklük: büyükten küçüğe',
  'yetki': 'Yetkisi önce bitecek',
  'ad': 'Ada göre (A-Z)',
};

/// [liste]yi yerinde sıralar. Aynı değerde olanlar eklenme sırasına (numaraya) göre dizilir.
void mulkleriSirala(List<Mulk> liste, String kod) {
  int numara(Mulk a, Mulk b) => (a.id ?? 0).compareTo(b.id ?? 0);
  int sonra(int c, Mulk a, Mulk b) => c != 0 ? c : numara(a, b);
  switch (kod) {
    case 'eski':
      liste.sort((a, b) => sonra(a.olusturma.compareTo(b.olusturma), a, b));
    case 'fiyat_art':
      liste.sort((a, b) => sonra(a.fiyat.compareTo(b.fiyat), a, b));
    case 'fiyat_azal':
      liste.sort((a, b) => sonra(b.fiyat.compareTo(a.fiyat), a, b));
    case 'm2_azal':
      liste.sort((a, b) => sonra(b.m2.compareTo(a.m2), a, b));
    case 'yetki':
      // Yetki bitişi olmayanlar sona gider.
      liste.sort((a, b) {
        final x = a.yetkiBitis, y = b.yetkiBitis;
        if (x == null && y == null) return numara(a, b);
        if (x == null) return 1;
        if (y == null) return -1;
        return sonra(x.compareTo(y), a, b);
      });
    case 'ad':
      liste.sort((a, b) => sonra(trFold(a.baslik).compareTo(trFold(b.baslik)), a, b));
    default: // 'yeni'
      liste.sort((a, b) => sonra(b.olusturma.compareTo(a.olusturma), b, a));
  }
}

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  String _query = '';
  String _islem = 'hepsi';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final q = _query.trim();
    final list = s.mulkler.where((m) {
      if (_islem != 'hepsi' && m.islem != _islem) return false;
      if (q.isEmpty) return true;
      return trContains('${m.baslik} ${m.konum}', q);
    }).toList();
    final sira = portfoySiralari.containsKey(s.ayar['portfoy_sirala'])
        ? s.ayar['portfoy_sirala']!
        : 'yeni';
    mulkleriSirala(list, sira);

    final izgara = s.ayar['portfoy_gorunum'] == 'izgara';
    void ac(Mulk m) => Navigator.push(
        context, MaterialPageRoute(builder: (_) => MulkDetailScreen(id: m.id!)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Portföy'),
        actions: [
          IconButton(
            tooltip: izgara ? 'Liste görünümü' : 'Izgara görünümü',
            icon: Icon(izgara ? Icons.view_list_rounded : Icons.grid_view_rounded),
            onPressed: () => s.setAyar('portfoy_gorunum', izgara ? 'liste' : 'izgara'),
          ),
        ],
      ),
      // Yalnızca simge: geniş "Mülk ekle" düğmesi satırların fiyatını ve etiketlerini örtüyordu.
      floatingActionButton: FloatingActionButton(
        tooltip: 'Mülk ekle',
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const MulkFormScreen())),
        child: const Icon(Icons.add),
      ),
      // Tüm sayfa tek kaydırmada: üst şerit, arama ve süzgeçler kayıp gider, liste yer kazanır.
      body: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(
            child: FotoBaslik(
              foto: 'photo-1624204386084-dd8c05e32226',
              metin: 'Mülklerin tek yerde, her an elinin altında',
              simge: Icons.apartment_rounded,
              renk: Color(0xFF0FA38A),
              renk2: Color(0xFF3CD3B0),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Başlık veya konum ara',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final e in {'hepsi': 'Hepsi', ..._islemler}.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(e.value),
                                selected: _islem == e.key,
                                onSelected: (_) => setState(() => _islem = e.key),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
              child: Row(
                children: [
                  Text('${list.length} mülk',
                      style: const TextStyle(color: Renk.soluk, fontSize: 12.5)),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: 'Sırala',
                    initialValue: sira,
                    onSelected: (k) => s.setAyar('portfoy_sirala', k),
                    itemBuilder: (_) => [
                      for (final e in portfoySiralari.entries)
                        PopupMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.swap_vert_rounded, size: 18, color: Renk.lacivert),
                        const SizedBox(width: 4),
                        Text(portfoySiralari[sira]!,
                            style: const TextStyle(
                                color: Renk.lacivert, fontWeight: FontWeight.w700, fontSize: 13)),
                        const Icon(Icons.arrow_drop_down, color: Renk.lacivert),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (list.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: BosEkran('Henüz mülk yok.\nSağ alttaki + düğmesiyle ilk mülkünü ekle.'),
            )
          else if (izgara)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 208,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => MulkKutusu(list[i], now: now, onTap: () => ac(list[i])),
                  childCount: list.length,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) => MulkSatiri(list[i], now: now, onTap: () => ac(list[i])),
                  childCount: list.length,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Mülk türüne göre küçük simge (fotoğraf yoksa yer tutucuda görünür).
IconData _turSimgesi(String tur) => switch (anaTur(tur)) {
      'isyeri' => Icons.storefront_outlined,
      'arsa' => Icons.terrain_outlined,
      _ => Icons.apartment_outlined,
    };

/// Listede ve ızgarada ortak küçük resim: ilk fotoğraf, yoksa tür simgesi.
class _Kucuk extends StatelessWidget {
  const _Kucuk(this.m, {this.boyut, this.yukseklik});
  final Mulk m;
  final double? boyut, yukseklik;

  @override
  Widget build(BuildContext context) {
    final fotoVar = m.fotolar.isNotEmpty && FotoDeposu.destekli;
    return SizedBox(
      width: boyut ?? double.infinity,
      height: boyut ?? yukseklik,
      child: Stack(fit: StackFit.expand, children: [
        if (fotoVar)
          MulkFoto(m.fotolar.first.ad, onizleme: true)
        else
          Container(
            color: Renk.notrAcik,
            alignment: Alignment.center,
            child: Icon(_turSimgesi(m.tur), color: Renk.soluk, size: 28),
          ),
        if (m.fotolar.length > 1 && FotoDeposu.destekli)
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration:
                  BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.photo_library_outlined, size: 11, color: Colors.white),
                const SizedBox(width: 3),
                Text('${m.fotolar.length}',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Fiyat satırının sağındaki küçük göstergeler: yetki, video sayısı, durum.
List<Widget> _gostergeler(Mulk m, DateTime now) {
  final bitiyor = m.yetkiBitis != null && m.yetkiBitis!.difference(now).inDays <= 30;
  return [
    if (bitiyor && m.durum == 'aktif')
      const Padding(
        padding: EdgeInsets.only(left: 4),
        child: Hap('Yetki bitiyor', ton: HapTonu.kirmizi),
      ),
    if (m.videolar.isNotEmpty && FotoDeposu.destekli)
      Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.videocam_outlined, size: 16, color: Renk.soluk),
          const SizedBox(width: 2),
          Text('${m.videolar.length}', style: const TextStyle(color: Renk.soluk, fontSize: 12)),
        ]),
      ),
    Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Hap(
          m.kapandi ? (_durumlar[m.durum] ?? m.durum) : (_islemler[m.islem] ?? m.islem),
          ton: m.kapandi ? HapTonu.notr : HapTonu.lacivert),
    ),
  ];
}

String _fiyatMetni(Mulk m) => '${tl(m.fiyat)}${m.islem == 'kiralik' ? ' / ay' : ''}';

/// Liste görünümü: solda küçük resim, sağda başlık, konum, fiyat. Bir ekrana 5-6 mülk sığar.
class MulkSatiri extends StatelessWidget {
  const MulkSatiri(this.m, {super.key, required this.now, required this.onTap});
  final Mulk m;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Kart(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(10), child: _Kucuk(m, boyut: 76)),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 76,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(m.baslik,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Text('${m.konum.isEmpty ? '' : '${m.konum} · '}${m.olcuMetni}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Renk.soluk, fontSize: 12.5)),
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(_fiyatMetni(m), style: Yazi.fiyat.copyWith(fontSize: 17)),
                        ),
                      ),
                      ..._gostergeler(m, now),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Izgara görünümü: üstte resim, altta başlık ve fiyat; iki sütun.
class MulkKutusu extends StatelessWidget {
  const MulkKutusu(this.m, {super.key, required this.now, required this.onTap});
  final Mulk m;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Kart(
      onTap: onTap,
      padding: EdgeInsets.zero,
      margin: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Kucuk(m, yukseklik: 100),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.baslik,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14, height: 1.2)),
                        Text(m.konum.isEmpty ? m.olcuMetni : m.konum,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Renk.soluk, fontSize: 12)),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(_fiyatMetni(m), style: Yazi.fiyat.copyWith(fontSize: 16)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Hap(
                            m.kapandi
                                ? (_durumlar[m.durum] ?? m.durum)
                                : (_islemler[m.islem] ?? m.islem),
                            ton: m.kapandi ? HapTonu.notr : HapTonu.lacivert),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MulkDetailScreen extends StatelessWidget {
  const MulkDetailScreen({super.key, required this.id});
  final int id;

  Future<void> _pdf(BuildContext context, AppState s, Mulk m) async {
    try {
      final b = await PdfService.propertyPdfBytes(
        mulk: m,
        danisman: s.adSoyad,
        ofis: s.ofis,
        telefon: s.telefon,
        imza: !s.isPro,
      );
      await PdfService.shareBytes(b, 'Sunum - ${m.baslik}', text: m.baslik);
    } catch (e) {
      if (context.mounted) snack(context, 'PDF oluşturulamadı: $e');
    }
  }

  Future<void> _metin(BuildContext context, AppState s, Mulk m) async {
    try {
      final t = IlanMetni.olustur(m,
          danisman: s.adSoyad, ofis: s.ofis, telefon: s.telefon, imza: !s.isPro);
      await Share.share(t, subject: m.baslik);
    } catch (e) {
      if (context.mounted) snack(context, 'Paylaşılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = s.mulkById(id);
    if (m == null) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Kayıt bulunamadı.')));
    }
    final matches = s.eslesmelerMulk(m);
    final owner = s.musteriById(m.sahipMusteriId);

    return Scaffold(
      appBar: AppBar(
        title: Text(m.baslik, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'İlan metnini paylaş (WhatsApp)',
            icon: const Icon(Icons.chat_outlined),
            onPressed: () => _metin(context, s, m),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => MulkFormScreen(mulk: m))),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirm(context, 'Bu mülk silinsin mi?')) {
                await s.deleteMulk(id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Renk.lacivert, Renk.lacivertOrta],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(spacing: 8, runSpacing: 6, children: [
                  Hap(_islemler[m.islem] ?? m.islem,
                      ton: m.kapandi ? HapTonu.notr : HapTonu.dolu),
                  Hap(_durumlar[m.durum] ?? m.durum, ton: HapTonu.lacivert),
                ]),
                const SizedBox(height: 14),
                Text('${tl(m.fiyat)}${m.islem == 'kiralik' ? ' / ay' : ''}',
                    style: Yazi.fiyat.copyWith(fontSize: 32, color: Colors.white)),
                if (m.konum.isNotEmpty || m.m2 > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                      '${m.konum.isEmpty ? '' : '${m.konum} · '}${m.olcuMetni}',
                      style: const TextStyle(
                          color: Color(0xFFB9C6DD), fontSize: 14, height: 1.3)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Fiyat kartı en üstte; fotoğraf ve videolar hemen altında (eskiden fiyat videoların altında kalıyordu).
          FotoGaleri(fotolar: m.fotolar),
          VideoBolumu(videolar: m.videolar),
          Kart(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            margin: EdgeInsets.zero,
            child: Column(
              children: [
          KeyValue('Tür / işlem', '${_turlar[m.tur]} · ${_islemler[m.islem]}'),
          if (m.kapandi && m.kapanisFiyat != null) KeyValue('Kapanış fiyatı', tl(m.kapanisFiyat!)),
          if (m.ada.isNotEmpty || m.parsel.isNotEmpty)
            KeyValue('Ada / parsel', '${m.ada} / ${m.parsel}'),
          if (m.yapili) ...[
            KeyValue('Oda', '${m.oda}'),
            KeyValue('Kat',
                m.toplamKat == null ? '${m.kat}' : '${m.kat} / ${m.toplamKat}'),
            KeyValue('Bina yaşı', '${m.binaYasi}'),
            KeyValue('Asansör / otopark',
                '${m.asansor ? 'Var' : 'Yok'} / ${m.otopark ? 'Var' : 'Yok'}'),
          ],
          if (m.yetkiBitis != null) KeyValue('Yetki bitişi', fmtDate(m.yetkiBitis!)),
          if (owner != null)
            KeyValue('Mülk sahibi', '${owner.ad} ${owner.telefon}'),
          if (m.notlar.trim().isNotEmpty) KeyValue('Notlar', m.notlar),
              ],
            ),
          ),
          if (!m.kapandi) ...[
            const SizedBox(height: 14),
            FiyatKonumKarti(mulk: m),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ValuationScreen(mulk: m))),
                icon: const Icon(Icons.analytics_outlined),
                label: const Text('Değerle'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => YatirimScreen(mulk: m))),
                icon: const Icon(Icons.trending_up),
                label: const Text('Yatırım sunumu'),
              ),
              OutlinedButton.icon(
                onPressed: () => _pdf(context, s, m),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Sunum PDF\'i'),
              ),
            ],
          ),
          SectionTitle('Eşleşen müşteriler (${matches.length})'),
          if (matches.isEmpty)
            const Text('Bu mülke uyan müşteri talebi yok.')
          else
            for (final r in matches)
              Card(
                child: ListTile(
                  title: Text(s.musteriById(r.talep.musteriId)?.ad ?? '-'),
                  subtitle: Text(
                      '${r.exact ? '' : 'Yakın eşleşme · '}${r.reasons.join(', ')}'),
                  trailing: Text('%${r.score}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              MusteriDetailScreen(id: r.talep.musteriId))),
                ),
              ),
          const SectionTitle('Son değerlemeler'),
          FutureBuilder<List<DegerlemeKaydi>>(
            future: s.degerlemelerOf(id),
            builder: (context, snap) {
              final list = snap.data ?? const <DegerlemeKaydi>[];
              if (list.isEmpty) return const Text('Henüz değerleme yapılmadı.');
              return Column(
                children: [
                  for (final d in list.take(3))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${tlRound(d.alt)} - ${tlRound(d.ust)}'),
                      subtitle: Text(
                          '${fmtDate(d.tarih)} · güven ${d.guven}/100'),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class MulkFormScreen extends StatefulWidget {
  const MulkFormScreen({super.key, this.mulk});
  final Mulk? mulk;

  @override
  State<MulkFormScreen> createState() => _MulkFormScreenState();
}

class _MulkFormScreenState extends State<MulkFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Mulk _m;
  final _baslik = TextEditingController();
  final _il = TextEditingController();
  final _ilce = TextEditingController();
  final _mahalle = TextEditingController();
  final _sokak = TextEditingController();
  final _ada = TextEditingController();
  final _parsel = TextEditingController();
  final _m2 = TextEditingController();
  final _oda = TextEditingController();
  final _kat = TextEditingController();
  final _toplamKat = TextEditingController();
  final _yas = TextEditingController();
  final _fiyat = TextEditingController();
  final _kapanis = TextEditingController();
  final _koord = TextEditingController();
  final _notlar = TextEditingController();
  late final List<String> _ilkVideolar;
  final _yeniVideolar = <String>[]; // bu oturumda eklenenler (kaydedilmezse silinir)
  late final List<String> _ilkFotolar; // düzenleme açıldığındaki fotoğraflar
  final _yeniFotolar = <String>[]; // bu oturumda eklenenler (kaydedilmezse silinir)
  bool _kaydedildi = false;

  @override
  void initState() {
    super.initState();
    Adres.yukle().then((a) => a.sokakYukle(_il.text)); // öneri listeleri (bir kez okunur)
    // Kopya üzerinde çalışılır; kaydedilmeden çıkılırsa listedeki kayıt değişmez.
    _m = widget.mulk == null ? Mulk() : Mulk.fromMap(widget.mulk!.toMap());
    _baslik.text = _m.baslik;
    _il.text = _m.il;
    _ilce.text = _m.ilce;
    _mahalle.text = _m.mahalle;
    _ilkFotolar = [for (final f in _m.fotolar) f.ad];
    _ilkVideolar = [for (final v in _m.videolar) v.ad];
    _sokak.text = _m.sokak;
    _ada.text = _m.ada;
    _parsel.text = _m.parsel;
    _m2.text = _numText(_m.m2);
    _oda.text = _m.oda == 0 ? '' : '${_m.oda}';
    _kat.text = '${_m.kat}';
    _toplamKat.text = _m.toplamKat == null ? '' : '${_m.toplamKat}';
    _yas.text = '${_m.binaYasi}';
    _fiyat.text = _numText(_m.fiyat);
    _kapanis.text = _m.kapanisFiyat == null ? '' : _numText(_m.kapanisFiyat!);
    _koord.text =
        (_m.enlem == null || _m.boylam == null) ? '' : '${_m.enlem}, ${_m.boylam}';
    _notlar.text = _m.notlar;
  }

  @override
  void dispose() {
    for (final c in [
      _baslik, _il, _ilce, _mahalle, _sokak, _ada, _parsel, _m2, _oda, _kat,
      _toplamKat, _yas, _fiyat, _kapanis, _koord, _notlar,
    ]) {
      c.dispose();
    }
    // Kaydetmeden çıkıldıysa bu oturumda eklenen dosyalar yetim kalmasın.
    if (!_kaydedildi) FotoDeposu.silHepsini([..._yeniFotolar, ..._yeniVideolar]);
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _m.yetkiBitis ?? now.add(const Duration(days: 90)),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null && mounted) setState(() => _m.yetkiBitis = d);
  }

  Future<void> _pickOwner() async {
    final s = context.read<AppState>();
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Mülk sahibi'),
        children: [
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, -1),
              child: const Text('Seçilmedi')),
          for (final c in s.musteriler)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c.id),
                child: Text(c.ad)),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _m.sahipMusteriId = picked == -1 ? null : picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final koordMetin = _koord.text.trim();
    final koord = koordMetin.isEmpty ? null : parseLatLng(koordMetin);
    if (koordMetin.isNotEmpty && koord == null) {
      snack(context, 'Koordinat biçimi: 41.0082, 28.9784 (Türkiye sınırları içinde)');
      return;
    }
    _m
      ..baslik = _baslik.text.trim()
      ..il = _il.text.trim()
      ..ilce = _ilce.text.trim()
      ..mahalle = _mahalle.text.trim()
      ..sokak = _sokak.text.trim()
      ..ada = _ada.text.trim()
      ..parsel = _parsel.text.trim()
      ..m2 = parseNum(_m2.text) ?? 0
      ..oda = int.tryParse(_oda.text.trim()) ?? 0
      ..kat = int.tryParse(_kat.text.trim()) ?? 0
      ..toplamKat = int.tryParse(_toplamKat.text.trim())
      ..binaYasi = int.tryParse(_yas.text.trim()) ?? 0
      ..fiyat = parseNum(_fiyat.text) ?? 0
      ..enlem = koord?.lat
      ..boylam = koord?.lon
      ..notlar = _notlar.text.trim();
    if (_m.kapandi) {
      _m.kapanisFiyat = parseNum(_kapanis.text);
      _m.kapanisTarih ??= DateTime.now();
    } else {
      _m.kapanisFiyat = null;
      _m.kapanisTarih = null;
    }
    final s = context.read<AppState>();
    final err = await s.saveMulk(_m);
    if (!mounted) return;
    if (err != null) {
      await showPaywall(context, reason: err);
      return;
    }
    _kaydedildi = true;
    // Düzenlemede kaldırılan fotoğrafların dosyaları silinir.
    await FotoDeposu.silHepsini([
      ..._ilkFotolar.where((a) => !_m.fotolar.any((f) => f.ad == a)),
      ..._ilkVideolar.where((a) => !_m.videolar.any((v) => v.ad == a)),
    ]);
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final owner = s.musteriById(_m.sahipMusteriId);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mulk == null ? 'Yeni mülk' : 'Mülkü düzenle'),
        actions: [TextButton(onPressed: _save, child: const Text('Kaydet'))],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            textField(_baslik, 'Başlık', required: true),
            MedyaBaslik('Fotoğraflar', _m.fotolar.length, FotoDeposu.enCok),
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                  'Fotoğraf ve videolar yalnızca bu telefonda saklanır. Kaybolmaması için '
                  'Profil > Yedek al ile düzenli yedekleyin.',
                  style: TextStyle(fontSize: 12, color: Renk.soluk)),
            ),
            for (final t in medyaTurleri.keys)
              FotoSecici(
                tur: t,
                fotolar: _m.fotolar,
                onEklendi: (adlar, tur) => setState(() {
                  _m.fotolar.addAll([for (final a in adlar) MedyaKaydi(a, tur)]);
                  _yeniFotolar.addAll(adlar);
                }),
                onKaldirildi: (ad) => setState(() {
                  _m.fotolar.removeWhere((f) => f.ad == ad);
                  // Bu oturumda eklenip hemen kaldırılan dosya hemen silinebilir.
                  if (_yeniFotolar.remove(ad)) FotoDeposu.sil(ad);
                }),
              ),
            MedyaBaslik('Videolar', _m.videolar.length, FotoDeposu.enCokVideo),
            for (final t in medyaTurleri.keys)
              VideoSecici(
                tur: t,
                videolar: _m.videolar,
                onEklendi: (ad, tur) => setState(() {
                  _m.videolar.add(MedyaKaydi(ad, tur));
                  _yeniVideolar.add(ad);
                }),
                onKaldirildi: (ad) => setState(() {
                  _m.videolar.removeWhere((v) => v.ad == ad);
                  if (_yeniVideolar.remove(ad)) FotoDeposu.sil(ad);
                }),
              ),
            ChipSelect(
                label: 'Tür',
                options: _turlar,
                value: _m.tur,
                onChanged: (v) => setState(() => _m.tur = v)),
            ChipSelect(
                label: 'İşlem',
                options: _islemler,
                value: _m.islem,
                onChanged: (v) => setState(() => _m.islem = v)),
            ChipSelect(
                label: 'Durum',
                options: _durumlar,
                value: _m.durum,
                onChanged: (v) => setState(() => _m.durum = v)),
            textField(_fiyat, 'Fiyat', suffix: '₺', number: true, required: true),
            if (_m.kapandi)
              textField(_kapanis, 'Gerçekleşen kapanış fiyatı', suffix: '₺', number: true),
            textField(_m2, 'Brüt alan', suffix: 'm²', number: true, required: true),
            Row(children: [
              Expanded(child: textField(_oda, 'Oda', keyboard: TextInputType.number)),
              const SizedBox(width: 12),
              Expanded(child: textField(_yas, 'Bina yaşı', keyboard: TextInputType.number)),
            ]),
            Row(children: [
              Expanded(
                  child: textField(_kat, 'Bulunduğu kat',
                      keyboard: const TextInputType.numberWithOptions(signed: true))),
              const SizedBox(width: 12),
              Expanded(
                  child: textField(_toplamKat, 'Toplam kat',
                      keyboard: TextInputType.number)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Asansör var'),
              value: _m.asansor,
              onChanged: (v) => setState(() => _m.asansor = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Otopark var'),
              value: _m.otopark,
              onChanged: (v) => setState(() => _m.otopark = v),
            ),
            const SizedBox(height: 8),
            OneriAlani(
                controller: _il,
                label: 'İl',
                secenekler: () => Adres.hazir?.ilAdlari ?? const [],
                onSecildi: (_) {
                  // İl değişince altındaki seçimler geçersiz olur.
                  _ilce.clear();
                  _mahalle.clear();
                  _sokak.clear();
                  Adres.hazir?.sokakYukle(_il.text);
                }),
            OneriAlani(
                controller: _ilce,
                label: 'İlçe',
                secenekler: () => Adres.hazir?.ilceAdlari(_il.text) ?? const [],
                onSecildi: (_) {
                  _mahalle.clear();
                  _sokak.clear();
                }),
            OneriAlani(
                controller: _mahalle,
                label: 'Mahalle',
                secenekler: () => Adres.hazir?.mahalleAdlari(_il.text, _ilce.text) ?? const [],
                onSecildi: (_) => _sokak.clear()),
            OneriAlani(
                controller: _sokak,
                label: 'Cadde / sokak',
                secenekler: () {
                  final a = Adres.hazir;
                  a?.sokakYukle(_il.text); // il dosyası arka planda okunur
                  return a?.sokakAdlari(_il.text, _ilce.text, _mahalle.text) ?? const [];
                }),
            Row(children: [
              Expanded(child: textField(_ada, 'Ada')),
              const SizedBox(width: 12),
              Expanded(child: textField(_parsel, 'Parsel')),
            ]),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Yetki sözleşmesi bitişi'),
              subtitle: Text(_m.yetkiBitis == null
                  ? 'Seçilmedi'
                  : fmtDate(_m.yetkiBitis!)),
              trailing: const Icon(Icons.event),
              onTap: _pickDate,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mülk sahibi'),
              subtitle: Text(owner?.ad ?? 'Seçilmedi'),
              trailing: const Icon(Icons.person_search_outlined),
              onTap: _pickOwner,
            ),
            const SizedBox(height: 8),
            textField(_koord, 'Koordinat (Haritalar\'dan kopyala: 41.0082, 28.9784)',
                // Hatalı koordinat alanın altında gösterilir; eskiden yalnızca altta kısa bir
                // bildirim çıkıyor, kaydet sessizce reddediliyordu.
                validator: (v) => (v == null || v.trim().isEmpty || parseLatLng(v.trim()) != null)
                    ? null
                    : 'Biçim: 41.0082, 28.9784 (Türkiye içinde). Boş da bırakabilirsiniz.'),
            textField(_notlar, 'Notlar', lines: 3),
          ],
        ),
      ),
    );
  }
}
