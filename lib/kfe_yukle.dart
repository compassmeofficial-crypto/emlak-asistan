import 'package:flutter/services.dart' show rootBundle;

import 'birimfiyat.dart';
import 'kfe.dart';

/// KFE verisini bir kez okur ve bellekte tutar.
Future<KfeVeri>? _onbellek;
Future<KfeVeri> kfeYukle() => _onbellek ??=
    rootBundle.loadString('assets/data/kfe.json').then(KfeVeri.coz);

Future<BirimFiyatVeri>? _birimOnbellek;
Future<BirimFiyatVeri> birimFiyatYukle() => _birimOnbellek ??=
    rootBundle.loadString('assets/data/birimfiyat.json').then(BirimFiyatVeri.coz);
