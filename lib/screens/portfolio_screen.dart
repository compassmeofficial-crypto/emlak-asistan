import 'dil_menusu.dart';
import '../ilan_ayikla.dart';
import '../masaustu/asistan/ilan_cek.dart';
import 'ilan_aktar_screen.dart';
import 'kira_screen.dart';
import 'toplu_mesaj_screen.dart';
import '../l10n.dart';
import '../filigran.dart';
import '../foto.dart';
import '../foto_baslik.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../adres.dart';
import '../app_state.dart';
import '../belgeler.dart';
import '../sahip_raporu.dart';
import '../sozlesmeler.dart';
import '../cevre_analizi.dart';
import '../deprem.dart';
import '../tabela.dart';
import '../doviz.dart';
import '../paylasim_gorseli.dart';
import '../musteri_sunum.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../services/pdf_service.dart';
import '../widgets.dart';
import '../kesif.dart';
import 'customers_screen.dart';
import 'fiyat_konum_karti.dart';
import 'paywall.dart';
import '../emsal_bank.dart';
import '../ilan_metni.dart';
import '../matching.dart';
import 'valuation_screen.dart';
import 'yatirim_screen.dart';

Map<String, String> get _turlar => mulkTurleri;
Map<String, String> get _islemler => {'satilik': L.t('portfolio.satilik'), 'kiralik': L.t('portfolio.kiralik')};
Map<String, String> get _durumlar => {
  'aktif': L.t('portfolio.aktif'),
  'satildi': L.t('portfolio.satildi'),
  'kiralandi': L.t('portfolio.kiralandi'),
  'pasif': L.t('portfolio.pasif'),
};

String _numText(double v) =>
    v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());

