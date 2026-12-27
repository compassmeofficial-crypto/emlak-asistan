import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'ulke.dart';
import 'matching.dart' show trFold, trNorm;

/// İl, ilçe ve mahalle adları (assets/data/adres.json). Formlarda öneri vermek için kullanılır;
/// listede olmayan bir yazım da kabul edilir, bu yüzden zorunlu doğrulama yapılmaz.
class Adres {
  Adres._(this._iller);

  final List<_Il> _iller;

  static final _onbellek = <String, Adres>{};
  static final _yukleniyor = <String, Future<Adres>>{};

  /// Dosya bir kez okunur; sonraki çağrılar aynı nesneyi döner.
  static Future<Adres> yukle() {
    final yol = Ulke.yol;
    return _yukleniyor[yol] ??= () async {
      return _onbellek[yol] = Adres.coz(await rootBundle.loadString('${yol}adres.json'));
    }();
  }

  /// Yüklenmişse hemen döner (öneri kutuları bunu kullanır).
  static Adres? get hazir => _onbellek[Ulke.yol];

  factory Adres.coz(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    return Adres._([
      for (final il in m['iller'] as List)
        _Il(il['a'] as String, (il['k'] as num?)?.toInt() ?? 0, [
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

  final _sokakOnbellek = <int, Map<String, List<String>>>{};
  final _sokakYukleniyor = <int, Future<void>>{};

  /// İlin cadde/sokak dosyasını bir kez okur (il başına ayrı dosya, ~60 KB - 1 MB).
  /// [okuyucu] testlerde dosyadan okumak için değiştirilebilir.
  Future<void> sokakYukle(String il,
      {Future<String> Function(String yol)? okuyucu}) {
    final i = _il(il);
    if (i == null || i.no == 0) return Future.value();
    return _sokakYukleniyor[i.no] ??= () async {
      try {
        final ham = await (okuyucu ?? rootBundle.loadString)('assets/data/sokak/${i.no}.json');
        final m = jsonDecode(ham) as Map<String, dynamic>;
        _sokakOnbellek[i.no] = {for (final e in m.entries) e.key: List<String>.from(e.value as List)};
      } catch (_) {
        _sokakYukleniyor.remove(i.no); // sonraki denemede yeniden dener
      }
    }();
  }

  /// Önce [sokakYukle] ile il yüklenmiş olmalı; yüklenmediyse boş döner.
  List<String> sokakAdlari(String il, String ilce, String mahalle) {
    final i = _il(il);
    final harita = i == null ? null : _sokakOnbellek[i.no];
    if (harita == null) return const [];
    final ik = trNorm(ilce), mk = trNorm(mahalle);
    for (final e in harita.entries) {
      final p = e.key.split('|');
      if (p.length == 2 && trNorm(p[0]) == ik && trNorm(p[1]) == mk) return e.value;
    }
    return const [];
  }

  /// Yazılan metne göre öneri: önce başlayanlar, sonra içerenler. En çok [sinir] kadar.
  static List<String> filtrele(List<String> liste, String yazi, {int sinir = 12}) {
    final k = trFold(yazi);
    if (k.isEmpty) return liste.take(sinir).toList();
    final bas = <String>[], icer = <String>[];
    for (final s in liste) {
      final n = trFold(s);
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
  _Il(this.ad, this.no, this.ilceler);
  final String ad;
  final int no;
  final List<_Ilce> ilceler;
}

class _Ilce {
  _Ilce(this.ad, this.mahalleler);
  final String ad;
  final List<String> mahalleler;
}
