import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../ilan_ayikla.dart';
import '../l10n.dart';
import 'ortak.dart';

/// Yayın akışındaki bir başlık. Haberin metni alınmaz; yalnızca başlık, kaynak ve bağlantı.
class Haber {
  const Haber({required this.tur, required this.baslik, required this.kaynak, required this.adres, required this.tarih});
  final String tur; // mevzuat, bakanlik, haber, piyasa
  final String baslik, kaynak, adres;
  final DateTime tarih;

  Map<String, Object> toJson() => {
    'tur': tur,
    'baslik': baslik,
    'kaynak': kaynak,
    'adres': adres,
    'tarih': tarih.toIso8601String(),
  };

  static Haber? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = DateTime.tryParse('${j['tarih']}');
    if (t == null) return null;
    return Haber(
      tur: '${j['tur']}',
      baslik: '${j['baslik']}',
      kaynak: '${j['kaynak']}',
      adres: '${j['adres']}',
      tarih: t,
    );
  }
}

const _kucuk = IlanAyikla.kucuk;

/// Emlakçıyı ilgilendiren başlık mı? Genel ekonomi akışlarından süzmek için.
/// Kelimeler kelime başında aranır: "atarsa" arsa, "mimar" imar sayılmaz.
final _emlakDeseni = RegExp(
  '(^|[^a-zçğıöşüâîû])(konut|kira|emlak|gayrimenkul|tapu|taşınmaz|arsa|imar|toki|kentsel dönüşüm|aidat|'
  'ev sahib|mülk|kadastro|iskan|iskân|yapı denetim|eids|güvenli ödeme|villa)',
);

/// Emlak olmayan kiralama ve satış: araç, tekne, iş makinesi, film, personel…
final _emlakDisi = RegExp(
  '(taşıt|araç|araba|otomobil|oto kirala|rent a car|motosiklet|scooter|tekne|yat kirala|gemi|uçak|filo|makine|'
  'personel|bisiklet|taksi|plaka)[^ ]* kira|kiralık (araç|araba|oto|tekne|uçak|gemi|bisiklet|scooter|katil)|'
  'kira sertifika',
);

bool emlakIlgili(String baslik) {
  final k = _kucuk(baslik);
  // Alakasız "kira" sözü çıkarıldıktan sonra da emlakla ilgisi kalıyorsa gösterilir.
  return _emlakDeseni.hasMatch(k.replaceAll(_emlakDisi, ' '));
}

/// Haber mi piyasa mı: rakam ve fiyat ağırlıklı başlıklar piyasa sayılır.
String haberTuru(String baslik) {
  final k = _kucuk(baslik);
  const piyasa = ['fiyat', 'satış', 'endeks', 'kredi', 'faiz', 'yatırım', 'tüik', 'arttı', 'geriledi', 'milyar'];
  return piyasa.any(k.contains) ? 'piyasa' : 'haber';
}

/// Kritik haber yayın günü dahil kaç gün akışın başında sabit durur.
const sabitGun = 7;
const _sabitEnCok = 3;

final _duzenleme = RegExp(r'yönetmeli|kanun|tebliğ|kararname|tüzü|mevzuat|düzenleme|zorunlu|(^|[^a-zçğıöşü])yasa(?!k)|yasak|eids|güvenli ödeme');
final _kesin = RegExp(r'yürürlü|resm[iî] gazete|zorunlu|yasalaştı|kabul edildi|değişti|değişiklik|başladı|başlıyor|yasaklandı|kaldırıldı');
final _kesinDegil = RegExp(r'\?|teklif|taslak|iddia|bekleniyor|gündem|tartış|çağrı|talep');

/// Uymayanın ceza yiyebileceği yasa ya da mevzuat değişikliği mi?
/// Resmî Gazete'deki tek tek kamulaştırma ve özelleştirme kararları sayılmaz.
bool kritikHaber(Haber h) {
  final k = _kucuk(h.baslik);
  if (h.tur == 'mevzuat') {
    return RegExp(r'yönetmeli|kanun|tebliğ|kararname|tüzü').hasMatch(k) &&
        (!RegExp(r'kamulaştır|özelleştir').hasMatch(k) || k.contains('değişiklik'));
  }
  return _duzenleme.hasMatch(k) && _kesin.hasMatch(k) && !_kesinDegil.hasMatch(k);
}

