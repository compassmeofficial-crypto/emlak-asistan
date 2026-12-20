import 'dart:async';

import 'package:emlak_asistan/l10n.dart';

/// Her test dosyasından önce Türkçe çeviriler yüklenir; böylece metin üreten kodlar
/// testlerde de gerçek Türkçe metni verir.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  L.sinamaDosyadan();
  await testMain();
}
