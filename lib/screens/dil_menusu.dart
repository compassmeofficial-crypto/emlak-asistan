import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ulke.dart';
import '../doviz.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../theme.dart';

/// Ana ekranın üstündeki dil düğmesi: seçili dilin kısaltmasını ve adını gösterir, dokununca dil listesini açar.
class DilDugmesi extends StatelessWidget {
  const DilDugmesi({super.key});

  @override
  Widget build(BuildContext context) {
    final su = L.bilgi(L.kod);
    return Semantics(
        button: true,
        label: L.t('dil.sec'),
        child: Material(
          color: Renk.lacivertAcik,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => dilSec(context),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 12, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _DilRozeti(kod: su.kod, secili: true, boyut: 26),
                  const SizedBox(width: 8),
                  // Dar telefonda uzun dil adı ("Bahasa Indonesia") üst satırı taşırmasın.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 400 ? 104 : 200),
                    child: Text(su.yerelAd,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Renk.lacivert, fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.expand_more_rounded, size: 20, color: Renk.lacivert),
                ],
              ),
            ),
          ),
        ),
    );
  }
}

/// Dilin iki harfli kısaltmasını gösteren yuvarlak rozet.
class _DilRozeti extends StatelessWidget {
  const _DilRozeti({required this.kod, required this.secili, this.boyut = 40});
  final String kod;
  final bool secili;
  final double boyut;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: boyut,
      height: boyut,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: secili ? Renk.lacivertDolgu : Renk.notrAcik,
      ),
      child: Text(
        kod.toUpperCase(),
        style: TextStyle(
          color: secili ? Colors.white : Renk.lacivert,
          fontWeight: FontWeight.w800,
          fontSize: boyut * 0.36,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Dil listesini alttan açar: arama kutusu, her dil için kendi adı + İngilizce adı; seçilen dil
/// hemen uygulanır ve hatırlanır.
Future<void> dilSec(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Renk.zemin,
    builder: (ctx) => const _DilSecimi(),
  );
}

class _DilSecimi extends StatefulWidget {
  const _DilSecimi();

  @override
  State<_DilSecimi> createState() => _DilSecimiState();
}

class _DilSecimiState extends State<_DilSecimi> {
  String _q = '';

  bool _uyar(DilBilgi d) {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return true;
    return d.yerelAd.toLowerCase().contains(q) ||
        d.ingilizceAd.toLowerCase().contains(q) ||
        d.kod.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final liste = kDiller.where(_uyar).toList();
    final alt = MediaQuery.of(context).viewInsets.bottom;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, controller) => Padding(
        padding: EdgeInsets.only(bottom: alt),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Row(
                children: [
                  Icon(Icons.language_rounded, color: Renk.lacivert),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(L.t('dil.sec'),
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800, color: Renk.lacivert)),
                  ),
                  Text('${kDiller.length}',
                      style: TextStyle(color: Renk.soluk, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: L.t('kfe.ara'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: Renk.yuzey,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: Renk.cizgi),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: Renk.cizgi),
                  ),
                ),
              ),
            ),
            Expanded(
              child: liste.isEmpty
                  ? Center(
                      child: Icon(Icons.search_off_rounded, size: 40, color: Renk.soluk))
                  : ListView.separated(
                      controller: controller,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: liste.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) => _DilSatiri(
                        dil: liste[i],
                        secili: liste[i].kod == L.kod,
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          await L.sec(liste[i].kod);
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DilSatiri extends StatelessWidget {
  const _DilSatiri({required this.dil, required this.secili, required this.onTap});
  final DilBilgi dil;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: secili ? Renk.lacivertAcik : Renk.yuzey,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: secili ? Renk.lacivert : Renk.cizgi, width: secili ? 1.5 : 1),
          ),
          child: Row(
            children: [
              _DilRozeti(kod: dil.kod, secili: secili),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Her dil kendi yazı yönünde gösterilir (ör. Arapça sağdan sola).
                    Directionality(
                      textDirection: dil.sagdanSola ? TextDirection.rtl : TextDirection.ltr,
                      child: SizedBox(
                        width: double.infinity,
                        child: Text(dil.yerelAd,
                            textAlign: TextAlign.start,
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700, color: Renk.lacivert)),
                      ),
                    ),
                    if (dil.ingilizceAd != dil.yerelAd)
                      Text(dil.ingilizceAd,
                          style: TextStyle(fontSize: 12.5, color: Renk.soluk)),
                  ],
                ),
              ),
              if (secili) Icon(Icons.check_circle_rounded, color: Renk.lacivert),
            ],
          ),
        ),
      ),
    );
  }
}

/// PDF'in hangi dilde hazırlanacağını sordurur (uygulama dilinden bağımsız). Vazgeçilirse null.
/// [sunum] müşteri sunumu içindir: Arapça, Farsça ve Çince de listelenir.
Future<String?> pdfDiliSor(BuildContext context, {bool sunum = false}) async {
  final varsayilan = sunum ? L.sunumVarsayilan() : L.pdfVarsayilan();
  final secilen = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(L.t('dil.pdf_dili'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(L.t('dil.pdf_dili_aciklama'),
                  style: TextStyle(color: Renk.soluk, fontSize: 13, height: 1.4)),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: DovizSecici(),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              children: [
                for (final d in sunum ? L.sunumDilleri : L.pdfDilleri)
                  ListTile(
                    title: Text(d.yerelAd),
                    trailing: d.kod == varsayilan
                        ? Icon(Icons.check_rounded, color: Renk.lacivert)
                        : null,
                    onTap: () => Navigator.of(ctx).pop(d.kod),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  if (secilen == null) return null;
  await L.pdfSec(secilen);
  return secilen;
}

/// Yabancı alıcı modu: fiyatın hangi dövizle de gösterileceği (PDF, ilan metni, paylaşım görseli).
class DovizSecici extends StatefulWidget {
  const DovizSecici({super.key});

  @override
  State<DovizSecici> createState() => _DovizSeciciState();
}

class _DovizSeciciState extends State<DovizSecici> {
  @override
  Widget build(BuildContext context) {
    if (!context.watch<AppState>().modul('yabanci')) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(L.t('doviz.baslik'), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(L.t('doviz.aciklama'), style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final k in Doviz.birimler)
              ChoiceChip(
                label: Text(k == Para.kod ? L.t('doviz.tl') : '${Doviz.simgeler[k]} $k'),
                selected: Doviz.secili == k,
                onSelected: (_) async {
                  await Doviz.sec(k);
                  if (mounted) setState(() {});
                },
              ),
          ],
        ),
      ],
    );
  }
}
