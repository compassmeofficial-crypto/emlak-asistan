import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'gunluk.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'harita_veri.dart';
import 'l10n.dart';
import 'models.dart';
import 'magaza.dart';

/// Mülkün çevresi: OpenStreetMap verisinden (kendi kopyamız, yedeği Overpass) 1 km içindeki okul, hastane,
/// eczane, market ve toplu taşıma noktalarının sayısı ve en yakınına uzaklık.
class CevreAnalizi {
  static const yaricap = 1000;
  static const kategoriler = ['okul', 'saglik', 'eczane', 'market', 'ulasim'];

  /// Kendi verimize (HaritaVeri) ulaşılamazsa denenen açık sunucu. overpass.kumi.systems bunun eski
  /// adıdır, yedek sayılmaz; overpass-api.de ticari uygulamalara kapalıdır.
  static const adresler = ['https://overpass.private.coffee/api/interpreter'];

  /// Konuma göre alınmış sonuçlar. Cihazda saklanır: sunucular cevap vermese de görünür.
  static final _onbellek = <String, Map<String, CevreOgesi>>{};
  static const _enCok = 500;
  static File? _dosya;

  /// Açılışta bir kez: kayıtlı sonuçları okur.
  static Future<void> yukle({@visibleForTesting Directory? klasor}) async {
    if (kIsWeb) return;
    try {
      final k = klasor ?? await getApplicationSupportDirectory();
      _dosya = File('${k.path}${Platform.pathSeparator}cevre_analizi.json');
      _onbellek.clear();
      if (!await _dosya!.exists()) return;
      final j = jsonDecode(await _dosya!.readAsString()) as Map<String, dynamic>;
      for (final x in j.entries) {
        final v = x.value as Map;
        _onbellek[x.key] = {
          for (final k in kategoriler)
            k: v[k] is List
                ? CevreOgesi(((v[k] as List)[0] as num).toInt(), ((v[k] as List)[1] as num?)?.toDouble())
                : const CevreOgesi(0, null),
        };
      }
    } catch (e) {
      Gunluk.yaz('ÇEVRE kayıtları okunamadı: $e');
    }
  }

  static Future<void> _kaydet() async {
    final f = _dosya;
    if (f == null) return;
    try {
      final gecici = File('${f.path}.yeni');
      await gecici.writeAsString(jsonEncode({
        for (final x in _onbellek.entries) x.key: {for (final o in x.value.entries) o.key: [o.value.sayi, o.value.enYakin]},
      }), flush: true);
      await gecici.rename(f.path);
    } catch (e) {
      Gunluk.yaz('ÇEVRE kaydedilemedi: $e');
    }
  }

  /// Mülkün kayıtlı sonucu (PDF de buradan okur); konum değiştiyse eski sonuç kullanılmaz.
  static Map<String, CevreOgesi>? sonuc(Mulk m) => _onbellek['${m.enlem},${m.boylam}'];

  static String sorgu(double enlem, double boylam) {
    final a = 'around:$yaricap,$enlem,$boylam';
    return '[out:json][timeout:25];('
        'nwr["amenity"~"^(school|kindergarten|university|college)\$"]($a);'
        'nwr["amenity"~"^(hospital|clinic|doctors)\$"]($a);'
        'nwr["amenity"="pharmacy"]($a);'
        'nwr["shop"~"^(supermarket|convenience)\$"]($a);'
        'nwr["railway"~"^(station|subway_entrance|tram_stop)\$"]($a);'
        'nwr["highway"="bus_stop"]($a);'
        ');out center;';
  }

  static String? kategori(Map t) {
    final amenity = t['amenity'], shop = t['shop'], railway = t['railway'], highway = t['highway'];
    if (const ['school', 'kindergarten', 'university', 'college'].contains(amenity)) return 'okul';
    if (const ['hospital', 'clinic', 'doctors'].contains(amenity)) return 'saglik';
    if (amenity == 'pharmacy') return 'eczane';
    if (const ['supermarket', 'convenience'].contains(shop)) return 'market';
    if (railway != null || highway == 'bus_stop') return 'ulasim';
    return null;
  }

