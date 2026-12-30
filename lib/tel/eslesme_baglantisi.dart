import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../gunluk.dart';
import 'tel_esitleyici.dart';

/// Telefonun kendi kamerasından okutulan eşleştirme karekodu. Android bağlantıyı
/// EslestirActivity'ye verir (tool/baglanti_yama.py), uygulama öne gelince buradan bir kez alınır.
class EslesmeBaglantisi with WidgetsBindingObserver {
  EslesmeBaglantisi._();
  static final ornek = EslesmeBaglantisi._();
  static const kanal = MethodChannel('compass/baglanti');

  /// Henüz işlenmemiş karekod.
  final bekleyen = ValueNotifier<String?>(null);
  bool _basladi = false;

  void baslat() {
    if (_basladi || kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _basladi = true;
    WidgetsBinding.instance.addObserver(this);
    al();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) al();
  }

  Future<void> al() async {
    try {
      final kod = await kanal.invokeMethod<String>('al');
      if (kod == null) return;
      final bizim = TelSabit.coz(kod) != null;
      Gunluk.yaz('EŞLEŞME bağlantısı kameradan geldi${bizim ? '' : ', tanınmadı'}'); // anahtar günlüğe yazılmaz
      if (bizim) bekleyen.value = kod;
    } on MissingPluginException {
      Gunluk.yaz('EŞLEŞME bağlantısı: bu derlemede kamera desteği yok');
    } catch (e) {
      Gunluk.yaz('EŞLEŞME bağlantısı alınamadı: $e');
    }
  }
}
