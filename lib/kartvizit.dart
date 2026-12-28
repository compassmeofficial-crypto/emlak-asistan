import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'app_state.dart';
import 'foto.dart';
import 'l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// Kartın renkleri.
enum KartGorunum {
  lacivert(Color(0xFF0A1F4D), Colors.white, Color(0xFFF2C766), Colors.white),
  beyaz(Colors.white, Color(0xFF0A1F4D), Color(0xFFC8102E), Color(0xFFEAF1FC)),
  altin(Color(0xFFF0CF85), Color(0xFF0A1F4D), Color(0xFF0A1F4D), Colors.white);

  const KartGorunum(this.zemin, this.yazi, this.vurgu, this.orta);
  final Color zemin, yazi, vurgu, orta;
}

/// Danışmanın dijital kartviziti: profilden hazırlanır, karekodu okutan kişiyi rehberine ekler.
class Kartvizit {
  const Kartvizit({
    required this.ad,
    required this.ofis,
    required this.telefon,
    this.yetkiNo = '',
    this.dil = 'tr',
    this.gorunum = KartGorunum.lacivert,
    this.pro = false,
  });
  final String ad, ofis, telefon, yetkiNo, dil;
  final KartGorunum gorunum;

  /// Pro'da altta Compass Pro yerine danışmanın şirketi görünür.
  final bool pro;

  static const _lacivert = Color(0xFF0A1F4D);

  /// Kart, uygulamanın değil müşterinin dilinde yazılır: unvan, karekod yazısı, imza, yetki no.
  static const _metin = <String, (String, String, String, String)>{
    'tr': ('Emlak danışmanı', 'Karekodu okutun, beni rehberinize ekleyin', 'Compass Pro ile hazırlandı', 'Yetki no'),
    'en': ('Real estate agent', 'Scan the code to add me to your contacts', 'Made with Compass Pro', 'Licence no'),
    'de': ('Immobilienmakler', 'Code scannen und mich zu Ihren Kontakten hinzufügen', 'Erstellt mit Compass Pro', 'Lizenznr.'),
    'fr': ('Conseil en immobilier', 'Scannez le code pour m’ajouter à vos contacts', 'Créé avec Compass Pro', 'N° de licence'),
    'es': ('Asesoría inmobiliaria', 'Escanea el código para añadirme a tus contactos', 'Creado con Compass Pro', 'N.º de licencia'),
    'it': ('Consulenza immobiliare', 'Scansiona il codice per aggiungermi ai contatti', 'Creato con Compass Pro', 'N. licenza'),
    'pt': ('Consultoria imobiliária', 'Leia o código para me adicionar aos contactos', 'Criado com Compass Pro', 'N.º de licença'),
    'ru': ('Агент по недвижимости', 'Отсканируйте код, чтобы добавить меня в контакты', 'Создано в Compass Pro', '№ лицензии'),
    'ar': ('استشارات عقارية', 'امسح الرمز لإضافتي إلى جهات اتصالك', 'أُعدّ باستخدام Compass Pro', 'رقم الترخيص'),
    'fa': ('مشاور املاک', 'کد را اسکن کنید و مرا به مخاطبان خود بیفزایید', 'ساخته‌شده با Compass Pro', 'شماره مجوز'),
    'zh': ('房地产顾问', '扫描二维码，将我添加到通讯录', '由 Compass Pro 制作', '执照号'),
    'ja': ('不動産アドバイザー', 'コードを読み取って連絡先に追加してください', 'Compass Pro で作成', '免許番号'),
    'ko': ('부동산 상담사', '코드를 스캔하여 연락처에 추가하세요', 'Compass Pro로 제작', '허가 번호'),
    'hi': ('रियल एस्टेट सलाहकार', 'कोड स्कैन करके मुझे अपने संपर्कों में जोड़ें', 'Compass Pro से बनाया गया', 'लाइसेंस नं.'),
    'id': ('Konsultan properti', 'Pindai kode untuk menambahkan saya ke kontak Anda', 'Dibuat dengan Compass Pro', 'No. izin'),
    'nl': ('Vastgoedadviseur', 'Scan de code om mij aan uw contacten toe te voegen', 'Gemaakt met Compass Pro', 'Vergunningsnr.'),
    'pl': ('Doradztwo nieruchomości', 'Zeskanuj kod, aby dodać mnie do kontaktów', 'Utworzono w Compass Pro', 'Nr licencji'),
    'uk': ('Консультації з нерухомості', 'Відскануйте код, щоб додати мене до контактів', 'Створено в Compass Pro', '№ ліцензії'),
    'el': ('Σύμβουλος ακινήτων', 'Σαρώστε τον κωδικό για να με προσθέσετε στις επαφές', 'Δημιουργήθηκε με Compass Pro', 'Αρ. άδειας'),
    'az': ('Daşınmaz əmlak məsləhətçisi', 'Kodu oxudun, məni kontaktlarınıza əlavə edin', 'Compass Pro ilə hazırlanıb', 'Lisenziya №'),
  };
  (String, String, String, String) get metin => _metin[dil] ?? _metin['en']!;
  static Iterable<String> get diller => _metin.keys;
  bool get _rtl => L.bilgi(dil).sagdanSola;

