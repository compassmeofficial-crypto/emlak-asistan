import 'package:flutter/services.dart' show rootBundle;

import 'kfe.dart';

/// KFE verisini bir kez okur ve bellekte tutar.
Future<KfeVeri>? _onbellek;
Future<KfeVeri> kfeYukle() => _onbellek ??=
    rootBundle.loadString('assets/data/kfe.json').then(KfeVeri.coz);
