import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../foto.dart';
import '../../gunluk.dart';
import '../../ilan_ayikla.dart';
import '../../l10n.dart';
import '../../models.dart';

/// Kullanıcının tarayıcıda açtığı ilan sayfasında GÖRÜNEN bilgileri toplar: yazı, açıklama, konum,
/// galerideki resimlerin adresleri ve satıcı kutusu. Hiçbir düğmeye basmaz, başka sayfaya gitmez.
const ilanSayfaBetigi = r'''
(() => {
  const yazi = (e) => (e && e.innerText || '').trim();
  const ilk = (l) => { for (const s of l) { const e = document.querySelector(s); if (e && yazi(e)) return e; } return null; };
  const metin = yazi(document.body);
  const no = ((metin.match(/[iİ]lan\s*no\s*:?\s*([\w-]{5,})/i) || [])[1]) || ((location.pathname.match(/\d{7,}/) || [])[0]) || '';
  const disi = 'header,footer,nav,aside,[class*="similar" i],[class*="benzer" i],[class*="recommend" i],[class*="banner" i],[id*="similar" i]';
  const galeri = '[class*="gallery" i],[class*="galeri" i],[class*="slider" i],[class*="swiper" i],[class*="carousel" i],[class*="photo" i],[class*="megaPhoto" i],[id*="gallery" i]';
  const r = [];
  const ekle = (u, w, g) => {
    if (!u) return;
    try { u = new URL(u, location.href).href; } catch (_) { return; }
    if (u.startsWith('https://') && !/\.(svg|gif)(\?|$)/i.test(u)) r.push({u: u, w: w || 0, g: !!g});
  };
  for (const e of document.querySelectorAll('img')) {
    if (e.closest(disi)) continue;
    const g = !!e.closest(galeri);
    const w = e.naturalWidth || 0;
    // Her resimden tek adres alınır: varsa büyüğü.
    const oz = (l) => l.map((a) => e.getAttribute(a)).find((v) => v);
    const set = e.getAttribute('srcset') || e.getAttribute('data-srcset');
    const en = !set ? null : set.split(/,\s+/).map((x) => x.trim().split(/\s+/)).sort((a, b) => parseFloat(b[1] || 0) - parseFloat(a[1] || 0))[0];
    const buyuk = oz(['data-large', 'data-original', 'data-zoom-image']);
    if (buyuk) ekle(buyuk, 0, g);
    else if (en) ekle(en[0], parseFloat(en[1] || 0) || w, g);
    else ekle(oz(['data-src', 'data-lazy']) || e.currentSrc || e.src, w, g);
  }
  for (const a of document.querySelectorAll('a[href]')) {
    if (!a.closest(disi) && /\.(jpe?g|png|webp)(\?|$)/i.test(a.href)) ekle(a.href, 0, !!a.closest(galeri));
  }
  const kapak = document.querySelector('meta[property="og:image"]');
  if (kapak) ekle(kapak.content, 0, false);
  const v = [];
  for (const e of document.querySelectorAll('video,video source,[data-video-url],[data-video-src]')) {
    const u = e.getAttribute('data-video-url') || e.getAttribute('data-video-src') || e.currentSrc || e.src;
    if (u && u.startsWith('https://') && !e.closest(disi) && !v.includes(u)) v.push(u);
  }
  const satici = ilk(['.classifiedUserContent', '[class*="user-info" i]', '[class*="ownerInfo" i]', '[class*="owner-info" i]',
    '[class*="firm-card" i]', '[class*="advertiser" i]', '[class*="seller" i]', '[class*="agent" i]', '[class*="realtor" i]']);
  const saticiAd = satici ? satici.querySelector('.username-info-area h5, h5, h4, h3, [class*="name" i]') : null;
  const aciklama = ilk(['#classifiedDescription', '[id*="description" i]', '[class*="description" i]', '[class*="aciklama" i]']);
  const h = document.querySelector('[data-lat][data-lon],[data-lat][data-lng],[data-latitude][data-longitude]');
  const d = h ? h.dataset : {};
  return {
    metin: metin, baslik: document.title || '', h1: [...document.querySelectorAll('h1')].map(yazi).join('\n'), adres: location.href, no: no, resimler: r, videolar: v,
    satici: yazi(satici), saticiAd: yazi(saticiAd), aciklama: yazi(aciklama),
    teller: [...document.querySelectorAll('a[href^="tel:"]')].filter((a) => !a.closest('header,footer')).map((a) => decodeURIComponent(a.href.slice(4))),
    enlem: d.lat || d.latitude || '', boylam: d.lon || d.lng || d.longitude || '', tarayici: navigator.userAgent
  };
})()
''';

