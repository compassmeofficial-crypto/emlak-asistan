import 'dart:async';

import 'package:flutter/material.dart';
import 'kesif.dart';

import 'app_state.dart';
import 'cevre_analizi.dart' show CevreAnalizi;
import 'l10n.dart';
import 'models.dart';
import 'widgets.dart';

/// Günün gösterim rotası: konumu bilinen randevular en kısa sıraya dizilir (en erken randevudan
/// başlayıp her seferinde en yakın durağa gidilir), konumsuz ama adresli olanlar sona eklenir.
/// Google Maps çok duraklı yol tarifiyle açılır; başlangıç telefonun bulunduğu yerdir.
class RotaDuragi {
  RotaDuragi(this.randevu, {this.enlem, this.boylam, this.adres = ''});
  final Randevu randevu;
  final double? enlem, boylam;
  final String adres;
  bool get konumlu => enlem != null && boylam != null;
  String get hedef => konumlu ? '$enlem,$boylam' : adres;
}

class Rota {
  static List<RotaDuragi> duraklar(AppState s, DateTime gun) {
    final l = <RotaDuragi>[];
    final simdi = DateTime.now();
    for (final r in Randevu.gunIcin(s.randevular, gun)) {
      // Yapılan ve saati bitmiş randevular rotaya girmez (öğleden sonra sabahki yerden başlamasın).
      if (r.yapildi || r.bitis.isBefore(simdi)) continue;
      final m = s.mulkById(r.mulkId);
      final adres = [m?.sokak ?? '', m?.konum ?? '', r.yer].where((e) => e.trim().isNotEmpty).join(', ');
      if (m?.enlem != null && m?.boylam != null) {
        l.add(RotaDuragi(r, enlem: m!.enlem, boylam: m.boylam, adres: adres));
      } else if (adres.isNotEmpty) {
        l.add(RotaDuragi(r, adres: adres));
      }
    }
    return sirala(l);
  }

  @visibleForTesting
  static List<RotaDuragi> sirala(List<RotaDuragi> l) {
    final konumlu = l.where((d) => d.konumlu).toList()
      ..sort((a, b) => a.randevu.baslangic.compareTo(b.randevu.baslangic));
    final out = <RotaDuragi>[];
    if (konumlu.isNotEmpty) {
      var su = konumlu.removeAt(0);
      out.add(su);
      while (konumlu.isNotEmpty) {
        konumlu.sort((a, b) => CevreAnalizi.mesafe(su.enlem!, su.boylam!, a.enlem!, a.boylam!)
            .compareTo(CevreAnalizi.mesafe(su.enlem!, su.boylam!, b.enlem!, b.boylam!)));
        su = konumlu.removeAt(0);
        out.add(su);
      }
    }
    out.addAll(l.where((d) => !d.konumlu));
    return out;
  }

  static Uri haritaAdresi(List<RotaDuragi> d) {
    final p = <String, String>{
      'api': '1',
      'destination': d.last.hedef,
      'travelmode': 'driving',
      if (d.length > 1) 'waypoints': d.sublist(0, d.length - 1).map((e) => e.hedef).join('|'),
    };
    return Uri.https('www.google.com', '/maps/dir/', p);
  }

  /// Sıralı durakları gösterir; onaylanınca Google Maps'i açar.
  static Future<void> goster(BuildContext context, AppState s, DateTime gun) async {
    final d = duraklar(s, gun);
    if (d.isEmpty) {
      snack(context, L.t('rota.bos'));
      return;
    }
    unawaited(kesifIsaretle(s, 'rota'));
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(L.t('rota.baslik'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(L.t('rota.aciklama'), textAlign: TextAlign.center, style: TextStyle(color: Theme.of(ctx).hintColor, fontSize: 12.5)),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (var i = 0; i < d.length; i++)
                ListTile(
                  leading: CircleAvatar(
                    radius: 14,
                    backgroundColor: const Color(0xFF2F7BEA),
                    child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                  title: Text(d[i].randevu.gorunenBaslik),
                  subtitle: Text('${fmtDateTime(d[i].randevu.baslangic)}${d[i].adres.isEmpty ? '' : ' · ${d[i].adres}'}',
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                openUri(context, haritaAdresi(d));
              },
              icon: const Icon(Icons.navigation_rounded),
              label: Text(L.t('rota.ac')),
            ),
          ),
        ]),
      ),
    );
  }
}
