import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'matching.dart' show trNorm;

/// İl, ilçe ve mahalle adları (assets/data/adres.json). Formlarda öneri vermek için kullanılır;
/// listede olmayan bir yazım da kabul edilir, bu yüzden zorunlu doğrulama yapılmaz.
class Adres {
  Adres._(this._iller);

  final List<_Il> _iller;

  static Adres? _onbellek;
  static Future<Adres>? _yukleniyor;

  /// Dosya bir kez okunur; sonraki çağrılar aynı nesneyi döner.
  static Future<Adres> yukle() => _yukleniyor ??= () async {
        final a = Adres.coz(await rootBundle.loadString('assets/data/adres.json'));
        return _onbellek = a;
      }();

  /// Yüklenmişse hemen döner (öneri kutuları bunu kullanır).
  static Adres? get hazir => _onbellek;

  factory Adres.coz(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    return Adres._([
      for (final il in m['iller'] as List)
        _Il(il['a'] as String, [
          for (final ic in il['i'] as List)
            _Ilce(ic['a'] as String, List<String>.from(ic['m'] as List)),
        ]),
    ]);
  }

  List<String> get ilAdlari => [for (final i in _iller) i.ad];

  _Il? _il(String ad) {
    final k = trNorm(ad);
    for (final i in _iller) {
      if (trNorm(i.ad) == k) return i;
    }
    return null;
  }

  /// [il] boşsa ya da bulunamazsa tüm ilçeler değil, boş liste döner.
  List<String> ilceAdlari(String il) =>
      [for (final i in _il(il)?.ilceler ?? const <_Ilce>[]) i.ad];

  List<String> mahalleAdlari(String il, String ilce) {
    final k = trNorm(ilce);
    for (final i in _il(il)?.ilceler ?? const <_Ilce>[]) {
      if (trNorm(i.ad) == k) return i.mahalleler;
    }
    return const [];
  }

  /// Yazılan metne göre öneri: önce başlayanlar, sonra içerenler. En çok [sinir] kadar.
  static List<String> filtrele(List<String> liste, String yazi, {int sinir = 12}) {
    final k = trNorm(yazi);
    if (k.isEmpty) return liste.take(sinir).toList();
    final bas = <String>[], icer = <String>[];
    for (final s in liste) {
      final n = trNorm(s);
      if (n.startsWith(k)) {
        bas.add(s);
      } else if (n.contains(k)) {
        icer.add(s);
      }
    }
    return [...bas, ...icer].take(sinir).toList();
  }
}

class _Il {
  _Il(this.ad, this.ilceler);
  final String ad;
  final List<_Ilce> ilceler;
}

class _Ilce {
  _Ilce(this.ad, this.mahalleler);
  final String ad;
  final List<String> mahalleler;
}
