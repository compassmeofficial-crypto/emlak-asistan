import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import '../magaza.dart';

/// Toplu mesaj: müşteri seç, kişiye özel mesaj hazırla, her kişi için WhatsApp'ı (ya da SMS'i)
/// hazır mesajla sırayla aç. WhatsApp otomatik toplu gönderime izin vermez; gönderen kullanıcıdır.
class TopluMesajScreen extends StatefulWidget {
  const TopluMesajScreen({super.key, this.mulk});

  /// Verilirse bu mülke uyan talepleri olan müşteriler seçili gelir ve mesaj mülkü anlatır.
  final Mulk? mulk;

  @override
  State<TopluMesajScreen> createState() => _TopluMesajScreenState();
}

/// Mesajdaki alanlar kişiye ve mülke göre doldurulur.
String topluMesajDoldur(String sablon, {required Musteri k, Mulk? mulk, required String danisman}) {
  final ad = k.ad.trim().split(RegExp(r'\s+')).first;
  return sablon
      .replaceAll('{ad}', ad)
      .replaceAll('{mulk}', mulk?.baslik ?? '')
      .replaceAll('{fiyat}', mulk == null || mulk.fiyat <= 0 ? '' : tl(mulk.fiyat))
      .replaceAll('{ilce}', mulk?.ilce ?? '')
      .replaceAll('{danisman}', danisman)
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .trim();
}

class _TopluMesajScreenState extends State<TopluMesajScreen> {
  String _asama = 'hepsi';
  String _tur = 'hepsi';
  bool _sadeceUyan = false;
  String _kanal = 'wa';
  final _mesaj = TextEditingController();
  final Set<int> _secili = {};
  final Set<int> _gonderilen = {};
  final Set<int> _atlanan = {};
  List<Musteri>? _kuyruk; // gönderim başladıysa sıra
  int _sira = 0;

