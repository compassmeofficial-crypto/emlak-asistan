import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../arac_kaydi.dart';
import '../../l10n.dart';
import '../aura/tur_hedef.dart';
import '../ortak.dart';
import 'asistan_motor.dart';

const _resim = 'assets/asistan/asistan.jpg';
const _yuz = 'assets/asistan/yuz.jpg';
const _panelRenk = Color(0xFF0D2242);
const _balonRenk = Color(0xFF12305A);

String _gb(int bayt) => '${L.sayi(bayt / 1e9, 1)} GB';

/// Asistan katmanı: ilk açılışta tanıtım, sonra sağ altta küçük asistan ve açılır sohbet paneli.
class AsistanKatmani extends StatefulWidget {
  const AsistanKatmani({super.key});

  /// Ctrl+J ve diğer yerler paneli buradan açıp kapatır.
  static final panelAcik = ValueNotifier<bool>(false);

  @override
  State<AsistanKatmani> createState() => _AsistanKatmaniState();
}

class _AsistanKatmaniState extends State<AsistanKatmani> {
  final m = AsistanMotor.ornek;
  bool _balon = true;
  int? _adim; // tanıtım adımı; null = tanıtım yok
  bool _kuculuyor = false;

  @override
  void initState() {
    super.initState();
    AsistanKatmani.panelAcik.addListener(_paneliIzle);
    TurDurumu.acik.addListener(_turIzle);
    final s = context.read<AppState>();
    if (s.ayar['asistan_tanitim'] != '1') _adim = 0;
  }

  @override
  void dispose() {
    AsistanKatmani.panelAcik.removeListener(_paneliIzle);
    TurDurumu.acik.removeListener(_turIzle);
    super.dispose();
  }

  /// Turda Aura kendini zaten tanıttı; tur bitince tanıtım indirme adımından sürer.
  void _turIzle() {
    if (!mounted) return;
    if (TurDurumu.acik.value) {
      AsistanKatmani.panelAcik.value = false;
    } else if (_adim == 0) {
      _adim = 1;
    }
    setState(() {});
  }

  void _paneliIzle() {
    if (!mounted) return;
    if (AsistanKatmani.panelAcik.value) {
      _balon = false;
      // Daha önce indirildiyse internete çıkmadan diskteki modeli açar.
      if (context.read<AppState>().ayar['asistan_model'] == '1' && m.durum == AsistanDurum.yok) {
        m.baslat(yalnizcaYukle: true);
      }
    }
    setState(() {});
  }