/// Sayfadan alınan ilan: forma konacak mülk, satıcı ve bulunamayan alanlar.
class IlanAktarimi {
  IlanAktarimi(
    this.mulk, {
    this.bilgi,
    this.satici,
    this.yasVar = true,
    this.dolu = 0,
    this.resimler = const [],
    this.videolar = const [],
    this.adres = '',
    this.tarayici = '',
  });
  final Mulk mulk;

  /// Sayfada bulunan alanlar (bulunamayan boş): açık formu doldururken kullanılır.
  final IlanBilgi? bilgi;
  final Musteri? satici;

  /// Sayfada bina yaşı yazıyor mu (yazmıyorsa form boş bırakır, kullanıcı girer).
  final bool yasVar;
  final int dolu;

  /// İndirilecek resimler (sayfadaki sırayla): denenecek adresler, önce büyüğü.
  final List<List<String>> resimler;
  final List<String> videolar;

  /// İnen dosyaların adları ([ilanMedyasiniIndir] doldurur).
  List<String> fotoAdlari = const [], videoAdlari = const [];

  /// Kullanıcıya gösterilen kısa sonuç.
  String get ozet => [
    L.t('ilan.sayfadan_ozet', {'n': dolu, 'r': fotoAdlari.length, 'toplam': resimler.length, 'v': videoAdlari.length}),
    if (satici == null || satici!.telefon.isEmpty) L.t('ilan.satici_telefon_yok'),
  ].join(' ');

  int get medyaSayisi => resimler.length + videolar.length;
  final String adres, tarayici;
}

final _telefon = RegExp(r'(?<!\d)(?:\+?90[\s.\-]*|0[\s.\-]*)?\(?([2-5]\d{2})\)?[\s.\-]*(\d{3})[\s.\-]*(\d{2})[\s.\-]*(\d{2})(?!\d)');

/// Yazıdaki ilk Türkiye telefonu, cep numarası öncelikli: "0532 111 22 33". Yoksa boş.
String ilanTelefonu(String metin) {
  final hepsi = [for (final m in _telefon.allMatches(metin)) '0${m[1]} ${m[2]} ${m[3]} ${m[4]}'];
  return hepsi.where((t) => t.startsWith('05')).firstOrNull ?? hepsi.firstOrNull ?? '';
}

/// [ilanSayfaBetigi] sonucunu mülk ve satıcıya çevirir. Sayfa bir ilan değilse null.
IlanAktarimi? ilanAktarimi(Map<String, dynamic> j) {
  String al(String k) => '${j[k] ?? ''}'.trim();
  final metin = al('metin');
  final b = IlanAyikla.coz(metin);
  // Başlık her yazıdan çıkar; fiyat ya da m² yoksa sayfa bir ilan değildir.
  if (b.fiyat == null && b.m2 == null) return null;
  // Arama sonucu listesi: birçok fiyat var ama ilan numarası da satıcı kutusu da yok.
  if (al('no').isEmpty && al('satici').isEmpty && RegExp(r'\d{3}\s*(?:tl|₺)', caseSensitive: false).allMatches(metin).length >= 8) {
    return null;
  }
  final baslik = _baslik(metin, al('baslik'), al('h1'));
  if (baslik != null) b.baslik = baslik;
  final enlem = double.tryParse(al('enlem')), boylam = double.tryParse(al('boylam'));
  final konumVar = enlem != null && boylam != null && enlem != 0 && enlem.abs() <= 90 && boylam.abs() <= 180;
  // Mülk notları müşteriye giden PDF'lerde görünür: açıklamadaki telefonlar alınmaz.
  var aciklama = al('aciklama').replaceAll(_telefon, '').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  if (aciklama.length > 3000) aciklama = aciklama.substring(0, 3000);

  final kutu = al('satici');
  final teller = [for (final t in j['teller'] as List? ?? const []) '$t'].join('\n');
  final tel = ilanTelefonu('$kutu\n$teller');
  var ad = al('saticiAd').split('\n').first.trim();
  if (ad.isEmpty) {
    ad = kutu.split('\n').map((s) => s.trim()).firstWhere((s) => s.length > 2 && !s.contains(RegExp(r'\d')), orElse: () => '');
  }
  final site = (Uri.tryParse(al('adres'))?.host ?? '').replaceFirst('www.', '');
  final satici = ad.isEmpty && tel.isEmpty
      ? null
      : Musteri(
          ad: ad.isEmpty ? tel : (ad.length > 80 ? ad.substring(0, 80) : ad),
          telefon: tel,
          tur: 'satici',
          kaynak: site,
          notlar: [if (al('no').isNotEmpty) '#${al('no')}', al('adres')].join('\n').trim(),
        );
  return IlanAktarimi(
    Mulk(
      baslik: b.baslik ?? '',
      tur: b.tur ?? 'daire',
      islem: b.islem ?? 'satilik',
      il: b.il ?? '',
      ilce: b.ilce ?? '',
      mahalle: b.mahalle ?? '',
      ada: b.ada ?? '',
      parsel: b.parsel ?? '',
      m2: b.m2 ?? 0,
      oda: b.oda ?? 0,
      kat: b.kat ?? 1,
      toplamKat: b.toplamKat,
      binaYasi: b.binaYasi ?? 0,
      asansor: b.asansor ?? false,
      otopark: b.otopark ?? false,
      fiyat: b.fiyat ?? 0,
      enlem: konumVar ? enlem : null,
      boylam: konumVar ? boylam : null,
      notlar: aciklama,
    ),
    bilgi: b,
    satici: satici,
    yasVar: b.binaYasi != null,
    dolu: b.dolu + (konumVar ? 1 : 0) + (aciklama.isEmpty ? 0 : 1),
    resimler: ilanResimleri(j['resimler'] as List? ?? const [], al('no')),
    videolar: [for (final v in j['videolar'] as List? ?? const []) '$v'].take(FotoDeposu.enCokVideo).toList(),
    adres: al('adres'),
    tarayici: al('tarayici'),
  );
}

