import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ilan_ayikla.dart';
import '../l10n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// İlan sitesinden kopyalanan yazıyı yapıştır, bilgileri ayıkla, forma aktar.
/// Sonuç olarak [IlanBilgi] döner; boş dönerse form değişmez.
class IlanAktarScreen extends StatefulWidget {
  const IlanAktarScreen({super.key});

  @override
  State<IlanAktarScreen> createState() => _IlanAktarScreenState();
}

class _IlanAktarScreenState extends State<IlanAktarScreen> {
  final _metin = TextEditingController();
  IlanBilgi? _b;

  @override
  void dispose() {
    _metin.dispose();
    super.dispose();
  }

  Future<void> _yapistir() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text == null || d!.text!.trim().isEmpty) {
      if (mounted) snack(context, L.t('ilan.pano_bos'));
      return;
    }
    setState(() {
      _metin.text = d.text!;
      _b = null;
    });
  }

  String _evetHayir(bool? v) => v == null ? '' : (v ? L.t('widgets.var') : L.t('widgets.yok'));

  @override
  Widget build(BuildContext context) {
    final b = _b;
    return Scaffold(
      appBar: AppBar(title: Text(L.t('ilan.baslik'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(L.t('ilan.aciklama'), style: TextStyle(color: Renk.soluk, fontSize: 13)),
          const SizedBox(height: 10),
          TextField(
            controller: _metin,
            minLines: 6,
            maxLines: 12,
            onChanged: (_) => setState(() => _b = null),
            decoration: InputDecoration(hintText: L.t('ilan.ipucu')),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _yapistir,
                  icon: const Icon(Icons.content_paste),
                  label: Text(L.t('ilan.yapistir')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _metin.text.trim().isEmpty ? null : () => setState(() => _b = IlanAyikla.coz(_metin.text)),
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(L.t('ilan.ayikla')),
                ),
              ),
            ],
          ),
          if (b != null) ...[
            SectionTitle(L.t('ilan.bulunanlar'), trailing: Text('${b.dolu} / ${IlanBilgi.toplam}')),
            for (final (k, v) in [
              (L.t('portfolio.baslik'), b.baslik),
              (L.t('portfolio.tur'), b.tur == null ? null : mulkTurleri[b.tur]),
              (
                L.t('ilan.islem'),
                b.islem == null ? null : L.t(b.islem == 'kiralik' ? 'portfolio.kiralik' : 'portfolio.satilik'),
              ),
              (L.t('portfolio.fiyat'), b.fiyat == null ? null : tl(b.fiyat!)),
              (L.t('portfolio.il'), b.il),
              (L.t('portfolio.ilce'), b.ilce),
              (L.t('portfolio.mahalle'), b.mahalle),
              (L.t('portfolio.brut_alan'), b.m2 == null ? null : '${b.m2!.toStringAsFixed(0)} m²'),
              (L.t('portfolio.oda'), b.oda?.toString()),
              (L.t('portfolio.bulundugu_kat'), b.kat?.toString()),
              (L.t('portfolio.toplam_kat'), b.toplamKat?.toString()),
              (L.t('portfolio.bina_yasi'), b.binaYasi?.toString()),
              (L.t('valuation.asansor'), b.asansor == null ? null : _evetHayir(b.asansor)),
              (L.t('ilan.otopark'), b.otopark == null ? null : _evetHayir(b.otopark)),
              (L.t('portfolio.ada'), b.ada),
              (L.t('portfolio.parsel'), b.parsel),
            ])
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(k, style: TextStyle(color: Renk.soluk)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text(
                        v ?? L.t('ilan.bulunamadi'),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, color: v == null ? Renk.soluk : Renk.lacivert),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      v == null ? Icons.help_outline : Icons.check,
                      size: 18,
                      color: v == null ? Colors.orange : const Color(0xFF16A36A),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(L.t('ilan.kontrol'), style: TextStyle(fontSize: 12, color: Renk.soluk)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: b.dolu == 0 ? null : () => Navigator.pop(context, b),
              child: Text(L.t('ilan.forma_aktar')),
            ),
          ],
        ],
      ),
    );
  }
}