/// Akışın başında sabit duracak haberler: önce Resmî Gazete, sonra bakanlık, sonra basın; en çok üç tane.
List<Haber> sabitHaberler(List<Haber> l, DateTime simdi) {
  final s = [
    for (final h in l)
      if (kritikHaber(h) &&
          !h.tarih.isAfter(simdi) &&
          simdi.isBefore(DateTime(h.tarih.year, h.tarih.month, h.tarih.day + sabitGun)))
        h,
  ];
  int sira(Haber h) => h.tur == 'mevzuat' ? 0 : (h.tur == 'bakanlik' ? 1 : 2);
  s.sort((a, b) => sira(a) != sira(b) ? sira(a) - sira(b) : b.tarih.compareTo(a.tarih));
  return s.take(_sabitEnCok).toList();
}

String _temiz(String s) {
  s = s.replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '').replaceAll(RegExp(r'<[^>]+>'), ' ');
  s = s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#039;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ');
  s = s.replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)));
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

const _aylar = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};
const _trAylar = {
  'ocak': 1, 'şubat': 2, 'mart': 3, 'nisan': 4, 'mayıs': 5, 'haziran': 6, 'temmuz': 7, 'ağustos': 8, 'eylül': 9,
  'ekim': 10, 'kasım': 11, 'aralık': 12,
};

/// RSS tarihi ("Thu, 24 Dec 2026 12:33:35 +0300") ya da ISO tarih.
DateTime? _tarih(String s) {
  s = s.trim();
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.toLocal();
  final g = RegExp(r'(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})').firstMatch(s);
  if (g != null) {
    final v = [for (var i = 1; i <= 5; i++) int.parse(g.group(i)!)];
    return DateTime(v[0], v[1], v[2], v[3], v[4]);
  }
  final m = RegExp(r'(\d{1,2}) (\w{3}) (\d{4})(?: (\d{2}):(\d{2}))?').firstMatch(s);
  if (m == null) return null;
  final ay = _aylar[m.group(2)!.toLowerCase()];
  if (ay == null) return null;
  return DateTime(int.parse(m.group(3)!), ay, int.parse(m.group(1)!), int.tryParse(m.group(4) ?? '') ?? 0,
      int.tryParse(m.group(5) ?? '') ?? 0);
}

/// RSS beslemesindeki emlakla ilgili başlıklar.
List<Haber> rssCoz(String xml, String kaynak) {
  final l = <Haber>[];
  for (final m in RegExp(r'<item\b[^>]*>(.*?)</item>', dotAll: true).allMatches(xml)) {
    final it = m.group(1)!;
    String alan(String ad) => RegExp('<$ad\\b[^>]*>(.*?)</$ad>', dotAll: true).firstMatch(it)?.group(1) ?? '';
    final baslik = _temiz(alan('title'));
    final adres = _temiz(alan('link'));
    if (baslik.isEmpty || !adres.startsWith('http') || !emlakIlgili(baslik)) continue;
    l.add(Haber(
      tur: haberTuru(baslik),
      baslik: baslik,
      kaynak: kaynak,
      adres: adres,
      tarih: _tarih(_temiz(alan('pubDate'))) ?? DateTime.now(),
    ));
  }
  return l;
}

