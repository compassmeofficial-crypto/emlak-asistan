import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../widgets.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ortak.dart';
import 'ag/ag_ui.dart';
import 'ortak.dart';

/// Hangi konuşmanın açık olduğu (zarfa tıklanınca dışarıdan seçilir).
final acikKonusma = ValueNotifier<String>('grup');

/// Masaüstü mesajlar: ofis grubu (talimat, bilgilendirme), birebir yazışma, dosya ve ortak klasör.
class MMesajlar extends StatefulWidget {
  const MMesajlar({super.key});
  @override
  State<MMesajlar> createState() => _MMesajlarState();
}

class _MMesajlarState extends State<MMesajlar> {
  final _ara = TextEditingController();

  @override
  void dispose() {
    _ara.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    if (!m.ofis) return Bosluk(L.t('ag.mesaj_ofis_yok'), ikon: Icons.forum_outlined);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SayfaBasligi(L.t('ag.mesajlar'), alt: L.t('ag.mesajlar_alt')),
        const SizedBox(height: 14),
        Expanded(
          child: ValueListenableBuilder<String>(
            valueListenable: acikKonusma,
            builder:
                (context, konusma, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 340, child: _Liste(secili: konusma, ara: _ara)),
                    const SizedBox(width: 14),
                    Expanded(child: _Sohbet(key: ValueKey(konusma), konusma: konusma)),
                    const SizedBox(width: 14),
                    const SizedBox(width: 330, child: _Yan()),
                  ],
                ),
          ),
        ),
      ],
    );
  }
}

class _Liste extends StatelessWidget {
  const _Liste({required this.secili, required this.ara});
  final String secili;
  final TextEditingController ara;

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final durum = {for (final k in m.kisiler) k.kullanici: k};
    final kisiler = {...m.adlar.keys, ...m.kisiler.map((k) => k.kullanici)}..remove(m.ben);
    final q = ara.text.trim().toLowerCase();
    AgMesaj? son(String k) {
      final l = m.mesajlar.where((x) => x.konusma(m.ben) == k);
      return l.isEmpty ? null : l.reduce((a, b) => a.zaman.isAfter(b.zaman) ? a : b);
    }

    Widget satir(String k, {required bool grup}) {
      final s = son(k);
      final n = m.okunmamisKonusma(k);
      final ad = grup ? L.t('ag.ofis_grubu') : m.ad(k);
      final d = durum[k];
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: secili == k ? const Color(0x1AE9B94E) : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: secili == k ? const Color(0x80E9B94E) : Colors.transparent),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => acikKonusma.value = k,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        grup
                            ? Container(
                              decoration: BoxDecoration(
                                gradient: MR.altinGradyan,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Center(child: Icon(Icons.campaign_rounded, color: MR.lacivert)),
                            )
                            : Avatar(ad, boyut: 40, anahtar: k),
                        if (!grup)
                          Positioned(
                            right: -1,
                            bottom: -1,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: d?.cevrimici == true ? MR.yesil : MR.etiket,
                                border: Border.all(color: const Color(0xFF0B1C36), width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                ad,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                            ),
                            if (s != null)
                              Text(_kisaZaman(s.zaman), style: const TextStyle(color: MR.soluk, fontSize: 11)),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s == null
                                    ? (grup
                                        ? L.t('ag.grup_aciklama')
                                        : (d?.cevrimici == true ? L.t('ag.cevrimici') : L.t('ag.cevrimdisi')))
                                    : _ozet(m, s),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: n > 0 ? Colors.white : MR.soluk, fontSize: 12),
                              ),
                            ),
                            if (n > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                decoration: BoxDecoration(color: MR.kirmizi, borderRadius: BorderRadius.circular(999)),
                                child: Text(
                                  '$n',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final siralama =
        kisiler.where((k) => q.isEmpty || m.ad(k).toLowerCase().contains(q)).toList()..sort((a, b) {
          final sa = son(a)?.zaman, sb = son(b)?.zaman;
          if (sa != null || sb != null) return (sb ?? DateTime(0)).compareTo(sa ?? DateTime(0));
          return m.ad(a).compareTo(m.ad(b));
        });
    return Panel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('ag.mesajlar'), altBosluk: 10),
          TextField(
            controller: ara,
            onChanged: (_) => (context as Element).markNeedsBuild(),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: girisSusu(
              ipucu: L.t('ag.kisi_ara'),
              onSimge: const Icon(Icons.search_rounded, color: MR.soluk, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          satir('grup', grup: true),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
            child: Text(
              L.t('ag.kisiler').toUpperCase(),
              style: const TextStyle(fontSize: 11, letterSpacing: 1.4, color: MR.etiket, fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            child:
                siralama.isEmpty
                    ? SolukYazi(L.t('ag.kisi_yok'))
                    : ListView(children: [for (final k in siralama) satir(k, grup: false)]),
          ),
        ],
      ),
    );
  }

  static String _kisaZaman(DateTime z) {
    final n = DateTime.now();
    if (z.year == n.year && z.month == n.month && z.day == n.day) return DateFormat.Hm(L.intlYerel).format(z);
    return DateFormat('d MMM', L.intlYerel).format(z);
  }

  static String _ozet(AgMotor m, AgMesaj s) {
    final kim = s.kimden == m.ben ? L.t('ag.sen') : m.ad(s.kimden).split(' ').first;
    final metin = s.ekler.isNotEmpty && s.metin.isEmpty ? s.ekler.first.ad : s.metin;
    return '$kim: $metin';
  }
}