  /// Rehber kaydı. İnternet gerekmez: bilgiler karekodun içindedir.
  String get vcard {
    String k(String t) => t.trim().replaceAll('\\', r'\\').replaceAll(';', r'\;').replaceAll(',', r'\,').replaceAll(RegExp(r'\s+'), ' ');
    final a = ad.trim().split(RegExp(r'\s+'));
    final soyad = a.length > 1 ? a.removeLast() : '';
    final no = waNumber(telefon);
    return [
      'BEGIN:VCARD',
      'VERSION:3.0',
      'N:${k(soyad)};${k(a.join(' '))};;;',
      'FN:${k(ad)}',
      if (ofis.trim().isNotEmpty) 'ORG:${k(ofis)}',
      'TITLE:${k(metin.$1)}',
      if (no.isNotEmpty) 'TEL;TYPE=CELL:+$no',
      'END:VCARD',
      '',
    ].join('\r\n');
  }

  /// Beyaz zeminli karekod; okunabilmesi için çevresinde boşluk kalır.
  void karekod(Canvas c, Rect r, {double kose = 0}) {
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(kose)), Paint()..color = Colors.white);
    final pay = r.width * 0.075, boy = r.width - 2 * pay;
    // Kareler arasında ince çizgi kalmasın; okunurluk bozulmayacak kadar az.
    final p = Paint()..color = _lacivert, tasma = boy * 0.0006;
    for (final e in Barcode.qrCode(errorCorrectLevel: BarcodeQRCorrectionLevel.medium).make(vcard, width: boy, height: boy)) {
      if (e is BarcodeBar && e.black) {
        c.drawRect(Rect.fromLTWH(r.left + pay + e.left, r.top + pay + e.top, e.width + tasma, e.height + tasma), p);
      }
    }
  }

  /// Sığana kadar küçülür; yazının bittiği yüksekliği verir. [alttan]: [y] yazının alt kenarıdır.
  double _yaz(Canvas c, String t, double x, double y, double w, double boy, Color renk,
      {FontWeight k = FontWeight.w600, int satir = 1, bool alttan = false, bool numara = false}) {
    if (t.trim().isEmpty) return y;
    TextPainter tp(double b) => TextPainter(
          text: TextSpan(text: t, style: TextStyle(color: renk, fontSize: b, height: 1.22, fontWeight: k, fontFamily: 'DejaVu')),
          textDirection: numara ? TextDirection.ltr : (_rtl ? TextDirection.rtl : TextDirection.ltr),
          textAlign: _rtl ? TextAlign.right : TextAlign.left,
          maxLines: satir,
          ellipsis: '…',
        )..layout(minWidth: w, maxWidth: w);
    var b = boy;
    var p = tp(b);
    while (p.didExceedMaxLines && b > boy * 0.62) {
      p.dispose();
      p = tp(b *= 0.93);
    }
    p.paint(c, Offset(x, alttan ? y - p.height : y));
    final son = alttan ? y - p.height : y + p.height;
    p.dispose();
    return son;
  }

  static void _resim(Canvas c, ui.Image im, Rect r, {bool kapla = false}) {
    final src = Size(im.width.toDouble(), im.height.toDouble());
    final fit = applyBoxFit(kapla ? BoxFit.cover : BoxFit.contain, src, r.size);
    c.drawImageRect(im, Alignment.center.inscribe(fit.source, Offset.zero & src), Alignment.center.inscribe(fit.destination, r),
        Paint()..filterQuality = FilterQuality.high);
  }

  String get _yetki => yetkiNo.trim().isEmpty ? '' : '${metin.$4}: \u2066${yetkiNo.trim()}\u2069';

  /// Ekrandaki yatay kart (350 x 214).
  static const onSize = Size(350, 214);
  void on(Canvas c, {ui.Image? amblem}) {
    final g = gorunum;
    const w = 350.0, h = 214.0;
    double x(double sol, double en) => _rtl ? w - sol - en : sol;
    c.drawRRect(RRect.fromRectAndRadius(Offset.zero & onSize, const Radius.circular(20)), Paint()..color = g.zemin);
    if (g == KartGorunum.beyaz) {
      c.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(0.5, 0.5, w - 1, h - 1), const Radius.circular(20)),
          Paint()
            ..color = const Color(0xFFC9D6EC)
            ..style = PaintingStyle.stroke);
    }
    final y = _yaz(c, ad, x(20, 232), 20, 232, 21, g.yazi, k: FontWeight.w800, satir: 2);
    _yaz(c, metin.$1, x(20, 232), y + 3, 232, 13, g.vurgu);
    var a = h - 20.0;
    a = _yaz(c, _yetki, x(20, 188), a, 188, 13, g.yazi, alttan: true);
    a = _yaz(c, telefon.trim(), x(20, 188), a - 1, 188, 14, g.yazi, alttan: true, numara: true, k: FontWeight.w700);
    _yaz(c, ofis, x(20, 188), a - 1, 188, 13, g.yazi, alttan: true, satir: 2);
    if (!pro && amblem != null) _resim(c, amblem, Rect.fromLTWH(x(276, 54), 18, 54, 58));
    karekod(c, Rect.fromLTWH(x(222, 108), 88, 108, 108), kose: 9);
  }

  /// Müşteriye giden görsel.
  static const genislik = 1080.0, yukseklik = 1350.0;
  void _gorsel(Canvas c, {ui.Image? amblem, ui.Image? foto}) {
    final g = gorunum;
    const w = genislik, ust = 524.0, alt = 164.0;
    double x(double sol, double en) => _rtl ? w - sol - en : sol;
    c.drawRect(const Rect.fromLTWH(0, 0, w, yukseklik), Paint()..color = g.orta);
    c.drawRect(const Rect.fromLTWH(0, 0, w, ust), Paint()..color = g.zemin);
    final sol = foto == null ? 64.0 : 524.0, en = w - sol - 56;
    if (foto != null) _resim(c, foto, Rect.fromLTWH(x(0, 476), 0, 476, ust), kapla: true);
    final y = _yaz(c, metin.$1, x(sol, en), ust - 56, en, 36, g.vurgu, k: FontWeight.w700, alttan: true, satir: 2);
    _yaz(c, ad, x(sol, en), y - 14, en, 68, g.yazi, k: FontWeight.w800, alttan: true, satir: 3);

    const kod = 440.0, orta = (ust + yukseklik - alt) / 2;
    karekod(c, Rect.fromLTWH(x(56, kod), orta - kod / 2, kod, kod), kose: 24);
    const ms = 552.0, me = w - ms - 56;
    var m = _yaz(c, metin.$2, x(ms, me), orta - kod / 2 + 12, me, 44, _lacivert, k: FontWeight.w800, satir: 4) + 26;
    m = _yaz(c, ofis, x(ms, me), m, me, 34, const Color(0xFF2C3F68), satir: 2) + 8;
    m = _yaz(c, telefon.trim(), x(ms, me), m, me, 38, _lacivert, numara: true, k: FontWeight.w800) + 8;
    _yaz(c, _yetki, x(ms, me), m, me, 30, const Color(0xFF2C3F68));

    c.drawRect(const Rect.fromLTWH(0, yukseklik - alt, w, alt), Paint()..color = _lacivert);
    c.drawRect(const Rect.fromLTWH(0, yukseklik - alt, w, 6), Paint()..color = const Color(0xFFE9B94E));
    if (pro) {
      _yaz(c, ofis.trim().isEmpty ? ad : ofis, x(56, w - 112), yukseklik - alt + 60, w - 112, 36, Colors.white, k: FontWeight.w700);
    } else {
      if (amblem != null) _resim(c, amblem, Rect.fromLTWH(x(50, 112), yukseklik - alt + 26, 112, 118));
      _yaz(c, metin.$3, x(186, w - 242), yukseklik - alt + 64, w - 242, 32, Colors.white);
    }
  }

  static Future<ui.Image?> _coz(Uint8List b) async {
    try {
      return (await (await ui.instantiateImageCodec(b)).getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  static Future<ui.Image?> amblemOku() async =>
      _coz((await rootBundle.load('assets/logo/amblem_ikon.png')).buffer.asUint8List());

  /// PNG baytları.
  Future<Uint8List> olustur({String foto = ''}) async {
    ui.Image? f;
    if (FotoDeposu.destekli && foto.isNotEmpty) {
      try {
        final d = await FotoDeposu.dosya(foto);
        if (await d.exists()) f = await _coz(await d.readAsBytes());
      } catch (_) {}
    }
    final kayit = ui.PictureRecorder();
    _gorsel(Canvas(kayit), amblem: pro ? null : await amblemOku(), foto: f);
    f?.dispose();
    final r = await kayit.endRecording().toImage(genislik.toInt(), yukseklik.toInt());
    final b = await r.toByteData(format: ui.ImageByteFormat.png);
    r.dispose();
    return b!.buffer.asUint8List();
  }
}

class _KartCizer extends CustomPainter {
  _KartCizer(this.k, this.amblem);
  final Kartvizit k;
  final ui.Image? amblem;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / Kartvizit.onSize.width);
    k.on(canvas, amblem: amblem);
  }

  @override
  bool shouldRepaint(_KartCizer e) => e.k.vcard != k.vcard || e.k.yetkiNo != k.yetkiNo || e.k.telefon != k.telefon ||
      e.k.gorunum != k.gorunum || e.k.dil != k.dil || e.k.pro != k.pro || e.amblem != amblem;
}