/// TRT Haber'in kendi XML akışı (haber metni okunmaz; yalnızca başlık, bağlantı ve tarih).
List<Haber> trtCoz(String xml) {
  final l = <Haber>[];
  for (final m in RegExp(r'<haber>(.*?)</haber>', dotAll: true).allMatches(xml)) {
    final it = m.group(1)!;
    String alan(String ad) => RegExp('<$ad>(.*?)</$ad>', dotAll: true).firstMatch(it)?.group(1) ?? '';
    final baslik = _temiz(alan('haber_manset'));
    var adres = _temiz(alan('haber_link'));
    if (adres.isNotEmpty && !adres.startsWith('http')) adres = 'https://www.trthaber.com/${adres.replaceFirst(RegExp('^/'), '')}';
    if (baslik.isEmpty || !adres.startsWith('https://www.trthaber.com/') || !emlakIlgili(baslik)) continue;
    l.add(Haber(
      tur: haberTuru(baslik),
      baslik: baslik,
      kaynak: 'TRT Haber',
      adres: adres,
      tarih: _tarih(_temiz(alan('haber_tarihi'))) ?? DateTime.now(),
    ));
  }
  return l;
}

/// Ticaret Bakanlığı haberler sayfasındaki emlakla ilgili duyurular.
List<Haber> ticaretCoz(String html) {
  final l = <Haber>[];
  for (final m in RegExp(r'<a[^>]+href="(/haberler/[^"]+)"[^>]*>(.*?)</a>', dotAll: true).allMatches(html)) {
    var metin = _temiz(m.group(2)!);
    final t = RegExp(r'(\d{1,2}) (\S+) (\d{4})$').firstMatch(metin);
    DateTime? tarih;
    if (t != null) {
      final ay = _trAylar[_kucuk(t.group(2)!)];
      if (ay != null) tarih = DateTime(int.parse(t.group(3)!), ay, int.parse(t.group(1)!));
      metin = metin.substring(0, t.start).trim();
    }
    if (metin.isEmpty || !emlakIlgili(metin)) continue;
    l.add(Haber(
      tur: 'bakanlik',
      baslik: _bastanBuyuk(metin),
      kaynak: 'Ticaret Bakanlığı',
      adres: 'https://ticaret.gov.tr${m.group(1)}',
      tarih: tarih ?? DateTime.now(),
    ));
  }
  return l;
}

/// Resmî Gazete günlük fihristindeki emlakla ilgili maddeler.
List<Haber> resmiGazeteCoz(String html) {
  final l = <Haber>[];
  final re = RegExp(r'<div class="fihrist-item[^"]*"[^>]*>\s*<a[^>]+href="([^"]+)"[^>]*>(.*?)</a>', dotAll: true);
  for (final m in re.allMatches(html)) {
    final adres = m.group(1)!;
    final baslik = _temiz(m.group(2)!).replaceFirst(RegExp(r'^[–—\-\s]+'), '');
    if (!adres.startsWith('https://www.resmigazete.gov.tr/') || !emlakIlgili(baslik)) continue;
    final t = RegExp(r'/(\d{4})(\d{2})(\d{2})-').firstMatch(adres);
    l.add(Haber(
      tur: 'mevzuat',
      baslik: baslik,
      kaynak: 'Resmî Gazete',
      adres: adres,
      tarih: t == null ? DateTime.now() : DateTime(int.parse(t.group(1)!), int.parse(t.group(2)!), int.parse(t.group(3)!)),
    ));
  }
  return l;
}

/// Tamamı büyük harfle yazılmış bakanlık başlıklarını okunur hale getirir.
String _bastanBuyuk(String s) {
  final harf = s.replaceAll(RegExp(r'[^A-Za-zÇĞİÖŞÜçğıöşü]'), '');
  if (harf.isEmpty || harf != harf.toUpperCase()) return s;
  final k = _kucuk(s);
  return k.isEmpty ? k : (k[0] == 'i' ? 'İ' : k[0].toUpperCase()) + k.substring(1);
}

/// Haberleri toplar, birleştirir, son 7 günü tutar ve diske yazar (açılışta internetsiz de görünür).
class YayinAkisi extends ChangeNotifier {
  YayinAkisi._();
  static final ornek = YayinAkisi._();

