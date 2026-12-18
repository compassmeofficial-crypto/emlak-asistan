import 'package:flutter/services.dart' show rootBundle;

import 'birimfiyat.dart';
import 'faiz.dart';
import 'ilce_bul.dart';
import 'kfe.dart';

/// KFE verisini bir kez okur ve bellekte tutar.
Future<KfeVeri>? _onbellek;
Future<KfeVeri> kfeYukle() => _onbellek ??=
    rootBundle.loadString('assets/data/kfe.json').then(KfeVeri.coz);

Future<BirimFiyatVeri>? _birimOnbellek;
Future<BirimFiyatVeri> birimFiyatYukle() => _birimOnbellek ??=
    rootBundle.loadString('assets/data/birimfiyat.json').then(BirimFiyatVeri.coz);

Future<IlceVeri>? _ilceOnbellek;
Future<IlceVeri> ilceYukle() => _ilceOnbellek ??=
    rootBundle.loadString('assets/data/ilce.json').then(IlceVeri.coz);

Future<FaizVeri?>? _faizOnbellek;

/// Faiz verisi yoksa ya da bozuksa null döner; uygulama referanssız da çalışır.
Future<FaizVeri?> faizYukle() => _faizOnbellek ??= rootBundle
    .loadString('assets/data/faiz.json')
    .then<FaizVeri?>(FaizVeri.coz)
    .catchError((_) => null);