/// İlanın başlığı: sayfanın ana başlığı ya da sekme başlığında da geçen en uzun satır
/// (site menüsündeki yazılar başlık sanılmasın).
String? _baslik(String metin, String sekme, String h1) {
  final s = IlanAyikla.kucuk(sekme);
  String? en;
  for (final satir in [...h1.split('\n'), ...metin.split('\n')]) {
    final t = satir.trim();
    if (t.length < 12 || t.length > 120 || t.length <= (en?.length ?? 0)) continue;
    if (s.contains(IlanAyikla.kucuk(t))) en = t;
  }
  if (en != null) return en;
  // Sekme başlığı tutmuyorsa sayfanın ana başlığı (logo yazısı değil).
  for (final satir in h1.split('\n')) {
    final t = satir.trim();
    if (t.length >= 8 && t.length <= 120 && !IlanAyikla.kucuk(t).contains(RegExp(r'ana\s?sayfa|\.com'))) return t;
  }
  return null;
}

/// İlana ait resimler. Adresinde ilan numarası geçenler varsa yalnızca onlar; yoksa galeridekiler;
/// o da yoksa sayfadaki büyük resimler. Aynı resmin küçük hâli yerine büyüğü alınır.
List<List<String>> ilanResimleri(List<Object?> ham, String no) {
  final l = [
    for (final x in ham)
      if (x is Map) (u: '${x['u']}', w: (x['w'] as num?)?.toDouble() ?? 0.0, g: x['g'] == true),
  ];
  final sayi = no.replaceAll(RegExp(r'\D'), '');
  var sec = sayi.length < 6 ? l.sublist(0, 0) : l.where((r) => r.u.contains(sayi)).toList();
  if (sec.isEmpty) sec = l.where((r) => r.g && (r.w == 0 || r.w >= 300)).toList();
  if (sec.isEmpty) sec = l.where((r) => r.w >= 500).toList();
  // Küçük resim adları: thmb_123.jpg, lthmb_123.jpg, big_123.jpg → x5_123.jpg (aynı resmin büyüğü).
  final kucuk = RegExp(r'/(?:l?thmb|big)_(?=[^/]*$)');
  final gorulen = <String>{};
  return [
    for (final r in sec)
      if (gorulen.add(r.u.split('?').first.replaceFirst(RegExp(r'/(?:l?thmb|big|x5)_(?=[^/]*$)'), '/')))
        {if (r.u.contains('shbdn.com')) r.u.replaceFirst(kucuk, '/x5_'), r.u}.toList(),
  ].take(FotoDeposu.enCok).toList();
}