  static const _rss = {
    'Anadolu Ajansı': 'https://www.aa.com.tr/tr/rss/default?cat=ekonomi',
    'Dünya': 'https://www.dunya.com/rss?dunya',
    'Sabah': 'https://www.sabah.com.tr/rss/ekonomi.xml',
    'NTV': 'https://www.ntv.com.tr/ekonomi.rss',
    'Habertürk': 'https://www.haberturk.com/rss/ekonomi.xml',
    'Yeni Şafak': 'https://www.yenisafak.com/rss?xml=ekonomi',
    'Bloomberg HT': 'https://www.bloomberght.com/rss',
  };
  static const _trt =
      'https://www.trthaber.com/xml_mobile.php?tur=xml_genel&kategori=ekonomi&adet=40&selectEx=yorumSay,okunmaSay,anasayfamanset,kategorimanset';

  List<Haber> haberler = [];
  DateTime? sonGuncelleme;
  bool yukleniyor = false;
  bool hata = false;
  bool _basladi = false;
  DateTime _sonDeneme = DateTime(2000);

  /// Açılışta diskteki listeyi gösterir, sonra internetten tazeler.
  void baslat() {
    if (_basladi) return;
    _basladi = true;
    unawaited(_diskten().then((_) => yenile()));
  }

  /// Panel açıkken çağrılır: son denemeden iki saat geçtiyse tazeler.
  void gerekirseYenile() {
    if (!yukleniyor && DateTime.now().difference(_sonDeneme) > const Duration(hours: 2)) unawaited(yenile());
  }

  Future<File> _dosya() async => File(p.join((await getApplicationSupportDirectory()).path, 'yayin_akisi.json'));