class _Sohbet extends StatefulWidget {
  const _Sohbet({super.key, required this.konusma});
  final String konusma;
  @override
  State<_Sohbet> createState() => _SohbetState();
}

class _SohbetState extends State<_Sohbet> {
  final _metin = TextEditingController();
  final _kaydir = ScrollController();
  String _tur = 'mesaj';
  final _dosyalar = <({String yol, String tablo, int kayit, String bolum})>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => AgMotor.ornek.okundu(widget.konusma));
  }

  @override
  void dispose() {
    _metin.dispose();
    _kaydir.dispose();
    super.dispose();
  }

  Future<void> _dosyaSec() async {
    final sec = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (sec == null || !mounted) return;
    final yollar = [
      for (final f in sec.files)
        if (f.path != null) f.path!,
    ];
    if (yollar.isEmpty) return;
    final hedef = await _hedefSor(context);
    if (hedef == null) return;
    setState(() {
      for (final y in yollar) {
        _dosyalar.add((yol: y, tablo: hedef.$1, kayit: hedef.$2, bolum: hedef.$3));
      }
    });
  }

  Future<void> _gonder() async {
    final t = _metin.text.trim();
    if (t.isEmpty && _dosyalar.isEmpty) return;
    final m = AgMotor.ornek;
    final d = List.of(_dosyalar);
    _metin.clear();
    setState(_dosyalar.clear);
    await m.mesajGonder(widget.konusma, _tur, t, dosyalar: d);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final grup = widget.konusma == 'grup';
    final l = [
      for (final x in m.mesajlar)
        if (x.konusma(m.ben) == widget.konusma) x,
    ]..sort((a, b) => a.zaman.compareTo(b.zaman));
    if (l.any((x) => x.kimden != m.ben && !x.okuyanlar.contains(m.ben))) {
      WidgetsBinding.instance.addPostFrameCallback((_) => m.okundu(widget.konusma));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_kaydir.hasClients) _kaydir.jumpTo(_kaydir.position.maxScrollExtent);
    });
    final uyeSayisi = m.adlar.length + 1;
    final cevrimici = m.kisiler.where((k) => k.cevrimici).length + 1;
    final kisi = m.kisiler.where((k) => k.kullanici == widget.konusma).firstOrNull;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              grup
                  ? Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(gradient: MR.altinGradyan, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.campaign_rounded, color: MR.lacivert),
                  )
                  : Avatar(m.ad(widget.konusma), boyut: 42, anahtar: widget.konusma),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      grup ? L.t('ag.ofis_grubu') : m.ad(widget.konusma),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                    Text(
                      grup
                          ? L.t('ag.grup_alt', {'n': uyeSayisi, 'c': cevrimici})
                          : (kisi?.cevrimici == true ? L.t('ag.cevrimici') : L.t('ag.cevrimdisi')),
                      style: TextStyle(color: kisi?.cevrimici == true ? MR.yesil : MR.soluk, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: MR.cizgi),
          Expanded(
            child:
                l.isEmpty
                    ? Bosluk(L.t('ag.ilk_mesaj'), ikon: Icons.chat_bubble_outline_rounded)
                    : ListView.builder(
                      controller: _kaydir,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      itemCount: l.length,
                      itemBuilder: (context, i) => _Balon(mesaj: l[i], grup: grup),
                    ),
          ),
          if (_dosyalar.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final d in _dosyalar)
                    InputChip(
                      avatar: DosyaSimgesi(d.yol.split(RegExp(r'[\\/]')).last, boyut: 22),
                      label: Text(
                        '${d.yol.split(RegExp(r'[\\/]')).last} → ${_hedefAdi(context, d.tablo, d.kayit, d.bolum)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      onDeleted: () => setState(() => _dosyalar.remove(d)),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              if (grup && m.yonetici) ...[
                Bolmeli(
                  secenekler: [L.t('ag.tur_mesaj'), L.t('ag.tur_talimat'), L.t('ag.tur_bilgi')],
                  secili: const ['mesaj', 'talimat', 'bilgi'].indexOf(_tur),
                  onSec: (i) => setState(() => _tur = const ['mesaj', 'talimat', 'bilgi'][i]),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextField(
                  controller: _metin,
                  minLines: 1,
                  maxLines: 4,
                  style: const TextStyle(color: Colors.white),
                  onSubmitted: (_) => _gonder(),
                  textInputAction: TextInputAction.send,
                  decoration: girisSusu(
                    ipucu:
                        _tur == 'talimat'
                            ? L.t('ag.talimat_yaz')
                            : (_tur == 'bilgi' ? L.t('ag.bilgi_yaz') : L.t('ag.mesaj_yaz')),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: L.t('ag.dosya_ekle'),
                onPressed: _dosyaSec,
                icon: const Icon(Icons.attach_file_rounded),
              ),
              const SizedBox(width: 6),
              AltinDugme('➤', onTap: _gonder, yukseklik: 46),
            ],
          ),
        ],
      ),
    );
  }
}