  static double mesafe(double e1, double b1, double e2, double b2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final de = rad(e2 - e1), db = rad(b2 - b1);
    final h = math.pow(math.sin(de / 2), 2) + math.cos(rad(e1)) * math.cos(rad(e2)) * math.pow(math.sin(db / 2), 2);
    return 2 * r * math.asin(math.sqrt(h));
  }

  @visibleForTesting
  static Map<String, CevreOgesi> coz(String metin, double enlem, double boylam) {
    final j = jsonDecode(metin) as Map<String, dynamic>;
    // Yetişemeyen sunucu 200 ile yarım/boş liste ve "remark" yollar: "0 okul" sanılmasın.
    if ('${j['remark'] ?? ''}'.contains('error')) throw FormatException('${j['remark']}');
    final out = <String, CevreOgesi>{for (final k in kategoriler) k: const CevreOgesi(0, null)};
    for (final e in (j['elements'] as List? ?? const [])) {
      if (e is! Map) continue;
      final k = kategori((e['tags'] as Map?) ?? const {});
      if (k == null) continue;
      final lat = (e['lat'] ?? (e['center'] as Map?)?['lat']) as num?;
      final lon = (e['lon'] ?? (e['center'] as Map?)?['lon']) as num?;
      final d = lat == null || lon == null ? null : mesafe(enlem, boylam, lat.toDouble(), lon.toDouble());
      final eski = out[k]!;
      out[k] = CevreOgesi(eski.sayi + 1,
          d == null ? eski.enYakin : (eski.enYakin == null ? d : math.min(eski.enYakin!, d)));
    }
    return out;
  }

  /// Sorgular; olmazsa null (eski sonuç durur). Sonuç cihaza kaydedilir.
  static Future<Map<String, CevreOgesi>?> analiz(Mulk m, {@visibleForTesting List<String>? sunucular}) async {
    final e = m.enlem, b = m.boylam;
    if (m.id == null || e == null || b == null) return null;
    final sonuc = await getir(e, b, sorgu(e, b), (t) => coz(t, e, b), sunucular: sunucular);
    if (sonuc == null) return null;
    _onbellek.remove('$e,$b');
    _onbellek['$e,$b'] = sonuc;
    while (_onbellek.length > _enCok) {
      _onbellek.remove(_onbellek.keys.first);
    }
    await _kaydet();
    return sonuc;
  }

  /// Önce kendi verimiz, olmazsa Overpass. Testte sunucu verildiyse yalnızca o sorulur.
  static Future<T?> getir<T>(double e, double b, String sorgu, T Function(String metin) cozucu,
      {List<String>? sunucular}) async {
    if (sunucular == null) {
      final t = await HaritaVeri.cevre(e, b);
      if (t != null) return cozucu(t);
    }
    return sor(sorgu, cozucu, sunucular: sunucular);
  }

  /// Sorguyu sunuculara sırayla sorar, ilk çözülebilen cevabı döndürür; hiçbiri olmazsa null.
  static Future<T?> sor<T>(String sorgu, T Function(String metin) cozucu, {List<String>? sunucular}) async {
    for (final adres in sunucular ?? adresler) {
      final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      final sw = Stopwatch()..start();
      try {
        final istek = await istemci.postUrl(Uri.parse(adres));
        istek.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
        istek.headers.set(HttpHeaders.userAgentHeader, 'CompassPro (${kApple ? 'iOS' : 'Android'}; +https://compasspro.com.tr; support@compasspro.com.tr)');
        istek.write('data=${Uri.encodeQueryComponent(sorgu)}');
        final yanit = await istek.close().timeout(const Duration(seconds: 30));
        Gunluk.ag('POST', adres, sw, durum: yanit.statusCode);
        if (yanit.statusCode != 200) continue;
        return cozucu(await yanit.transform(utf8.decoder).join().timeout(const Duration(seconds: 30)));
      } catch (e) {
        Gunluk.ag('POST', adres, sw, hata: e);
        // Sıradaki sunucu denenir.
      } finally {
        istemci.close(force: true);
      }
    }
    return null;
  }