  Future<void> _diskten() async {
    try {
      final f = await _dosya();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, Object?>;
      haberler = [for (final h in (j['haberler'] as List? ?? const [])) Haber.fromJson(h)].whereType<Haber>().toList();
      sonGuncelleme = DateTime.tryParse('${j['zaman']}');
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> _getir(HttpClient c, String adres) async {
    try {
      final r = await (await c.getUrl(Uri.parse(adres))).close().timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      return await r.transform(const Utf8Decoder(allowMalformed: true)).join().timeout(const Duration(seconds: 20));
    } catch (_) {
      return null;
    }
  }

  Future<void> yenile() async {
    if (yukleniyor) return;
    yukleniyor = true;
    _sonDeneme = DateTime.now();
    notifyListeners();
    final c = HttpClient()..userAgent = 'CompassPro';
    final yeni = <Haber>[];
    var basarili = 0;
    await Future.wait([
      for (final e in _rss.entries)
        _getir(c, e.value).then((x) {
          if (x == null) return;
          basarili++;
          yeni.addAll(rssCoz(x, e.key));
        }),
      for (final k in ['ekonomi', 'gundem'])
        _getir(c, _trt.replaceFirst('kategori=ekonomi', 'kategori=$k')).then((x) {
          if (x == null) return;
          basarili++;
          yeni.addAll(trtCoz(x));
        }),
      _getir(c, 'https://ticaret.gov.tr/haberler').then((x) {
        if (x == null) return;
        basarili++;
        yeni.addAll(ticaretCoz(x));
      }),
      _getir(c, 'https://www.resmigazete.gov.tr/').then((x) {
        if (x == null) return;
        basarili++;
        yeni.addAll(resmiGazeteCoz(x));
      }),
    ]);
    c.close();
    hata = basarili == 0;
    if (!hata) {
      haberler = birlestir([...yeni, ...haberler], DateTime.now());
      sonGuncelleme = DateTime.now();
      try {
        await (await _dosya()).writeAsString(jsonEncode({
          'zaman': sonGuncelleme!.toIso8601String(),
          'haberler': [for (final h in haberler) h.toJson()],
        }));
      } catch (_) {}
    }
    yukleniyor = false;
    notifyListeners();
  }
}

Set<String> _kelimeler(String s) =>
    _kucuk(s).split(RegExp(r'[^a-zçğıöşü0-9]+')).where((k) => k.length > 2).toSet();

/// Aynı haberi bir kez tutar (farklı sitelerin az farklı başlıkları da aynı sayılır),
/// son 7 günü en yeniden eskiye sıralar (en fazla 60).
List<Haber> birlestir(List<Haber> l, DateTime simdi) {
  final gorulen = <Set<String>>[];
  final sonuc = <Haber>[];
  for (final h in l) {
    if (simdi.difference(h.tarih).inDays > 7) continue;
    final k = _kelimeler(h.baslik);
    // Kısa başlığın kelimelerinin çoğu uzun başlıkta da varsa aynı haberdir.
    final ayni = gorulen.any((g) {
      final enAz = g.length < k.length ? g.length : k.length;
      return enAz >= 3 && g.intersection(k).length / enAz >= 0.7;
    });
    if (ayni) continue;
    gorulen.add(k);
    sonuc.add(h);
  }
  sonuc.sort((a, b) => b.tarih.compareTo(a.tarih));
  return sonuc.take(60).toList();
}

const _renkler = {'mevzuat': MR.kirmizi, 'bakanlik': MR.altin, 'haber': MR.mavi, 'piyasa': MR.yesil};
const _turler = ['mevzuat', 'bakanlik', 'haber', 'piyasa'];

/// Bugün ekranının sağındaki yayın akışı. Dar ekranda ince şerit olarak başlar.
class YayinAkisiPaneli extends StatefulWidget {
  const YayinAkisiPaneli({
    super.key,
    required this.acik,
    required this.onAcKapa,
    required this.onHaber,
    this.ustteAcik = false,
  });
  final bool acik;

  /// Dar ekranda panel yanda, kutucukların üstünde açık: not onun üstüne taşmasın.
  final bool ustteAcik;
  final VoidCallback onAcKapa;
  final ValueChanged<Uri> onHaber;

  @override
  State<YayinAkisiPaneli> createState() => _YayinAkisiPaneliState();
}

class _YayinAkisiPaneliState extends State<YayinAkisiPaneli> {
  final _kaydir = ScrollController();
  Timer? _akis;
  bool _uzerinde = false;
  String _filtre = '';

  @override
  void initState() {
    super.initState();
    YayinAkisi.ornek.baslat();
    _akis = Timer.periodic(const Duration(milliseconds: 40), (_) => _adim());
  }

  @override
  void dispose() {
    _akis?.cancel();
    _kaydir.dispose();
    super.dispose();
  }

  /// Liste iki kez arka arkaya çizilir; ilk kopyanın sonuna gelince başa sarar (kesintisiz akış).
  void _adim() {
    if (!mounted) return;
    YayinAkisi.ornek.gerekirseYenile();
    if (!widget.acik || _uzerinde || !_kaydir.hasClients) return;
    if (MediaQuery.of(context).disableAnimations) return;
    final pos = _kaydir.position;
    final tur = (pos.maxScrollExtent + pos.viewportDimension) / 2;
    if (pos.maxScrollExtent <= 0 || tur <= pos.viewportDimension) return;
    var x = pos.pixels + 0.6;
    if (x >= tur) x -= tur;
    _kaydir.jumpTo(x);
  }

  String _tarih(DateTime t) {
    final s = DateTime.now();
    if (t.year == s.year && t.month == s.month && t.day == s.day) {
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }
    return '${t.day}.${t.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: YayinAkisi.ornek,
      builder: (context, _) => widget.acik ? _panel(context) : _serit(),
    );
  }

  /// Kapalıyken: sayfanın kenarına iğnelenmiş sarı gündem notu. Kutucukların yalnızca boş kenarına taşar.
  Widget _serit() {
    final l = YayinAkisi.ornek.haberler;
    return GundemNotu(
      sayi: l.length,
      kritik: sabitHaberler(l, DateTime.now()).length,
      dar: widget.ustteAcik,
      onTap: widget.onAcKapa,
    );
  }

  Widget _panel(BuildContext context) {
    final a = YayinAkisi.ornek;
    final secili = [for (final h in a.haberler) if (_filtre.isEmpty || h.tur == _filtre) h];
    final sabit = sabitHaberler(secili, DateTime.now());
    final liste = [for (final h in secili) if (!sabit.contains(h)) h];
    final guncel = a.sonGuncelleme;
    return Container(
      width: 384,
      decoration: BoxDecoration(
        color: const Color(0xFF0A1A33),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x12FFFFFF)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 6, 6),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: a.hata ? MR.soluk : MR.yesil, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(L.t('akis.baslik'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                if (guncel != null)
                  SolukYazi(
                    L.t('akis.guncellendi', {
                      'saat': '${guncel.hour.toString().padLeft(2, '0')}:${guncel.minute.toString().padLeft(2, '0')}',
                    }),
                    boyut: 11.5,
                  ),
                IconButton(
                  tooltip: L.t('akis.yenile'),
                  onPressed: a.yukleniyor ? null : a.yenile,
                  icon: const Icon(Icons.refresh_rounded, size: 18, color: MR.soluk),
                ),
                IconButton(
                  tooltip: L.t('akis.gizle'),
                  onPressed: widget.onAcKapa,
                  icon: const Icon(Icons.chevron_right_rounded, size: 20, color: MR.soluk),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _cip('', L.t('akis.tumu'), MR.yazi),
                for (final t in _turler) _cip(t, L.t('akis.$t'), _renkler[t]!),
              ],
            ),
          ),
          const Divider(height: 1, color: MR.cizgi),
          for (final h in sabit) _satir(h, kritik: true),
          Expanded(
            child:
                liste.isEmpty && sabit.isNotEmpty
                    ? const SizedBox.shrink()
                    : liste.isEmpty
                    ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: SolukYazi(
                          a.yukleniyor ? L.t('akis.yukleniyor') : (a.hata ? L.t('akis.hata') : L.t('akis.bos')),
                          boyut: 13,
                        ),
                      ),
                    )
                    : MouseRegion(
                      onEnter: (_) => setState(() => _uzerinde = true),
                      onExit: (_) => setState(() => _uzerinde = false),
                      child: ListView.builder(
                        controller: _kaydir,
                        itemCount: liste.length * 2,
                        itemBuilder: (_, i) => _satir(liste[i % liste.length]),
                      ),
                    ),
          ),
          const Divider(height: 1, color: MR.cizgi),
          Padding(
            // Sağ altta asistanın resmi durur; yazı ona yer bırakır.
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 96, 12),
            child: SolukYazi(L.t('akis.not'), boyut: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _cip(String tur, String ad, Color renk) {
    final secili = _filtre == tur;
    return InkWell(
      onTap: () => setState(() => _filtre = tur),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: secili ? renk.withValues(alpha: tur.isEmpty ? 0.9 : 0.22) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: renk.withValues(alpha: 0.5)),
        ),
        child: Text(
          ad,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: secili && tur.isEmpty ? MR.lacivert : renk,
          ),
        ),
      ),
    );
  }

  Widget _satir(Haber h, {bool kritik = false}) {
    final renk = _renkler[h.tur] ?? MR.mavi;
    return InkWell(
      onTap: () {
        final u = Uri.tryParse(h.adres);
        if (u != null && (u.scheme == 'https' || u.scheme == 'http')) widget.onHaber(u);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: kritik ? MR.kirmizi.withValues(alpha: 0.12) : null,
          border: const Border(bottom: BorderSide(color: MR.cizgi)),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(color: renk, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(width: 12),
              if (kritik) ...[
                const Center(child: Icon(Icons.error_rounded, color: Color(0xFFFF3B30), size: 26)),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${L.t('akis.${h.tur}')} · ${_tarih(h.tarih)}',
                      style: TextStyle(color: renk, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      h.baslik,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.35),
                    ),
                    const SizedBox(height: 4),
                    SolukYazi(h.kaynak, boyut: 11.5),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Yayın akışı kapalıyken görünen küçük yapışkan not: "Gündem", haber sayısı ve varsa önemli haber sayısı.
class GundemNotu extends StatefulWidget {
  const GundemNotu({super.key, required this.sayi, required this.kritik, required this.onTap, this.dar = false});
  final int sayi, kritik;
  final bool dar;
  final VoidCallback onTap;

  static const yer = 44.0;

  @override
  State<GundemNotu> createState() => _GundemNotuState();
}

class _GundemNotuState extends State<GundemNotu> {
  bool _uzerinde = false;

  @override
  Widget build(BuildContext context) {
    final en = widget.dar ? 54.0 : 76.0;
    return SizedBox(
      width: GundemNotu.yer,
      child: OverflowBox(
        // Kutucukların köşe simgelerini kapatmayan yükseklik.
        alignment: AlignmentDirectional.centerEnd,
        minWidth: en,
        maxWidth: en,
        minHeight: 0,
        child: Center(
          heightFactor: 1,
          child: Tooltip(
            message: L.t('akis.goster'),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _uzerinde = true),
              onExit: (_) => setState(() => _uzerinde = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                child: Semantics(
                  button: true,
                  child: AnimatedRotation(
                    turns: _uzerinde ? 0 : -0.011,
                    duration: const Duration(milliseconds: 160),
                    child: AnimatedScale(
                      scale: _uzerinde ? 1.05 : 1,
                      duration: const Duration(milliseconds: 160),
                      child: CustomPaint(
                        painter: const _NotKagidi(),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(7, 17, 7, 14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  L.t('akis.gundem'),
                                  maxLines: 1,
                                  style: const TextStyle(color: _murekkep, fontSize: 15, fontWeight: FontWeight.w800),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(height: 1.2, color: const Color(0x550B1F3A)),
                              const SizedBox(height: 5),
                              if (widget.sayi > 0)
                                Text(
                                  '${widget.sayi}',
                                  style: const TextStyle(color: _murekkep, fontSize: 23, height: 1.1, fontWeight: FontWeight.w800),
                                )
                              else
                                const Icon(Icons.dynamic_feed_rounded, color: _murekkep, size: 24),
                              if (widget.kritik > 0) ...[
                                const SizedBox(height: 3),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.error_rounded, color: Color(0xFFD21F3C), size: 17),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${widget.kritik}',
                                      style: const TextStyle(
                                        color: Color(0xFFD21F3C),
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _murekkep = Color(0xFF0B1F3A);

/// Sarı kâğıt, kıvrık alt köşe ve kırmızı iğne.
class _NotKagidi extends CustomPainter {
  const _NotKagidi();

  @override
  void paint(Canvas c, Size b) {
    const k = 15.0;
    final kagit =
        Path()
          ..moveTo(0, 0)
          ..lineTo(b.width, 0)
          ..lineTo(b.width, b.height)
          ..lineTo(k, b.height)
          ..lineTo(0, b.height - k)
          ..close();
    c.drawShadow(kagit.shift(const Offset(0, 2)), const Color(0xFF000000), 6, false);
    c.drawPath(
      kagit,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFEE9C), Color(0xFFFFD75A)],
        ).createShader(Offset.zero & b),
    );
    final kivrik =
        Path()
          ..moveTo(0, b.height - k)
          ..lineTo(k, b.height)
          ..quadraticBezierTo(k * .72, b.height - k * .55, k * 1.02, b.height - k * 1.02)
          ..quadraticBezierTo(k * .5, b.height - k * .78, 0, b.height - k)
          ..close();
    c.drawPath(kivrik, Paint()..color = const Color(0xFFE0AE2E));
    final igne = Offset(b.width / 2, 7);
    c.drawCircle(igne + const Offset(1.5, 2.5), 5.5, Paint()..color = const Color(0x55000000));
    c.drawCircle(igne, 5.5, Paint()..color = const Color(0xFFD21F3C));
    c.drawCircle(igne - const Offset(1.7, 1.7), 1.7, Paint()..color = const Color(0xCCFFFFFF));
  }

  @override
  bool shouldRepaint(_NotKagidi old) => false;
}