String _hedefAdi(BuildContext context, String tablo, int kayit, String bolum) {
  final s = context.read<AppState>();
  if (tablo == 'mulk') {
    return '${s.mulkById(kayit)?.baslik ?? ''} › ${bolum == 'foto' ? L.t('ag.fotograflar') : L.t('ag.dosyalar')}';
  }
  if (tablo == 'musteri') return '${s.musteriById(kayit)?.ad ?? ''} › ${L.t('ag.dosyalar')}';
  return L.t('ag.gelenler');
}

/// Dosyanın alıcıda nereye kaydedileceğini sorar: (tablo, kayıt, bölüm).
Future<(String, int, String)?> _hedefSor(BuildContext context) async {
  final s = context.read<AppState>();
  String tablo = '';
  int? kayit;
  String bolum = 'belge';
  return showDialog<(String, int, String)>(
    context: context,
    builder:
        (ctx) => StatefulBuilder(
          builder:
              (ctx, yenile) => AlertDialog(
                title: Text(L.t('ag.nereye_ait')),
                content: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<String>(
                        segments: [
                          ButtonSegment(value: '', label: Text(L.t('ag.genel'))),
                          ButtonSegment(value: 'mulk', label: Text(L.t('masaustu.mulk'))),
                          ButtonSegment(value: 'musteri', label: Text(L.t('main.musteriler'))),
                        ],
                        selected: {tablo},
                        onSelectionChanged:
                            (v) => yenile(() {
                              tablo = v.first;
                              kayit = null;
                            }),
                      ),
                      const SizedBox(height: 12),
                      if (tablo == 'mulk')
                        DropdownButtonFormField<int>(
                          initialValue: kayit,
                          isExpanded: true,
                          hint: Text(L.t('masaustu.mulk')),
                          items: [
                            for (final x in s.mulkler)
                              DropdownMenuItem(value: x.id, child: Text(x.baslik, overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) => yenile(() => kayit = v),
                        ),
                      if (tablo == 'musteri')
                        DropdownButtonFormField<int>(
                          initialValue: kayit,
                          isExpanded: true,
                          hint: Text(L.t('main.musteriler')),
                          items: [
                            for (final x in s.musteriler)
                              DropdownMenuItem(value: x.id, child: Text(x.ad, overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) => yenile(() => kayit = v),
                        ),
                      if (tablo == 'mulk') ...[
                        const SizedBox(height: 12),
                        SegmentedButton<String>(
                          segments: [
                            ButtonSegment(value: 'belge', label: Text(L.t('ag.dosyalar'))),
                            ButtonSegment(value: 'foto', label: Text(L.t('ag.fotograflar'))),
                          ],
                          selected: {bolum},
                          onSelectionChanged: (v) => yenile(() => bolum = v.first),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(L.t('ag.nereye_not'), style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('giris.geri'))),
                  FilledButton(
                    onPressed:
                        tablo.isNotEmpty && kayit == null ? null : () => Navigator.pop(ctx, (tablo, kayit ?? 0, bolum)),
                    child: Text(L.t('ag.ekle')),
                  ),
                ],
              ),
        ),
  );
}

class _Balon extends StatelessWidget {
  const _Balon({required this.mesaj, required this.grup});
  final AgMesaj mesaj;
  final bool grup;

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final ben = mesaj.kimden == m.ben;
    final saat = DateFormat('d MMM HH:mm', L.intlYerel).format(mesaj.zaman);
    final ekler = [for (final e in mesaj.ekler) _EkSatiri(ek: e, mesaj: mesaj)];
    if (mesaj.tur == 'talimat' || mesaj.tur == 'bilgi') {
      final talimat = mesaj.tur == 'talimat';
      final renk = talimat ? MR.altin : MR.mavi;
      final digerleri = {...m.adlar.keys}..remove(mesaj.kimden);
      final okudu = [
        for (final k in digerleri)
          if (mesaj.okuyanlar.contains(k)) m.ad(k).split(' ').first,
      ];
      final okumadi = [
        for (final k in digerleri)
          if (!mesaj.okuyanlar.contains(k)) m.ad(k).split(' ').first,
      ];
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(colors: [renk.withValues(alpha: 0.18), renk.withValues(alpha: 0.05)]),
          border: Border.all(color: renk.withValues(alpha: 0.6), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: renk, borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(talimat ? Icons.campaign_rounded : Icons.info_outline_rounded, size: 14, color: MR.lacivert),
                      const SizedBox(width: 4),
                      Text(
                        talimat ? L.t('ag.tur_talimat').toUpperCase() : L.t('ag.tur_bilgi').toUpperCase(),
                        style: const TextStyle(color: MR.lacivert, fontWeight: FontWeight.w900, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  m.ad(mesaj.kimden),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                ),
                const Spacer(),
                Text(saat, style: const TextStyle(color: MR.soluk, fontSize: 11.5)),
              ],
            ),
            const SizedBox(height: 8),
            Text(mesaj.metin, style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.5)),
            ...ekler,
            if (talimat) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  if (okudu.isNotEmpty)
                    Text(
                      '✓ ${L.t('ag.okudu')}: ${okudu.join(', ')}',
                      style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  if (okumadi.isNotEmpty)
                    Text(
                      '  · ${L.t('ag.okumadi')}: ${okumadi.join(', ')}',
                      style: const TextStyle(color: MR.soluk, fontSize: 12),
                    ),
                  const Spacer(),
                  if (!ben && !mesaj.okuyanlar.contains(m.ben))
                    CizgiDugme(L.t('ag.okudum'), yukseklik: 34, onTap: () => m.okundu(mesaj.konusma(m.ben))),
                ],
              ),
            ],
          ],
        ),
      );
    }
    return Align(
      alignment: ben ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!ben) ...[Avatar(m.ad(mesaj.kimden), boyut: 30, anahtar: mesaj.kimden), const SizedBox(width: 8)],
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                decoration: BoxDecoration(
                  color: ben ? const Color(0x38E9B94E) : Colors.white.withValues(alpha: 0.06),
                  border: ben ? Border.all(color: const Color(0x59E9B94E)) : null,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(ben ? 16 : 4),
                    bottomRight: Radius.circular(ben ? 4 : 16),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!ben && grup)
                      Text(
                        m.ad(mesaj.kimden),
                        style: const TextStyle(color: Color(0xFF93C5FD), fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    if (mesaj.tur == 'atama')
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.push_pin_rounded, size: 16, color: MR.altinAcik),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              mesaj.metin,
                              style: const TextStyle(color: MR.altinAcik, fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      )
                    else if (mesaj.metin.isNotEmpty)
                      Text(mesaj.metin, style: const TextStyle(color: Colors.white, fontSize: 14)),
                    ...ekler,
                    const SizedBox(height: 4),
                    Text(
                      '$saat${ben ? (mesaj.bekliyor ? ' · ${L.t('ag.bekliyor')}' : (mesaj.okuyanlar.length > 1 ? ' ✓✓' : ' ✓')) : ''}',
                      style: TextStyle(color: ben ? const Color(0xFFE8D9B0) : MR.soluk, fontSize: 11),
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

class _EkSatiri extends StatelessWidget {
  const _EkSatiri({required this.ek, required this.mesaj});
  final AgEk ek;
  final AgMesaj mesaj;
  @override
  Widget build(BuildContext context) {
    final m = AgMotor.ornek;
    final ben = mesaj.kimden == m.ben;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DosyaSimgesi(ek.ad, boyut: 36),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ek.ad,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                ),
                Text(
                  '${boyutMetni(ek.boyut)} · ${_hedefAdi(context, ek.tablo, ek.kayit, ek.bolum)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: MR.soluk, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => dosyaAc(context, ek),
            child: Text(L.t('ag.ac'), style: const TextStyle(color: MR.altinAcik, fontWeight: FontWeight.w800)),
          ),
          if (!ben)
            TextButton(
              onPressed: () async {
                final yerler = await m.ekleriKaydet(mesaj);
                if (context.mounted) snack(context, L.t('ag.kaydedildi', {'yer': yerler.toSet().join(', ')}));
              },
              child: Text(
                L.t('ag.indir'),
                style: const TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}

class _Yan extends StatelessWidget {
  const _Yan();
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final durum = {for (final k in m.kisiler) k.kullanici: k};
    final uyeler = {m.ben: m.benAd, ...m.adlar};
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('ag.uyeler'), sag: SolukYazi('${uyeler.length}')),
          for (final e in uyeler.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Avatar(e.value.isEmpty ? e.key : e.value, boyut: 30, anahtar: e.key),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      e.value.isEmpty ? e.key : e.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  Text(
                    e.key == m.ben || durum[e.key]?.cevrimici == true
                        ? '● ${L.t('ag.cevrimici')}'
                        : '○ ${L.t('ag.cevrimdisi')}',
                    style: TextStyle(
                      color: e.key == m.ben || durum[e.key]?.cevrimici == true ? MR.yesil : MR.etiket,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(color: MR.cizgi, height: 20),
          PanelBaslik(
            L.t('ag.ortak_klasor'),
            altBosluk: 8,
            sag: InkWell(
              onTap: () async {
                final sec = await FilePicker.platform.pickFiles(allowMultiple: true);
                if (sec == null) return;
                for (final f in sec.files) {
                  if (f.path == null) continue;
                  final r = await m.ortakEkle(File(f.path!));
                  if (r != null && context.mounted) snack(context, L.t('ag.cevrimdisi_dosya'));
                }
              },
              child: const Icon(Icons.add_circle_outline_rounded, color: MR.altin),
            ),
          ),
          Expanded(
            child:
                m.ortak.isEmpty
                    ? SolukYazi(L.t('ag.ortak_bos'))
                    : ListView(
                      children: [
                        for (final r in m.ortak)
                          InkWell(
                            onTap:
                                () => dosyaAc(
                                  context,
                                  AgEk(
                                    anahtar: r['anahtar'] as String? ?? '',
                                    ad: r['ad'] as String? ?? '',
                                    boyut: (r['boyut'] as int?) ?? 0,
                                  ),
                                ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  DosyaSimgesi(r['ad'] as String? ?? '', boyut: 32),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r['ad'] as String? ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                        Text(
                                          '${m.ad(r['yukleyen'] as String? ?? '')} · ${fmtDate(DateTime.fromMillisecondsSinceEpoch((r['zaman'] as int?) ?? 0))}',
                                          style: const TextStyle(color: MR.soluk, fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
          ),
          const Divider(color: MR.cizgi, height: 20),
          PanelBaslik(L.t('ag.gelenler'), altBosluk: 6),
          SizedBox(
            height: 120,
            child: FutureBuilder<List<Map<String, Object?>>>(
              future: m.gelenler(),
              builder: (context, snap) {
                final l = snap.data ?? const [];
                if (l.isEmpty) return SolukYazi(L.t('ag.gelen_yok'));
                return ListView(
                  children: [
                    for (final r in l)
                      InkWell(
                        onTap: () => openUri(context, Uri.file(r['yol'] as String? ?? '')),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '${r['ad']} · ${m.ad(r['gonderen'] as String? ?? '')} · ${DateFormat('dd.MM.yyyy HH:mm', L.intlYerel).format(DateTime.fromMillisecondsSinceEpoch((r['zaman'] as int?) ?? 0))}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: MR.ikincil, fontSize: 12),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