/// Resim ve videoları indirir; adlarını [a]ya yazar.
Future<void> ilanMedyasiniIndir(IlanAktarimi a, {void Function(int biten)? ilerleme}) async {
  a.fotoAdlari = await ilanResimleriniIndir(a, ilerleme: ilerleme);
  final klasor = (await FotoDeposu.klasor()).path;
  final adlar = <String>[];
  final c = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = a.tarayici.isEmpty ? null : a.tarayici;
  for (final (i, u) in a.videolar.indexed) {
    final gecici = File(p.join(klasor, 'video_${DateTime.now().microsecondsSinceEpoch}.iniyor'));
    try {
      final y = await _iste(c, Uri.parse(u), a.adres);
      final yaz = gecici.openWrite();
      var boy = 0;
      try {
        await for (final parca in y.timeout(const Duration(seconds: 30))) {
          boy += parca.length;
          if (boy > 500 * 1024 * 1024) throw const HttpException('çok büyük');
          yaz.add(parca);
        }
      } finally {
        await yaz.close();
      }
      final uzanti = videoUzantisi(await gecici.openRead(0, 12).expand((b) => b).toList());
      if (uzanti == null) throw const FormatException('video değil');
      final ad = p.basename(gecici.path).replaceFirst('.iniyor', uzanti);
      await gecici.rename(p.join(klasor, ad));
      adlar.add(ad);
    } catch (e) {
      Gunluk.yaz('İLAN videosu inmedi: $u · $e');
      if (await gecici.exists()) await gecici.delete();
    }
    ilerleme?.call(a.resimler.length + i + 1);
  }
  c.close(force: true);
  a.videoAdlari = adlar;
}

/// Video dosyası ilk baytlarından tanınır; değilse null.
String? videoUzantisi(List<int> b) {
  if (b.length < 12) return null;
  if (String.fromCharCodes(b.sublist(4, 8)) == 'ftyp') return '.mp4';
  if (b[0] == 0x1A && b[1] == 0x45 && b[2] == 0xDF && b[3] == 0xA3) return '.webm';
  return null;
}

/// Resimleri indirip fotoğraf klasörüne koyar; inenlerin dosya adlarını sayfa sırasıyla döner.
Future<List<String>> ilanResimleriniIndir(IlanAktarimi a, {void Function(int biten)? ilerleme}) async {
  final klasor = (await FotoDeposu.klasor()).path;
  final damga = DateTime.now().microsecondsSinceEpoch;
  final adlar = List<String?>.filled(a.resimler.length, null);
  final c = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = a.tarayici.isEmpty ? null : a.tarayici;
  var sira = 0, biten = 0;
  Future<void> isci() async {
    while (sira < a.resimler.length) {
      final i = sira++;
      for (final u in a.resimler[i]) {
        try {
          final veri = await _indir(c, Uri.parse(u), a.adres).timeout(const Duration(seconds: 30));
          final uzanti = resimUzantisi(veri);
          if (uzanti == null) throw const FormatException('resim değil');
          final ad = '${damga}_$i$uzanti';
          await File(p.join(klasor, ad)).writeAsBytes(veri, flush: true);
          adlar[i] = ad;
          break;
        } catch (e) {
          Gunluk.yaz('İLAN resmi inmedi: $u · $e');
        }
      }
      ilerleme?.call(++biten);
    }
  }

  try {
    await Future.wait([for (var i = 0; i < 4; i++) isci()]);
  } finally {
    c.close(force: true);
  }
  return adlar.nonNulls.toList();
}

Future<HttpClientResponse> _iste(HttpClient c, Uri u, String kaynak) async {
  final r = await c.getUrl(u);
  if (kaynak.isNotEmpty) r.headers.set('referer', kaynak);
  final y = await r.close();
  if (y.statusCode != 200) {
    await y.drain<void>();
    throw HttpException('durum ${y.statusCode}');
  }
  return y;
}

Future<List<int>> _indir(HttpClient c, Uri u, String kaynak) async {
  final y = await _iste(c, u, kaynak);
  final b = <int>[];
  await for (final parca in y) {
    b.addAll(parca);
    if (b.length > 20 * 1024 * 1024) throw const HttpException('çok büyük');
  }
  return b;
}

/// Dosyanın gerçekten resim olup olmadığı ilk baytlarından anlaşılır; değilse null.
String? resimUzantisi(List<int> b) {
  if (b.length < 12) return null;
  if (b[0] == 0xFF && b[1] == 0xD8) return '.jpg';
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return '.png';
  if (String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' && String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') return '.webp';
  return null;
}