  static String ad(String k) => L.t('cevre.$k');
  static String mesafeMetni(double m) =>
      m < 1000 ? L.t('cevre.metre', {'n': m.round()}) : L.t('cevre.km', {'n': L.sayi(m / 1000, 1)});
}

class CevreOgesi {
  const CevreOgesi(this.sayi, this.enYakin);
  final int sayi;
  final double? enYakin;
}

const cevreSimgeleri = {
  'okul': Icons.school_rounded,
  'saglik': Icons.local_hospital_rounded,
  'eczane': Icons.medication_rounded,
  'market': Icons.shopping_cart_rounded,
  'ulasim': Icons.directions_bus_rounded,
};
const cevreRenkleri = {
  'okul': Color(0xFF2F7BEA),
  'saglik': Color(0xFFDC2626),
  'eczane': Color(0xFF16A34A),
  'market': Color(0xFFF59E0B),
  'ulasim': Color(0xFF7B5CE0),
};

/// Mülk detayındaki çevre analizi kartı.
class CevreKarti extends StatefulWidget {
  const CevreKarti(this.mulk, {super.key});
  final Mulk mulk;

  @override
  State<CevreKarti> createState() => _CevreKartiState();
}

class _CevreKartiState extends State<CevreKarti> {
  bool _yukleniyor = false;
  bool _hata = false;

  Future<void> _calistir() async {
    setState(() {
      _yukleniyor = true;
      _hata = false;
    });
    final r = await CevreAnalizi.analiz(widget.mulk);
    if (!mounted) return;
    setState(() {
      _yukleniyor = false;
      _hata = r == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.mulk;
    final sonuc = CevreAnalizi.sonuc(m);
    final konumYok = m.enlem == null || m.boylam == null;
    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.radar_rounded, color: Color(0xFF0FA38A)),
            const SizedBox(width: 8),
            Expanded(
                child: Text(L.t('cevre.baslik'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
            if (!konumYok)
              _yukleniyor
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : TextButton(
                      onPressed: _calistir,
                      child: Text(sonuc == null ? L.t('cevre.analiz_et') : L.t('cevre.yenile'))),
          ]),
          if (konumYok)
            Text(L.t('cevre.konum_yok'), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13))
          else ...[
            if (_hata)
              Text(L.t('cevre.hata'), style: const TextStyle(color: Color(0xFFDC2626), fontSize: 13))
            else if (sonuc == null)
              Text(L.t('cevre.aciklama'), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
          ],
          if (!konumYok && sonuc != null) ...[
            const SizedBox(height: 6),
            for (final k in CevreAnalizi.kategoriler)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(color: cevreRenkleri[k]!.withValues(alpha: 0.15), shape: BoxShape.circle),
                    child: Icon(cevreSimgeleri[k], size: 18, color: cevreRenkleri[k]),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(CevreAnalizi.ad(k), style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text('${sonuc[k]!.sayi}', style: TextStyle(fontWeight: FontWeight.w800, color: cevreRenkleri[k])),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 92,
                    child: Text(
                      sonuc[k]!.enYakin == null
                          ? '–'
                          : L.t('cevre.en_yakin', {'m': CevreAnalizi.mesafeMetni(sonuc[k]!.enYakin!)}),
                      textAlign: TextAlign.end,
                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                    ),
                  ),
                ]),
              ),
            const SizedBox(height: 4),
            Text(L.t('cevre.kaynak'), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
          ],
        ]),
      ),
    );
  }
}