  Future<void> _tanitimiBitir({bool indir = false}) async {
    setState(() => _kuculuyor = true);
    await context.read<AppState>().setAyar('asistan_tanitim', '1');
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    setState(() {
      _adim = null;
      _kuculuyor = false;
    });
    if (indir) {
      AsistanKatmani.panelAcik.value = true;
      indirVeKaydet(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (_adim == null && !_kuculuyor && s.ayar['asistan_tanitim'] == '0') {
      _adim = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => AsistanKatmani.panelAcik.value = false);
    }
    if (TurDurumu.acik.value) return const SizedBox.shrink();
    final acik = AsistanKatmani.panelAcik.value;
    // Katman kabuğun Scaffold'u dışında durur; düğmeler ve dokunma efektleri için saydam Material.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
      children: [
        if (_adim != null) Positioned.fill(child: _tanitim(context)),
        if (_adim == null && !acik)
          Positioned(
            right: 22,
            bottom: 22,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (_balon) _KoseBalonu(onKapat: () => setState(() => _balon = false)),
                const SizedBox(width: 12),
                _Avatar(boyut: 68, onTap: () => AsistanKatmani.panelAcik.value = true),
              ],
            ),
          ),
        if (acik)
          const Positioned(top: 0, right: 0, bottom: 0, width: 410, child: AsistanPaneli()),
      ],
      ),
    );
  }

  Widget _tanitim(BuildContext context) {
    final adim = _adim!;
    final boyut = MediaQuery.sizeOf(context);
    final (baslik, metin) = switch (adim) {
      0 => (L.t('asistan.tanitim_baslik'), L.t('asistan.tanitim_metin')),
      1 => (L.t('asistan.t2_baslik'), L.t('asistan.t2_metin', {'boyut': _gb(AsistanMotor.modelBayt)})),
      _ => (L.t('asistan.t3_baslik'), L.t('asistan.t3_metin')),
    };
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedOpacity(
            opacity: _kuculuyor ? 0 : 1,
            duration: const Duration(milliseconds: 400),
            child: const ColoredBox(color: Color(0xB3040A14)),
          ),
        ),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
          left: _kuculuyor ? boyut.width - 90 : boyut.width / 2 - 420,
          top: _kuculuyor ? boyut.height - 90 : boyut.height / 2 - 170,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeInOutCubic,
            width: _kuculuyor ? 68 : 340,
            height: _kuculuyor ? 68 : 340,
            child: _Avatar(boyut: _kuculuyor ? 68 : 340, buyuk: !_kuculuyor),
          ),
        ),
        if (!_kuculuyor)
          Positioned(
            left: boyut.width / 2 - 44,
            top: boyut.height / 2 - 210,
            child: Container(
              width: 470,
              padding: const EdgeInsets.fromLTRB(30, 28, 30, 22),
              decoration: BoxDecoration(
                color: _panelRenk,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: MR.altin.withValues(alpha: 0.45)),
                boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 60, offset: Offset(0, 24))],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(baslik, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2)),
                  const SizedBox(height: 12),
                  Text(metin, style: const TextStyle(color: MR.ikincil, fontSize: 15, height: 1.5)),
                  if (adim == 0) ...[
                    const SizedBox(height: 16),
                    _madde(Icons.arrow_forward_rounded, L.t('asistan.t_ekran'), L.t('asistan.t_ekran_alt')),
                    _madde(Icons.search_rounded, L.t('asistan.t_kayit'), L.t('asistan.t_kayit_alt')),
                    _madde(Icons.public_rounded, L.t('asistan.t_web'), L.t('asistan.t_web_alt')),
                    _madde(Icons.lock_outline_rounded, L.t('asistan.t_gizli'), L.t('asistan.t_gizli_alt'),
                        renk: MR.yesil),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          margin: const EdgeInsetsDirectional.only(end: 6),
                          width: i == adim ? 22 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == adim ? MR.altin : Colors.white24,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      const Spacer(),
                      if (adim < 2)
                        TextButton(onPressed: _tanitimiBitir, child: Text(L.t('asistan.atla'))),
                      const SizedBox(width: 8),
                      if (adim == 1) ...[
                        TextButton(onPressed: () => setState(() => _adim = 2), child: Text(L.t('asistan.sonra'))),
                        const SizedBox(width: 8),
                        AltinDugme(L.t('asistan.simdi_indir'), yukseklik: 44, onTap: () => _tanitimiBitir(indir: true)),
                      ] else
                        AltinDugme(
                          adim == 2 ? L.t('asistan.baslayalim') : L.t('asistan.ileri'),
                          yukseklik: 44,
                          onTap: () => adim == 2 ? _tanitimiBitir() : setState(() => _adim = adim + 1),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _madde(IconData ikon, String baslik, String alt, {Color renk = MR.altinAcik}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: renk.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
          child: Icon(ikon, size: 16, color: renk),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(baslik, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              SolukYazi(alt, boyut: 12.5),
            ],
          ),
        ),
      ],
    ),
  );
}