/// Portföy sıralama seçenekleri (kod -> menüde görünen ad).
Map<String, String> get portfoySiralari => {
  'yeni': L.t('portfolio.once_en_yeni'),
  'eski': L.t('portfolio.once_en_eski'),
  'fiyat_art': L.t('portfolio.fiyat_dusukten_yuksege'),
  'fiyat_azal': L.t('portfolio.fiyat_yuksekten_dusuge'),
  'm2_azal': L.t('portfolio.buyukluk_buyukten_kucuge'),
  'yetki': L.t('portfolio.yetkisi_once_bitecek'),
  'ad': L.t('portfolio.ada_gore_a_z'),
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
        title: Text(L.t('portfolio.portfoy')),
        actions: [
          IconButton(
            tooltip: izgara ? L.t('portfolio.liste_gorunumu') : L.t('portfolio.izgara_gorunumu'),
            icon: Icon(izgara ? Icons.view_list_rounded : Icons.grid_view_rounded),
            onPressed: () => s.setAyar('portfoy_gorunum', izgara ? 'liste' : 'izgara'),
          ),
        ],
      ),
      // Yalnızca simge: geniş "Mülk ekle" düğmesi satırların fiyatını ve etiketlerini örtüyordu.
      floatingActionButton: FloatingActionButton(
        tooltip: L.t('portfolio.mulk_ekle'),
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const MulkFormScreen())),
        child: const Icon(Icons.add),
      ),
      // Tüm sayfa tek kaydırmada: üst şerit, arama ve süzgeçler kayıp gider, liste yer kazanır.
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: FotoBaslik(
              foto: 'photo-1624204386084-dd8c05e32226',
              metin: L.t('portfolio.mulklerin_tek_yerde_her_an'),
              simge: Icons.apartment_rounded,
              renk: Color(0xFF0FA38A),
              renk2: Color(0xFF3CD3B0),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: L.t('portfolio.baslik_veya_konum_ara'),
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
                          for (final e in {'hepsi': L.t('portfolio.hepsi'), ..._islemler}.entries)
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
                  Text(L.t('portfolio.n_mulk', {'n': list.length}),
                      style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: L.t('portfolio.sirala'),
                    initialValue: sira,
                    onSelected: (k) => s.setAyar('portfoy_sirala', k),
                    itemBuilder: (_) => [
                      for (final e in portfoySiralari.entries)
                        PopupMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.swap_vert_rounded, size: 18, color: Renk.lacivert),
                        const SizedBox(width: 4),
                        Text(portfoySiralari[sira]!,
                            style: TextStyle(
                                color: Renk.lacivert, fontWeight: FontWeight.w700, fontSize: 13)),
                        Icon(Icons.arrow_drop_down, color: Renk.lacivert),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (list.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: BosEkran(L.t('portfolio.henuz_mulk_yok_sag_alttaki')),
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
      Padding(
        padding: EdgeInsets.only(left: 4),
        child: Hap(L.t('portfolio.yetki_bitiyor'), ton: HapTonu.kirmizi),
      ),
    if (m.videolar.isNotEmpty && FotoDeposu.destekli)
      Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.videocam_outlined, size: 16, color: Renk.soluk),
          const SizedBox(width: 2),
          Text('${m.videolar.length}', style: TextStyle(color: Renk.soluk, fontSize: 12)),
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

String _fiyatMetni(Mulk m) => '${tl(m.fiyat)}${m.islem == 'kiralik' ? L.t('ortak.her_ay') : ''}';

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
                      style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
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
                            style: TextStyle(color: Renk.soluk, fontSize: 12)),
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
    if (await pdfDiliSor(context) == null || !context.mounted) return;
    try {
      await L.pdfIcinCalistir(() async {
      final b = await PdfService.propertyPdfBytes(
        mulk: m,
        danisman: s.adSoyad,
        ofis: s.ofis,
        telefon: s.telefon,
        imza: !s.isPro,
        yetkiNo: s.yetkiNo,
      );
      await PdfService.shareBytes(b, L.p('portfolio.sunum_baslik', {'baslik': m.baslik}), text: m.baslik);
      });
    } catch (e) {
      if (context.mounted) snack(context, L.t('portfolio.pdf_olusturulamadi', {'hata': e}));
    }
  }

  Future<void> _metin(BuildContext context, AppState s, Mulk m) async {
    try {
      final t = IlanMetni.olustur(m,
          danisman: s.adSoyad, ofis: s.ofis, telefon: s.telefon, imza: !s.isPro, yetkiNo: s.yetkiNo);
      await Share.share(t, subject: m.baslik);
    } catch (e) {
      if (context.mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = s.mulkById(id);
    if (m == null) {
      return Scaffold(
          appBar: AppBar(), body: Center(child: Text(L.t('portfolio.kayit_bulunamadi'))));
    }
    final matches = s.eslesmelerMulk(m);
    final owner = s.musteriById(m.sahipMusteriId);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
      appBar: AppBar(
        title: Text(m.baslik, overflow: TextOverflow.ellipsis),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(icon: const Icon(Icons.home_rounded), child: Text(L.t('tab.genel'))), Tab(icon: const Icon(Icons.insights_rounded), child: Text(L.t('tab.analiz'))), Tab(icon: const Icon(Icons.handyman_rounded), child: Text(L.t('tab.islemler'))), Tab(icon: const Icon(Icons.groups_rounded), child: Text(L.t('tab.musteriler_n', {'n': matches.length})))],
          ),

        actions: [
          IconButton(
            tooltip: L.t('portfolio.ilan_metnini_paylas_whatsapp'),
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
              if (await confirm(context, L.t('portfolio.bu_mulk_silinsin_mi'))) {
                await s.deleteMulk(id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: TabBarView(children: [
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          Builder(
            builder: (c) => IpucuSeridi(
              id: 'mulk_islemler',
              metin: L.t('ipucu.mulk'),
              eylem: L.t('ipucu.goster'),
              onEylem: () => DefaultTabController.of(c).animateTo(2),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Renk.lacivertDolgu, Renk.lacivertOrta],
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
                Text('${tl(m.fiyat)}${m.islem == 'kiralik' ? L.t('ortak.her_ay') : ''}',
                    style: Yazi.fiyat.copyWith(fontSize: 32, color: Colors.white)),
                if (m.islem != 'kiralik' && Doviz.altinKarsilik(m.fiyat) != null) ...[
                  const SizedBox(height: 4),
                  Row(children: [
                    const Icon(Icons.workspace_premium_rounded, size: 16, color: Color(0xFFFACC15)),
                    const SizedBox(width: 6),
                    Text(Doviz.altinKarsilik(m.fiyat)!,
                        style: const TextStyle(color: Color(0xFFFACC15), fontSize: 14, fontWeight: FontWeight.w700)),
                  ]),
                ],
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
          KeyValue(L.t('portfolio.tur_islem'), '${_turlar[m.tur]} · ${_islemler[m.islem]}'),
          if (m.kapandi && m.kapanisFiyat != null) KeyValue(L.t('portfolio.kapanis_fiyati'), tl(m.kapanisFiyat!)),
          if (m.ada.isNotEmpty || m.parsel.isNotEmpty)
            KeyValue(L.t('portfolio.ada_parsel'), '${m.ada} / ${m.parsel}'),
          if (m.yapili) ...[
            KeyValue(L.t('portfolio.oda'), '${m.oda}'),
            KeyValue(L.t('portfolio.kat'),
                m.toplamKat == null ? '${m.kat}' : '${m.kat} / ${m.toplamKat}'),
            KeyValue(L.t('portfolio.bina_yasi'), '${m.binaYasi}'),
            KeyValue(L.t('portfolio.asansor_otopark'),
                '${m.asansor ? L.t('widgets.var') : L.t('widgets.yok')} / ${m.otopark ? L.t('widgets.var') : L.t('widgets.yok')}'),
          ],
          if (m.yetkiBitis != null) KeyValue(L.t('portfolio.yetki_bitisi'), fmtDate(m.yetkiBitis!)),
          if (owner != null)
            KeyValue(L.t('portfolio.mulk_sahibi'), '${owner.ad} ${owner.telefon}'),
          if (m.manzara.isNotEmpty) KeyValue(L.t('manzara.baslik'), L.t('manzara.${m.manzara}')),
          if (m.notMetni.isNotEmpty) KeyValue(L.t('portfolio.notlar'), m.notMetni),
              ],
            ),
          ),
          if (m.durum == 'aktif' &&
              DateTime.now().difference(m.olusturma).inDays >= AppState.durgunGun) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.6)),
              ),
              child: Row(children: [
                const Icon(Icons.hourglass_bottom_rounded, color: Color(0xFFF59E0B)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    L.t('durgun.uyari', {'gun': DateTime.now().difference(m.olusturma).inDays}),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
          ],
        ]),
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          if (!m.kapandi) ...[
            const SizedBox(height: 14),
            FiyatKonumKarti(mulk: m),
          ],
          if (s.modul('analiz')) ...[DepremKarti(m), CevreKarti(m)],
          SectionTitle(L.t('portfolio.son_degerlemeler')),
          FutureBuilder<List<DegerlemeKaydi>>(
            future: s.degerlemelerOf(id),
            builder: (context, snap) {
              final list = snap.data ?? const <DegerlemeKaydi>[];
              if (list.isEmpty) return Text(L.t('portfolio.henuz_degerleme_yapilmadi'));
              return Column(
                children: [
                  for (final d in list.take(3))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${tlRound(d.alt)} - ${tlRound(d.ust)}'),
                      subtitle: Text(
                          fmtDate(d.tarih)),
                    ),
                ],
              );
            },
          ),
        ]),
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          IslemIzgarasi(
            children: [
              FilledButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ValuationScreen(mulk: m))),
                icon: const Icon(Icons.analytics_outlined),
                label: Text(L.t('portfolio.degerle')),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => YatirimScreen(mulk: m))),
                icon: const Icon(Icons.trending_up),
                label: Text(L.t('portfolio.yatirim_sunumu')),
              ),
              OutlinedButton.icon(
                onPressed: () => _pdf(context, s, m),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(L.t('portfolio.sunum_pdf_i')),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    // Görselle birlikte ilan metni de gider (WhatsApp'ta tek mesaj).
                    await PaylasimGorseli.paylas(m,
                        danisman: s.adSoyad,
                        ofis: s.ofis,
                        telefon: s.telefon,
                        yetkiNo: s.yetkiNo,
                        imza: !s.isPro,
                        metin: IlanMetni.olustur(m,
                            danisman: s.adSoyad,
                            ofis: s.ofis,
                            telefon: s.telefon,
                            imza: !s.isPro,
                            yetkiNo: s.yetkiNo));
                  } catch (e) {
                    if (context.mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
                  }
                },
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(L.t('paylasim.gorsel')),
              ),
              if (!m.kapandi && matches.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => TopluMesajScreen(mulk: m))),
                  icon: const Icon(Icons.forum_outlined),
                  label: Text(L.t('toplu.uyanlara')),
                ),
              if (m.islem == 'kiralik' || m.durum == 'kiralandi')
                OutlinedButton.icon(
                  onPressed: () {
                    final k = s.kiraOfMulk(m.id);
                    k == null
                        ? kiraFormu(context, mulk: m)
                        : Navigator.push(context, MaterialPageRoute(builder: (_) => KiraDetay(id: k.id!)));
                  },
                  icon: const Icon(Icons.key_outlined),
                  label: Text(L.t('kira.baslik')),
                ),
              if (!m.kapandi)
                OutlinedButton.icon(
                  onPressed: () => Tabela.paylas(context, s, m),
                  icon: const Icon(Icons.qr_code_2_rounded),
                  label: Text(L.t('tabela.buton')),
                ),
              if (s.modul('belgeler'))
              OutlinedButton.icon(
                onPressed: () => SahipRaporu.paylas(context, s, m),
                icon: const Icon(Icons.summarize_outlined),
                label: Text(L.t('rapor.buton')),
              ),
              if (s.modul('belgeler'))
              OutlinedButton.icon(
                onPressed: () => sozlesmeSec(context, m),
                icon: const Icon(Icons.description_outlined),
                label: Text(L.t('soz.sozlesmeler')),
              ),
              if (s.modul('belgeler'))
              OutlinedButton.icon(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => BelgeEkrani(tur: BelgeTuru.yerGosterme, mulk: m))),
                icon: const Icon(Icons.assignment_turned_in_outlined),
                label: Text(L.t('belge.yer_gosterme')),
              ),
              if (s.modul('belgeler'))
              OutlinedButton.icon(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => BelgeEkrani(tur: BelgeTuru.yetkiSozlesmesi, mulk: m))),
                icon: const Icon(Icons.handshake_outlined),
                label: Text(L.t('belge.yetki_sozlesmesi')),
              ),
              if (m.ada.isNotEmpty || m.parsel.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: '${m.ada}/${m.parsel}'));
                    if (!context.mounted) return;
                    snack(context, L.t('belge.parsel_kopyalandi', {'ada': m.ada, 'parsel': m.parsel}));
                    await openUri(context, Uri.parse('https://parselsorgu.tkgm.gov.tr/'));
                  },
                  icon: const Icon(Icons.travel_explore_outlined),
                  label: Text(L.t('belge.parsel_sorgu')),
                ),
            ],
          ),
        ]),
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          SectionTitle(L.t('portfolio.eslesen_musteriler_n', {'n': matches.length})),
          if (matches.isEmpty)
            Text(L.t('portfolio.bu_mulke_uyan_musteri_talebi'))
          else
            for (final r in matches)
              Card(
                child: ListTile(
                  title: Text(s.musteriById(r.talep.musteriId)?.ad ?? '-'),
                  subtitle: Text(
                      '${r.exact ? '' : '${L.t('customers.yakin_eslesme')} · '}${r.reasons.join(L.t('ortak.virgul'))}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('%${r.score}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      if ((s.musteriById(r.talep.musteriId)?.telefon ?? '').trim().isNotEmpty)
                        IconButton(
                          tooltip: L.t('portfolio.whatsapp_gonder'),
                          icon: const Icon(Icons.chat_outlined, color: Color(0xFF25D366)),
                          onPressed: () async {
                            // İlan metni müşterinin kayıtlı dilinde ve dövizinde gider.
                            final k = s.musteriById(r.talep.musteriId)!;
                            final eskiDoviz = Doviz.secili;
                            if (Doviz.birimler.contains(k.doviz)) Doviz.secili = k.doviz;
                            try {
                              final metin = await L.dildeCalistir(
                                  k.dil.isEmpty ? L.kod : k.dil,
                                  () async => IlanMetni.olustur(m,
                                      danisman: s.adSoyad,
                                      ofis: s.ofis,
                                      telefon: s.telefon,
                                      imza: !s.isPro,
                                      yetkiNo: s.yetkiNo));
                              if (!context.mounted) return;
                              await openUri(context,
                                  Uri.parse('https://wa.me/${waNumber(k.telefon)}?text=${Uri.encodeComponent(metin)}'));
                            } finally {
                              Doviz.secili = eskiDoviz;
                            }
                          },
                        ),
                      if (s.musteriById(r.talep.musteriId) != null)
                        IconButton(
                          tooltip: L.t('musteri_sunum.gonder'),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          onPressed: () => musteriyeSunum(context, s, m, s.musteriById(r.talep.musteriId)!),
                        ),
                    ],
                  ),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              MusteriDetailScreen(id: r.talep.musteriId))),
                ),
              ),
        ]),
      ]),
    ),
    );
  }
}