class _KodCizer extends CustomPainter {
  _KodCizer(this.k);
  final Kartvizit k;
  @override
  void paint(Canvas canvas, Size size) => k.karekod(canvas, Offset.zero & size);
  @override
  bool shouldRepaint(_KodCizer e) => e.k.vcard != k.vcard;
}

/// Profil > Kartvizitim.
class KartvizitEkrani extends StatefulWidget {
  const KartvizitEkrani({super.key});
  @override
  State<KartvizitEkrani> createState() => _KartvizitEkraniState();
}

class _KartvizitEkraniState extends State<KartvizitEkrani> {
  ui.Image? _amblem;
  bool _calisiyor = false;

  @override
  void initState() {
    super.initState();
    Kartvizit.amblemOku().then((v) {
      if (mounted) {
        setState(() => _amblem = v);
      } else {
        v?.dispose();
      }
    });
  }

  @override
  void dispose() {
    _amblem?.dispose();
    super.dispose();
  }

  Future<void> _paylas(Kartvizit k, String foto) async {
    setState(() => _calisiyor = true);
    try {
      final b = await k.olustur(foto: foto);
      final d = File('${(await getTemporaryDirectory()).path}/kartvizit.png');
      await d.writeAsBytes(b);
      await Share.shareXFiles([XFile(d.path, mimeType: 'image/png')]);
    } catch (e) {
      if (mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  void _buyut(Kartvizit k) => Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(backgroundColor: Colors.white, foregroundColor: Kartvizit._lacivert, title: Text(k.ad)),
          body: SafeArea(
            child: LayoutBuilder(builder: (_, s) {
              final yan = s.maxWidth > s.maxHeight;
              final boy = math.min(yan ? s.maxWidth * 0.55 : s.maxWidth - 32, yan ? s.maxHeight - 24 : s.maxHeight - 130);
              return Center(
                child: Flex(direction: yan ? Axis.horizontal : Axis.vertical, mainAxisSize: MainAxisSize.min, children: [
                  Semantics(
                    label: k.metin.$2,
                    image: true,
                    child: CustomPaint(size: Size.square(boy), painter: _KodCizer(k)),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(k.metin.$2,
                          textAlign: TextAlign.center,
                          textDirection: k._rtl ? TextDirection.rtl : TextDirection.ltr,
                          style: const TextStyle(color: Kartvizit._lacivert, fontSize: 18, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ]),
              );
            }),
          ),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final yetki = s.ayar['kart_yetki'] != '0';
    final dil = Kartvizit.diller.contains(s.ayar['kart_dil']) ? s.ayar['kart_dil']! : L.kod;
    final k = Kartvizit(
      ad: s.adSoyad,
      ofis: s.ofis,
      telefon: s.telefon,
      yetkiNo: yetki ? s.yetkiNo : '',
      dil: dil,
      gorunum: KartGorunum.values.asNameMap()[s.ayar['kart_gorunum']] ?? KartGorunum.lacivert,
      pro: s.isPro,
    );
    final eksik = s.adSoyad.trim().isEmpty || s.telefon.trim().isEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(L.t('kartvizit.baslik'))),
      body: eksik
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.badge_outlined, size: 56, color: Renk.soluk),
                  const SizedBox(height: 14),
                  Text(L.t('kartvizit.eksik'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                ]),
              ),
            )
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: AspectRatio(
                    aspectRatio: Kartvizit.onSize.aspectRatio,
                    child: Semantics(
                      label: '${k.ad}, ${k.ofis}, ${k.telefon}',
                      image: true,
                      child: CustomPaint(painter: _KartCizer(k, _amblem)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(L.t('kartvizit.gorunum'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final g in KartGorunum.values)
                  ChoiceChip(
                    avatar: Container(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: g.zemin, border: Border.all(color: Renk.soluk)),
                    ),
                    label: Text(L.t('kartvizit.${g.name}')),
                    selected: k.gorunum == g,
                    showCheckmark: false,
                    onSelected: (_) => s.setAyar('kart_gorunum', g.name),
                  ),
              ]),
              const SizedBox(height: 18),
              DropdownButtonFormField<String>(
                initialValue: dil,
                isExpanded: true,
                decoration: InputDecoration(labelText: L.t('kartvizit.dil')),
                items: [for (final d in kDiller) DropdownMenuItem(value: d.kod, child: Text(d.yerelAd))],
                onChanged: (v) => v == null ? null : s.setAyar('kart_dil', v),
              ),
              if (s.yetkiNo.trim().isNotEmpty)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(L.t('kartvizit.yetki')),
                  value: yetki,
                  onChanged: (v) => s.setAyar('kart_yetki', v ? '1' : '0'),
                ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _calisiyor ? null : () => _paylas(k, s.ayar['profil_foto'] ?? ''),
                icon: const Icon(Icons.share_rounded),
                label: Text(L.t('kartvizit.paylas')),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _buyut(k),
                icon: const Icon(Icons.qr_code_2_rounded),
                label: Text(L.t('kartvizit.karekod')),
              ),
            ]),
    );
  }
}