  static const _sablonAnahtarlari = ['toplu.sablon_portfoy', 'toplu.sablon_fiyat', 'toplu.sablon_genel'];

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _sadeceUyan = widget.mulk != null;
    _mesaj.text = L.t(widget.mulk != null ? 'toplu.sablon_portfoy' : 'toplu.sablon_genel');
    for (final k in _adaylar(s)) {
      if (k.telefon.trim().isNotEmpty) _secili.add(k.id!);
    }
  }

  @override
  void dispose() {
    _mesaj.dispose();
    super.dispose();
  }

  List<Musteri> _adaylar(AppState s) {
    final uyan = widget.mulk == null ? <int>{} : {for (final r in s.eslesmelerMulk(widget.mulk!)) r.talep.musteriId};
    return [
      for (final k in s.musteriler)
        if (k.id != null &&
            (_asama == 'hepsi' || k.asama == _asama) &&
            (_tur == 'hepsi' || k.tur == _tur) &&
            (!_sadeceUyan || uyan.contains(k.id)))
          k,
    ];
  }

  Uri _adres(Musteri k, String metin) =>
      _kanal == 'wa'
          ? Uri.parse('https://wa.me/${waNumber(k.telefon)}?text=${Uri.encodeComponent(metin)}')
          : kApple
              // iPhone gövdeyi "&body=" ile alır; boşluklar "+" değil %20 olmalı.
              ? Uri.parse('sms:${k.telefon.replaceAll(RegExp(r'[^\d+]'), '')}&body=${Uri.encodeComponent(metin)}')
              : Uri(scheme: 'sms', path: k.telefon.replaceAll(RegExp(r'[^\d+]'), ''), queryParameters: {'body': metin});

  Future<void> _gonder(AppState s, Musteri k) async {
    final metin = topluMesajDoldur(_mesaj.text, k: k, mulk: widget.mulk, danisman: s.adSoyad);
    await openUri(context, _adres(k, metin));
    await s.addAktivite(
      Aktivite(
        musteriId: k.id,
        mulkId: widget.mulk?.id,
        tur: 'not',
        not: '${L.t(_kanal == 'wa' ? 'toplu.kayit_wa' : 'toplu.kayit_sms')}: $metin',
      ),
    );
    setState(() {
      _gonderilen.add(k.id!);
      _sira++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final kuyruk = _kuyruk;
    return Scaffold(
      appBar: AppBar(title: Text(L.t('toplu.baslik'))),
      body: kuyruk == null ? _secim(s) : _gonderim(s, kuyruk),
    );
  }

  Widget _secim(AppState s) {
    final adaylar = _adaylar(s);
    final telefonlu = adaylar.where((k) => k.telefon.trim().isNotEmpty).toList();
    final secilen = telefonlu.where((k) => _secili.contains(k.id)).toList();
    final ornek = secilen.isEmpty ? null : secilen.first;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        SectionTitle(L.t('toplu.kimlere'), trailing: Text(L.t('toplu.n_secili', {'n': secilen.length}))),
        if (widget.mulk != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _sadeceUyan,
            title: Text(L.t('toplu.sadece_uyan')),
            subtitle: Text(widget.mulk!.baslik),
            onChanged: (v) => setState(() => _sadeceUyan = v),
          ),
        ChipSelect(
          label: L.t('customers.asama'),
          options: {'hepsi': L.t('customers.hepsi'), ...asamalar},
          value: _asama,
          onChanged: (v) => setState(() => _asama = v),
        ),
        ChipSelect(
          label: L.t('portfolio.tur'),
          options: {'hepsi': L.t('customers.hepsi'), ...musteriTurleri},
          value: _tur,
          onChanged: (v) => setState(() => _tur = v),
        ),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() => _secili.addAll([for (final k in telefonlu) k.id!])),
              child: Text(L.t('toplu.hepsini_sec')),
            ),
            TextButton(onPressed: () => setState(_secili.clear), child: Text(L.t('toplu.temizle'))),
          ],
        ),
        for (final k in adaylar)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _secili.contains(k.id) && k.telefon.trim().isNotEmpty,
            onChanged:
                k.telefon.trim().isEmpty
                    ? null
                    : (v) => setState(() => v == true ? _secili.add(k.id!) : _secili.remove(k.id)),
            secondary: Avatar(k.ad, boyut: 36),
            title: Text(k.ad),
            subtitle: Text(
              k.telefon.trim().isEmpty
                  ? L.t('toplu.telefon_yok')
                  : '${musteriTurleri[k.tur] ?? k.tur} · ${asamalar[k.asama] ?? k.asama} · ${k.telefon}',
            ),
          ),
        if (adaylar.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(L.t(s.musteriler.isEmpty ? 'toplu.musteri_yok' : 'toplu.kimse_yok'), style: TextStyle(color: Renk.soluk)),
          ),
        SectionTitle(L.t('toplu.mesaj')),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('WhatsApp'),
              selected: _kanal == 'wa',
              onSelected: (_) => setState(() => _kanal = 'wa'),
            ),
            ChoiceChip(
              label: const Text('SMS'),
              selected: _kanal == 'sms',
              onSelected: (_) => setState(() => _kanal = 'sms'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final a in _sablonAnahtarlari)
              ActionChip(label: Text(L.t('${a}_ad')), onPressed: () => setState(() => _mesaj.text = L.t(a))),
            if ((s.ayar['toplu_sablon'] ?? '').isNotEmpty)
              ActionChip(
                label: Text(L.t('toplu.kendi_sablonum')),
                onPressed: () => setState(() => _mesaj.text = s.ayar['toplu_sablon']!),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _mesaj,
          maxLines: 6,
          minLines: 4,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(helperText: L.t('toplu.alanlar'), helperMaxLines: 2),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              await s.setAyar('toplu_sablon', _mesaj.text);
              if (mounted) snack(context, L.t('toplu.sablon_kaydedildi'));
            },
            icon: const Icon(Icons.bookmark_add_outlined),
            label: Text(L.t('toplu.sablon_kaydet')),
          ),
        ),
        if (ornek != null) ...[
          Text(L.t('toplu.onizleme', {'ad': ornek.ad}), style: TextStyle(fontSize: 12, color: Renk.soluk)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFE7F8EE), borderRadius: BorderRadius.circular(12)),
            child: Text(
              topluMesajDoldur(_mesaj.text, k: ornek, mulk: widget.mulk, danisman: s.adSoyad),
              style: const TextStyle(color: Color(0xFF1B2A22)),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: Renk.altinYazi),
            const SizedBox(width: 8),
            Expanded(child: Text(L.t('toplu.izin'), style: TextStyle(fontSize: 13, color: Renk.altinYazi))),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed:
              secilen.isEmpty || _mesaj.text.trim().isEmpty
                  ? null
                  : () => setState(() {
                    _kuyruk = secilen;
                    _sira = 0;
                    _gonderilen.clear();
                    _atlanan.clear();
                  }),
          icon: const Icon(Icons.send_rounded),
          label: Text(L.t('toplu.basla', {'n': secilen.length})),
        ),
        const SizedBox(height: 8),
        Text(L.t('toplu.aciklama'), style: TextStyle(fontSize: 12, color: Renk.soluk)),
      ],
    );
  }

  Widget _gonderim(AppState s, List<Musteri> kuyruk) {
    final bitti = _sira >= kuyruk.length;
    final k = bitti ? null : kuyruk[_sira];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: kuyruk.isEmpty ? 1 : _sira / kuyruk.length, minHeight: 8),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${_sira.clamp(0, kuyruk.length)} / ${kuyruk.length}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (k != null)
          Kart(
            child: Column(
              children: [
                Text(
                  L.t('toplu.siradaki'),
                  style: TextStyle(fontSize: 12, color: Renk.soluk, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Avatar(k.ad, boyut: 52),
                const SizedBox(height: 6),
                Text(k.ad, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text(L.numara(k.telefon), style: TextStyle(color: Renk.soluk)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFE7F8EE), borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    topluMesajDoldur(_mesaj.text, k: k, mulk: widget.mulk, danisman: s.adSoyad),
                    style: const TextStyle(color: Color(0xFF1B2A22)),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: _kanal == 'wa' ? FilledButton.styleFrom(backgroundColor: const Color(0xFF1FA855)) : null,
                    onPressed: () => _gonder(s, k),
                    icon: const Icon(Icons.send_rounded),
                    label: Text(L.t(_kanal == 'wa' ? 'toplu.wa_ac' : 'toplu.sms_ac')),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            () => setState(() {
                              _atlanan.add(k.id!);
                              _sira++;
                            }),
                        child: Text(L.t('toplu.atla')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _kuyruk = null),
                        child: Text(L.t('toplu.durdur')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          Kart(
            child: Column(
              children: [
                const Icon(Icons.check_circle, color: Color(0xFF16A36A), size: 48),
                const SizedBox(height: 8),
                Text(
                  L.t('toplu.bitti', {'n': _gonderilen.length, 'a': _atlanan.length}),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => Navigator.pop(context), child: Text(L.t('toplu.kapat'))),
              ],
            ),
          ),
        if (_gonderilen.isNotEmpty || _atlanan.isNotEmpty) SectionTitle(L.t('toplu.gonderilenler')),
        for (final m in kuyruk.take(_sira))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Avatar(m.ad, boyut: 32),
            title: Text(m.ad),
            trailing: Text(
              _gonderilen.contains(m.id) ? '✓ ${L.t('toplu.gonderildi')}' : L.t('toplu.atlandi'),
              style: TextStyle(
                color: _gonderilen.contains(m.id) ? const Color(0xFF16A36A) : Renk.soluk,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}