class MulkFormScreen extends StatefulWidget {
  const MulkFormScreen({super.key, this.mulk, this.sayfadan = false, this.satici, this.yasBos = false});
  final Mulk? mulk;

  /// Bir ilan sayfasından dolduruldu: fotoğraflar yeni sayılır, kaydedilmezse silinir.
  final bool sayfadan;

  /// İlandaki satıcı: kaydedince müşterilere eklenir ve mülkün sahibi olur.
  final Musteri? satici;

  /// Sayfada bina yaşı yoktu: alan boş gelir, kullanıcı girer.
  final bool yasBos;

  /// "Webden ekle": linki sorup ilanı getirir. Yalnızca Windows programı doldurur; boşsa düğme çıkmaz.
  static Future<IlanAktarimi?> Function(BuildContext context)? webdenAl;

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
  String _manzara = '';
  late final List<String> _ilkVideolar;
  final _yeniVideolar = <String>[]; // bu oturumda eklenenler (kaydedilmezse silinir)
  late final List<String> _ilkFotolar; // düzenleme açıldığındaki fotoğraflar
  final _yeniFotolar = <String>[]; // bu oturumda eklenenler (kaydedilmezse silinir)
  bool _kaydedildi = false;
  late Musteri? _satici = widget.satici;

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
    _ilkFotolar = [if (!widget.sayfadan) for (final f in _m.fotolar) f.ad];
    _ilkVideolar = [if (!widget.sayfadan) for (final v in _m.videolar) v.ad];
    if (widget.sayfadan) {
      _yeniFotolar.addAll([for (final f in _m.fotolar) f.ad]);
      _yeniVideolar.addAll([for (final v in _m.videolar) v.ad]);
    }
    _sokak.text = _m.sokak;
    _ada.text = _m.ada;
    _parsel.text = _m.parsel;
    _m2.text = _numText(_m.m2);
    _oda.text = _m.oda == 0 ? '' : '${_m.oda}';
    _kat.text = '${_m.kat}';
    _toplamKat.text = _m.toplamKat == null ? '' : '${_m.toplamKat}';
    // Yeni mülkte boş gelir: bina yaşı girilmeden kaydedilemez (deprem kartı buna dayanır).
    _yas.text = widget.mulk == null || widget.yasBos ? '' : '${_m.binaYasi}';
    _fiyat.text = _numText(_m.fiyat);
    _kapanis.text = _m.kapanisFiyat == null ? '' : _numText(_m.kapanisFiyat!);
    _koord.text =
        (_m.enlem == null || _m.boylam == null) ? '' : '${_m.enlem}, ${_m.boylam}';
    _notlar.text = _m.notMetni;
    _manzara = _m.manzara;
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
        title: Text(L.t('portfolio.mulk_sahibi')),
        children: [
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, -1),
              child: Text(L.t('portfolio.secilmedi'))),
          for (final c in s.musteriler)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c.id),
                child: Text(c.ad)),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _m.sahipMusteriId = picked == -1 ? null : picked;
      _satici = null;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final koordMetin = _koord.text.trim();
    final koord = koordMetin.isEmpty ? null : parseLatLng(koordMetin);
    if (koordMetin.isNotEmpty && koord == null) {
      snack(context, L.t('portfolio.koordinat_bicimi_41_0082_28'));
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
      ..binaYasi = int.tryParse(latinRakam(_yas.text.trim())) ?? 0
      ..fiyat = parseNum(_fiyat.text) ?? 0
      ..enlem = koord?.lat
      ..boylam = koord?.lon
      ..notlar = _notlar.text.trim()
      ..manzara = _manzara;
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
    await _saticiyiEkle(s);
    if (!mounted) return;
    // Düzenlemede kaldırılan fotoğrafların dosyaları silinir.
    await FotoDeposu.silHepsini([
      ..._ilkFotolar.where((a) => !_m.fotolar.any((f) => f.ad == a)),
      ..._ilkVideolar.where((a) => !_m.videolar.any((v) => v.ad == a)),
    ]);
    if (!mounted) return;
    Navigator.pop(context);
  }

  /// İlandaki satıcı aynı telefonla kayıtlıysa o kullanılır, değilse müşterilere eklenir; mülkün
  /// sahibi yapılır. Müşteri sınırı dolduysa mülk yine kayıtlı kalır, kullanıcıya söylenir.
  Future<void> _saticiyiEkle(AppState s) async {
    final k = _satici;
    if (k == null || _m.sahipMusteriId != null) return;
    String son10(String t) {
      final r = t.replaceAll(RegExp(r'\D'), '');
      return r.length > 10 ? r.substring(r.length - 10) : r;
    }

    final tel = son10(k.telefon);
    final eski = tel.isEmpty ? null : s.musteriler.where((x) => son10(x.telefon) == tel).firstOrNull;
    if (eski == null) {
      final hata = await s.saveMusteri(k);
      if (hata != null) {
        if (mounted) snack(context, hata);
        return;
      }
    }
    _m.sahipMusteriId = eski?.id ?? k.id;
    await s.saveMulk(_m);
  }

  /// Linkteki ilanın bütün bilgilerini, resimlerini, videolarını ve satıcısını bu forma koyar.
  Future<void> _webdenEkle() async {
    final a = await MulkFormScreen.webdenAl!(context);
    if (a == null) return;
    if (!mounted) {
      await FotoDeposu.silHepsini([...a.fotoAdlari, ...a.videoAdlari]);
      return;
    }
    final tur = medyaTurleri.keys.first;
    final foto = a.fotoAdlari.take(FotoDeposu.enCok - _m.fotolar.length).toList();
    final video = a.videoAdlari.take(FotoDeposu.enCokVideo - _m.videolar.length).toList();
    setState(() {
      if (a.bilgi != null) _doldur(a.bilgi!);
      if (a.mulk.enlem != null) _koord.text = '${a.mulk.enlem}, ${a.mulk.boylam}';
      if (a.mulk.notlar.isNotEmpty) _notlar.text = a.mulk.notlar;
      _m.fotolar.addAll([for (final x in foto) MedyaKaydi(x, tur)]);
      _m.videolar.addAll([for (final x in video) MedyaKaydi(x, tur)]);
      _yeniFotolar.addAll(foto);
      _yeniVideolar.addAll(video);
      if (a.satici != null && _m.sahipMusteriId == null) _satici = a.satici;
    });
    await FotoDeposu.silHepsini([...a.fotoAdlari.skip(foto.length), ...a.videoAdlari.skip(video.length)]);
    if (mounted) snack(context, a.ozet);
  }

  void _doldur(IlanBilgi b) {
    if (b.baslik != null) _baslik.text = b.baslik!;
    if (b.tur != null) _m.tur = b.tur!;
    if (b.islem != null) _m.islem = b.islem!;
    if (b.fiyat != null) _fiyat.text = _numText(b.fiyat!);
    if (b.il != null) _il.text = b.il!;
    if (b.ilce != null) _ilce.text = b.ilce!;
    if (b.mahalle != null) _mahalle.text = b.mahalle!;
    if (b.m2 != null) _m2.text = _numText(b.m2!);
    if (b.oda != null) _oda.text = '${b.oda}';
    if (b.kat != null) _kat.text = '${b.kat}';
    if (b.toplamKat != null) _toplamKat.text = '${b.toplamKat}';
    if (b.binaYasi != null) _yas.text = '${b.binaYasi}';
    if (b.asansor != null) _m.asansor = b.asansor!;
    if (b.otopark != null) _m.otopark = b.otopark!;
    if (b.ada != null) _ada.text = b.ada!;
    if (b.parsel != null) _parsel.text = b.parsel!;
  }

  /// İlan yazısından ayıklanan bilgileri forma koyar; bulunamayan alanlara dokunmaz.
  Future<void> _ilandanAktar() async {
    final b = await Navigator.push<IlanBilgi>(context, MaterialPageRoute(builder: (_) => const IlanAktarScreen()));
    if (b == null || !mounted) return;
    setState(() => _doldur(b));
    snack(context, L.t('ilan.aktarildi', {'n': b.dolu}));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final owner = s.musteriById(_m.sahipMusteriId);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mulk?.id == null ? L.t('portfolio.yeni_mulk') : L.t('portfolio.mulku_duzenle')),
        actions: [
          IconButton(
              tooltip: L.t('ilan.baslik'), icon: const Icon(Icons.content_paste_go_rounded), onPressed: _ilandanAktar),
          TextButton(onPressed: _save, child: Text(L.t('portfolio.kaydet'))),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (MulkFormScreen.webdenAl != null && widget.mulk?.id == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: FilledButton.icon(
                  key: const ValueKey('webden-ekle'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE9B94E),
                    foregroundColor: const Color(0xFF0B1E3F),
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: _webdenEkle,
                  icon: const Icon(Icons.travel_explore_rounded),
                  label: Text(L.t('ilan.webden_ekle')),
                ),
              ),
            textField(_baslik, L.t('portfolio.baslik'), required: true),
            MedyaBaslik(L.t('portfolio.fotograflar'), _m.fotolar.length, FotoDeposu.enCok),
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                  L.t('portfolio.fotograf_ve_videolar_yalnizca_bu'),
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
            MedyaBaslik(L.t('portfolio.videolar'), _m.videolar.length, FotoDeposu.enCokVideo),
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
                label: L.t('portfolio.tur'),
                options: _turlar,
                value: _m.tur,
                onChanged: (v) => setState(() => _m.tur = v)),
            ChipSelect(
                label: L.t('portfolio.islem'),
                options: _islemler,
                value: _m.islem,
                onChanged: (v) => setState(() => _m.islem = v)),
            ChipSelect(
                label: L.t('portfolio.durum'),
                options: _durumlar,
                value: _m.durum,
                onChanged: (v) => setState(() => _m.durum = v)),
            textField(_fiyat, L.t('portfolio.fiyat'), suffix: '₺', number: true, required: true),
            if (_m.kapandi)
              textField(_kapanis, L.t('portfolio.gerceklesen_kapanis_fiyati'), suffix: '₺', number: true),
            textField(_m2, L.t('portfolio.brut_alan'), suffix: L.t('portfolio.m2'), number: true, required: true),
            Row(children: [
              Expanded(child: textField(_oda, L.t('portfolio.oda'), keyboard: TextInputType.number)),
              const SizedBox(width: 12),
              Expanded(
                  child: textField(_yas, L.t('portfolio.bina_yasi'),
                      keyboard: TextInputType.number,
                      // Arsa dışında zorunlu.
                      validator: (v) {
                        if (!_m.yapili) return null;
                        if ((v ?? '').trim().isEmpty) return L.t('widgets.zorunlu_alan');
                        final n = int.tryParse(latinRakam(v!.trim()));
                        return n == null || n < 0 ? L.t('widgets.sayi_girin') : null;
                      })),
            ]),
            Row(children: [
              Expanded(
                  child: textField(_kat, L.t('portfolio.bulundugu_kat'),
                      keyboard: const TextInputType.numberWithOptions(signed: true))),
              const SizedBox(width: 12),
              Expanded(
                  child: textField(_toplamKat, L.t('portfolio.toplam_kat'),
                      keyboard: TextInputType.number)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('portfolio.asansor_var')),
              value: _m.asansor,
              onChanged: (v) => setState(() => _m.asansor = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('portfolio.otopark_var')),
              value: _m.otopark,
              onChanged: (v) => setState(() => _m.otopark = v),
            ),
            ChipSelect(
                label: L.t('manzara.baslik'),
                options: manzaraSecenekleri,
                value: _manzara,
                onChanged: (v) => setState(() => _manzara = v)),
            const SizedBox(height: 8),
            OneriAlani(
                controller: _il,
                label: L.t('portfolio.il'),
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
                label: L.t('portfolio.ilce'),
                secenekler: () => Adres.hazir?.ilceAdlari(_il.text) ?? const [],
                onSecildi: (_) {
                  _mahalle.clear();
                  _sokak.clear();
                }),
            OneriAlani(
                controller: _mahalle,
                label: L.t('portfolio.mahalle'),
                secenekler: () => Adres.hazir?.mahalleAdlari(_il.text, _ilce.text) ?? const [],
                onSecildi: (_) => _sokak.clear()),
            OneriAlani(
                controller: _sokak,
                label: L.t('portfolio.cadde_sokak'),
                secenekler: () {
                  final a = Adres.hazir;
                  a?.sokakYukle(_il.text); // il dosyası arka planda okunur
                  return a?.sokakAdlari(_il.text, _ilce.text, _mahalle.text) ?? const [];
                }),
            Row(children: [
              Expanded(child: textField(_ada, L.t('portfolio.ada'))),
              const SizedBox(width: 12),
              Expanded(child: textField(_parsel, L.t('portfolio.parsel'))),
            ]),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('portfolio.yetki_sozlesmesi_bitisi')),
              subtitle: Text(_m.yetkiBitis == null
                  ? L.t('portfolio.secilmedi')
                  : fmtDate(_m.yetkiBitis!)),
              trailing: const Icon(Icons.event),
              onTap: _pickDate,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('portfolio.mulk_sahibi')),
              subtitle: Text(owner?.ad ??
                  (_satici == null
                      ? L.t('portfolio.secilmedi')
                      : L.t('ilan.satici_kaydedilecek', {
                          'ad': [_satici!.ad, if (_satici!.telefon.isNotEmpty) _satici!.telefon].toSet().join(' · '),
                        }))),
              trailing: const Icon(Icons.person_search_outlined),
              onTap: _pickOwner,
            ),
            const SizedBox(height: 8),
            textField(_koord, L.t('portfolio.koordinat_haritalar_dan_kopyala_41'),
                // Hatalı koordinat alanın altında gösterilir; eskiden yalnızca altta kısa bir
                // bildirim çıkıyor, kaydet sessizce reddediliyordu.
                validator: (v) => (v == null || v.trim().isEmpty || parseLatLng(v.trim()) != null)
                    ? null
                    : L.t('portfolio.bicim_41_0082_28_9784')),
            textField(_notlar, L.t('portfolio.notlar'), lines: 3),
          ],
        ),
      ),
    );
  }
}