/// İndirmeyi başlatır; bitince bir dahaki açılışta internetsiz yüklensin diye işaretler.
Future<void> indirVeKaydet(BuildContext context) async {
  final s = context.read<AppState>();
  final ok = await AsistanMotor.ornek.baslat();
  if (ok) await s.setAyar('asistan_model', '1');
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.boyut, this.onTap, this.buyuk = false});
  final double boyut;
  final VoidCallback? onTap;
  final bool buyuk;

  @override
  Widget build(BuildContext context) {
    final govde = Container(
      width: boyut,
      height: boyut,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: MR.altin, width: buyuk ? 3 : 2),
        boxShadow: [
          BoxShadow(color: MR.altin.withValues(alpha: buyuk ? 0.25 : 0.2), blurRadius: buyuk ? 70 : 18, spreadRadius: buyuk ? 6 : 3),
        ],
        image: DecorationImage(image: AssetImage(buyuk ? _resim : _yuz), fit: BoxFit.cover),
      ),
    );
    if (onTap == null) return govde;
    return Tooltip(
      message: '${L.t('asistan.ad')} (Ctrl+J)',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Stack(
            children: [
              govde,
              Positioned(
                right: 2,
                top: 2,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: MR.yesil,
                    shape: BoxShape.circle,
                    border: Border.all(color: MR.zemin, width: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KoseBalonu extends StatelessWidget {
  const _KoseBalonu({required this.onKapat});
  final VoidCallback onKapat;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 230,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
      decoration: BoxDecoration(
        color: _balonRenk,
        border: Border.all(color: MR.altin.withValues(alpha: 0.35)),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(14),
          topRight: Radius.circular(14),
          bottomLeft: Radius.circular(14),
          bottomRight: Radius.circular(4),
        ),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 12))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(L.t('asistan.balon_baslik'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                SolukYazi(L.t('asistan.balon_alt'), boyut: 12.5, renk: MR.ikincil),
              ],
            ),
          ),
          InkWell(
            onTap: onKapat,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 16, semanticLabel: L.t('asistan.kapat'), color: MR.soluk),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sağdan açılan sohbet paneli.
class AsistanPaneli extends StatefulWidget {
  const AsistanPaneli({super.key});

  @override
  State<AsistanPaneli> createState() => _AsistanPaneliState();
}

class _AsistanPaneliState extends State<AsistanPaneli> {
  final _yazi = TextEditingController();
  final _kaydir = ScrollController();
  final _odak = FocusNode();

  @override
  void dispose() {
    _yazi.dispose();
    _kaydir.dispose();
    _odak.dispose();
    super.dispose();
  }

  void _gonder([String? metin]) {
    final t = (metin ?? _yazi.text).trim();
    if (t.isEmpty) return;
    _yazi.clear();
    AsistanMotor.ornek.gonder(t);
    _odak.requestFocus();
  }

  void _sonaKaydir() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_kaydir.hasClients) {
        _kaydir.animateTo(
          _kaydir.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return ListenableBuilder(
      listenable: AsistanMotor.ornek,
      builder: (context, _) {
        final m = AsistanMotor.ornek;
        _sonaKaydir();
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () => AsistanKatmani.panelAcik.value = false,
          },
          child: Material(
            color: _panelRenk,
            elevation: 24,
            shadowColor: Colors.black,
            child: Container(
              decoration: BoxDecoration(border: Border(left: BorderSide(color: MR.altin.withValues(alpha: 0.35)))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _baslik(context, s, m),
                  const Divider(height: 1, color: MR.cizgi),
                  Expanded(child: m.hazir ? _sohbet(m) : _HazirlikKarti(m: m)),
                  if (m.hazir) ...[
                    const Divider(height: 1, color: MR.cizgi),
                    _giris(m),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 12, color: MR.soluk),
                        const SizedBox(width: 6),
                        Expanded(child: SolukYazi(L.t('asistan.gizlilik'), boyut: 11.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _baslik(BuildContext context, AppState s, AsistanMotor m) {
    final internet = s.ayar['asistan_internet'] != '0';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Row(
        children: [
          const _Avatar(boyut: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(L.t('asistan.ad'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: m.hazir ? MR.yesil : MR.soluk,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: SolukYazi(
                        m.hazir ? L.t('asistan.durum_hazir') : L.t('asistan.durum_kurulu_degil'),
                        boyut: 12,
                        renk: m.hazir ? MR.yesil : MR.soluk,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (m.hazir)
            IconButton(
              tooltip: L.t('asistan.temizle'),
              onPressed: m.dusunuyor ? null : m.temizle,
              icon: const Icon(Icons.delete_outline_rounded, size: 20, color: MR.soluk),
            ),
          PopupMenuButton<String>(
            tooltip: L.t('asistan.ayarlar'),
            icon: const Icon(Icons.more_vert_rounded, size: 20, color: MR.soluk),
            onSelected: (v) async {
              if (v == 'internet') await s.setAyar('asistan_internet', internet ? '0' : '1');
              if (v == 'tanitim') {
                await s.setAyar('asistan_tanitim', '0');
                TurDurumu.acik.value = true;
              }
            },
            itemBuilder:
                (_) => [
                  CheckedPopupMenuItem(
                    value: 'internet',
                    checked: internet,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(L.t('asistan.internet')),
                      subtitle: Text(L.t('asistan.internet_alt')),
                    ),
                  ),
                  PopupMenuItem(value: 'tanitim', child: Text(L.t('asistan.tanitim_tekrar'))),
                ],
          ),
          IconButton(
            tooltip: L.t('asistan.kapat'),
            onPressed: () => AsistanKatmani.panelAcik.value = false,
            icon: const Icon(Icons.close_rounded, size: 20, color: MR.soluk),
          ),
        ],
      ),
    );
  }

  Widget _sohbet(AsistanMotor m) {
    return ListView(
      controller: _kaydir,
      padding: const EdgeInsets.all(16),
      children: [
        _Balon(benden: false, metin: L.t('asistan.karsilama')),
        if (m.mesajlar.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in ['asistan.oneri1', 'asistan.oneri2', 'asistan.oneri3'])
                  ActionChip(
                    label: Text(L.t(k), style: const TextStyle(color: MR.altinAcik, fontSize: 12.5)),
                    backgroundColor: Colors.transparent,
                    side: BorderSide(color: MR.altin.withValues(alpha: 0.45)),
                    shape: const StadiumBorder(),
                    onPressed: m.dusunuyor ? null : () => _gonder(L.t(k)),
                  ),
              ],
            ),
          ),
        for (final x in m.mesajlar) _Balon(benden: x.benden, metin: x.metin, yapilan: x.yapilan),
        if (m.dusunuyor) const _Yaziyor(),
      ],
    );
  }

  Widget _giris(AsistanMotor m) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _yazi,
              focusNode: _odak,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _gonder(),
              style: const TextStyle(color: MR.yazi, fontSize: 14),
              decoration: InputDecoration(
                hintText: L.t('asistan.yaz_ipucu'),
                filled: true,
                fillColor: MR.zemin,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 46,
            height: 46,
            child:
                m.dusunuyor
                    ? IconButton.outlined(
                      tooltip: L.t('asistan.durdur'),
                      onPressed: m.durdur,
                      icon: const Icon(Icons.stop_rounded, color: MR.altinAcik),
                    )
                    : IconButton.filled(
                      tooltip: L.t('asistan.gonder'),
                      style: IconButton.styleFrom(backgroundColor: MR.altin, foregroundColor: MR.lacivert),
                      onPressed: _gonder,
                      icon: const Icon(Icons.send_rounded),
                    ),
          ),
        ],
      ),
    );
  }
}

/// Model henüz yoksa: tanıtım, indirme ilerlemesi ya da hata.
class _HazirlikKarti extends StatelessWidget {
  const _HazirlikKarti({required this.m});
  final AsistanMotor m;

  @override
  Widget build(BuildContext context) {
    final indiriyor = m.durum == AsistanDurum.indiriliyor;
    final yukleniyor = m.durum == AsistanDurum.yukleniyor;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 32, 28, 20),
      child: Column(
        children: [
          const _Avatar(boyut: 116, buyuk: true),
          const SizedBox(height: 20),
          Text(
            L.t('asistan.indir_baslik'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Text(
            L.t('asistan.indir_metin'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: MR.ikincil, height: 1.5),
          ),
          const SizedBox(height: 18),
          for (final k in ['asistan.madde_internet', 'asistan.madde_veri'])
            _tik(L.t(k)),
          _tik(L.t('asistan.madde_ucretsiz', {'boyut': _gb(AsistanMotor.modelBayt)})),
          const SizedBox(height: 6),
          SolukYazi(L.t('asistan.ram_notu'), boyut: 12),
          const SizedBox(height: 18),
          if (indiriyor || yukleniyor)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: MR.zemin, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(yukleniyor ? L.t('asistan.hazirlaniyor') : L.t('asistan.indiriliyor'))),
                      if (indiriyor)
                        Text(
                          '${_gb(m.alinan)} / ${_gb(AsistanMotor.modelBayt)}',
                          style: const TextStyle(color: MR.altinAcik, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(
                      value: yukleniyor ? null : m.ilerleme,
                      minHeight: 8,
                      color: MR.altin,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SolukYazi(L.t('asistan.arka_plan'), boyut: 12),
                  if (indiriyor) ...[
                    const SizedBox(height: 12),
                    CizgiDugme(L.t('asistan.duraklat'), yukseklik: 42, onTap: m.indirmeyiDurdur),
                  ],
                ],
              ),
            )
          else ...[
            if (m.durum == AsistanDurum.hata)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  L.t('asistan.indirme_hatasi'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: MR.kirmizi),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: AltinDugme(
                m.alinan > 0 ? L.t('asistan.devam') : L.t('asistan.indir'),
                ikon: Icons.download_rounded,
                yukseklik: 48,
                onTap: () => indirVeKaydet(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tik(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        const Icon(Icons.check_rounded, size: 16, color: MR.yesil),
        const SizedBox(width: 8),
        Expanded(child: Text(t, style: const TextStyle(color: MR.ikincil))),
      ],
    ),
  );
}

class _Balon extends StatelessWidget {
  const _Balon({required this.benden, required this.metin, this.yapilan = const []});
  final bool benden;
  final String metin;
  final List<String> yapilan;

  String _rozet(String y) {
    if (y.startsWith('arac:')) return aracBul(y.substring(5))?.ad ?? y;
    if (y.startsWith('ekran:')) return L.t('asistan.rozet_ekran');
    return L.t(switch (y) {
      'filtre' => 'asistan.rozet_filtre',
      'randevu' => 'asistan.rozet_randevu',
      'web' => 'asistan.rozet_web',
      'sayfa' => 'asistan.rozet_sayfa',
      'ilan' => 'asistan.rozet_ilan',
      'akis' => 'asistan.rozet_akis',
      _ => 'asistan.rozet_kayit',
    });
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: benden ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          gradient: benden ? MR.altinGradyan : null,
          color: benden ? null : _balonRenk,
          borderRadius: BorderRadiusDirectional.only(
            topStart: Radius.circular(benden ? 14 : 4),
            topEnd: Radius.circular(benden ? 4 : 14),
            bottomStart: const Radius.circular(14),
            bottomEnd: const Radius.circular(14),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (yapilan.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final y in {for (final y in yapilan) _rozet(y)})
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_rounded, size: 14, color: MR.yesil),
                          const SizedBox(width: 4),
                          Text(y, style: const TextStyle(color: MR.yesil, fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                  ],
                ),
              ),
            SelectableText(
              metin,
              style: TextStyle(
                color: benden ? MR.lacivert : MR.yazi,
                fontWeight: benden ? FontWeight.w600 : FontWeight.w400,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Yaziyor extends StatelessWidget {
  const _Yaziyor();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: _balonRenk, borderRadius: BorderRadius.circular(14)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: MR.altin)),
            const SizedBox(width: 10),
            SolukYazi(L.t('asistan.dusunuyor'), boyut: 12.5, renk: MR.ikincil),
          ],
        ),
      ),
    );
  }
}
