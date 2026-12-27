import 'dart:convert';
import 'dart:io';

import 'ulke.dart';
import 'gunluk.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'birimfiyat.dart';
import 'faiz.dart';
import 'ilce_bul.dart';
import 'kfe.dart';

/// Güncel KFE verisinin adresi: depodaki dosya her ay TCMB EVDS'den otomatik yenilenir.
const kfeAdresi =
    'https://raw.githubusercontent.com/compassmeofficial-crypto/emlak-asistan/main/assets/data/kfe.json';

/// Açılıştaki güncelleme sonucu.
class KfeGuncelleme {
  const KfeGuncelleme({required this.basarili, required this.yeniVeri, required this.son});

  /// Sunucuya ulaşıldı ve veri okundu.
  final bool basarili;

  /// Daha yeni bir ayın verisi geldi.
  final bool yeniVeri;

  /// Kullanılan verinin son ayı (Türkiye geneli).
  final KfeNokta? son;
}

int _sonAy(KfeVeri v) => v.seri('TP.KFE.TR')?.son?.ayNo ?? 0;

Future<File> _yerelDosya() async =>
    File(p.join((await getApplicationDocumentsDirectory()).path, 'kfe_guncel.json'));

/// Uygulamayla gelen veri ile telefona indirilen veriden hangisi yeniyse onu okur.
Future<KfeVeri> _oku() async {
  final paket = KfeVeri.coz(await rootBundle.loadString('${Ulke.yol}kfe.json'));
  if (kIsWeb || Ulke.ispanya) return paket;
  try {
    final f = await _yerelDosya();
    if (await f.exists()) {
      final yerel = KfeVeri.coz(await f.readAsString());
      if (_sonAy(yerel) >= _sonAy(paket)) return yerel;
    }
  } catch (_) {
    // İndirilen dosya yoksa ya da bozuksa uygulamayla gelen veri kullanılır.
  }
  return paket;
}

/// KFE verisini bir kez okur ve bellekte tutar.
final _onbellek = <String, Future<KfeVeri>>{};
Future<KfeVeri> kfeYukle() => _onbellek[Ulke.yol] ??= _oku();

/// Güncel KFE verisini indirir; daha yeniyse telefona kaydeder ve bellekteki veriyi değiştirir.
/// İnternet yoksa ya da veri bozuksa kayıtlı veri aynen kalır.
Future<KfeGuncelleme> kfeGuncelle() async {
  // İspanya verisi üç ayda bir yayımlanır ve uygulamayla gelir; indirme yalnızca Türkiye içindir.
  if (Ulke.ispanya) return const KfeGuncelleme(basarili: false, yeniVeri: false, son: null);
  final yol = Ulke.yol;
  final eski = await kfeYukle();
  final eskiSon = eski.seri('TP.KFE.TR')?.son;
  // Web demosunda indirme ve bildirim yapılmaz (son: null).
  if (kIsWeb) return const KfeGuncelleme(basarili: false, yeniVeri: false, son: null);
  final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final sw = Stopwatch()..start();
    final istek = await istemci.getUrl(Uri.parse(kfeAdresi));
    final yanit = await istek.close().timeout(const Duration(seconds: 15));
    Gunluk.ag('GET', kfeAdresi, sw, durum: yanit.statusCode);
    if (yanit.statusCode != 200) throw HttpException('${yanit.statusCode}');
    final metin = await yanit.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
    final yeni = KfeVeri.coz(metin);
    if (yeni.seri('TP.KFE.TR')?.son == null) throw const FormatException('KFE');
    if (_sonAy(yeni) < _sonAy(eski)) {
      return KfeGuncelleme(basarili: true, yeniVeri: false, son: eskiSon);
    }
    await (await _yerelDosya()).writeAsString(metin);
    _onbellek[yol] = Future.value(yeni);
    return KfeGuncelleme(
        basarili: true, yeniVeri: _sonAy(yeni) > _sonAy(eski), son: yeni.seri('TP.KFE.TR')?.son);
  } catch (_) {
    return KfeGuncelleme(basarili: false, yeniVeri: false, son: eskiSon);
  } finally {
    istemci.close(force: true);
  }
}

final _birimOnbellek = <String, Future<BirimFiyatVeri>>{};
Future<BirimFiyatVeri> birimFiyatYukle() => _birimOnbellek[Ulke.yol] ??=
    rootBundle.loadString('${Ulke.yol}birimfiyat.json').then(BirimFiyatVeri.coz);

final _ilceOnbellek = <String, Future<IlceVeri>>{};
Future<IlceVeri> ilceYukle() => _ilceOnbellek[Ulke.yol] ??=
    rootBundle.loadString('${Ulke.yol}ilce.json').then(IlceVeri.coz);

/// İspanya il sınırları: haritadaki suç oranı renkleri için.
Future<IlceVeri>? _ilSinirOnbellek;
Future<IlceVeri> ilSinirYukle() => _ilSinirOnbellek ??=
    rootBundle.loadString('assets/data/es/il_sinir.json').then(IlceVeri.coz);

final _faizOnbellek = <String, Future<FaizVeri?>>{};

/// Faiz verisi yoksa ya da bozuksa null döner; uygulama referanssız da çalışır.
Future<FaizVeri?> faizYukle() => _faizOnbellek[Ulke.yol] ??= Ulke.ispanya
    ? _faizEs()
    : rootBundle
        .loadString('${Ulke.yol}faiz.json')
        .then<FaizVeri?>(FaizVeri.coz)
        .catchError((_) => null);

/// İspanya faizi: uygulamayla gelen, telefondaki ve depodaki dosyadan ayı en yeni olan.
Future<FaizVeri?> _faizEs() async {
  const yol = 'assets/data/es/faiz.json';
  FaizVeri? en;
  bool dene(String metin) {
    try {
      final v = FaizVeri.coz(metin), s = v.son;
      if (s == null || s.yillikYuzde <= 0 || (en != null && s.tarih.isBefore(en!.son!.tarih))) return false;
      en = v;
      return true;
    } catch (_) {
      return false;
    }
  }

  dene(await rootBundle.loadString(yol));
  if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) return en;
  final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final f = File(p.join((await getApplicationSupportDirectory()).path, 'faiz_es.json'));
    if (await f.exists()) dene(await f.readAsString());
    final istek = await istemci.getUrl(
        Uri.parse('https://raw.githubusercontent.com/compassmeofficial-crypto/emlak-asistan/main/$yol'));
    final yanit = await istek.close().timeout(const Duration(seconds: 8));
    if (yanit.statusCode == 200) {
      final metin = await yanit.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
      if (dene(metin)) await f.writeAsString(metin);
    }
  } catch (_) {
    // İnternet yoksa eldeki veriyle devam edilir.
  } finally {
    istemci.close(force: true);
  }
  return en;
}
