import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../gunluk.dart';
import '../../l10n.dart';
import '../../main.dart' show kSurumNo;
import '../../screens/acilis_ekrani.dart' show kImza, kTamAd;
import '../ag/ag_motor.dart';
import '../ag/ag_ui.dart' show guvenlikKoduOnayi;
import '../ag/ofis_kodu.dart';
import '../drive/drive.dart';
import '../giris.dart';
import '../tam_yedek.dart';
import 'kurulum_isi.dart';
import 'kurulum_sahne.dart';

const _altin = Color(0xFFE9B94E), _altinAcik = Color(0xFFF6D88A), _yazi = Color(0xFFD6DFEE), _soluk = Color(0xFFA9B8D2);

/// Kurulum sihirbazı. İki yerde çalışır:
///  - kurulum dosyasından ([KurulumIsi.acik]): karşılama, seçimler, "Kur", gün doğumu, program açılır;
///  - programın içinde (zip'ten kullananlar, ofisten ayrılanlar): yalnızca "Bu bilgisayarı kim kullanacak?" bölümü.
/// Kur düğmesine kadar hesap ve kodlar yalnızca bellektedir.
class KurulumSihirbazi extends StatefulWidget {
  const KurulumSihirbazi({super.key, required this.onBitti});

  /// Programın içinde: kurulum tamam, ana ekran açılabilir.
  final VoidCallback onBitti;

  /// Seçimler uygulanıyor (hesap yazılıyor, ofis taşınıyor): ofis kipi değişse de sihirbaz ekranda kalır.
  static bool suruyor = false;

  @override
  State<KurulumSihirbazi> createState() => _KurulumSihirbaziState();
}

class _KurulumSihirbaziState extends State<KurulumSihirbazi> {
  final _setup = KurulumIsi.acik;
  late String _adim = _setup ? 'hosgeldin' : 'kim';
  final _gecmis = <String>[];
  String _kim = 'yonetici';
  String? _hata;
  bool _bekle = false;

  // Seçimler
  bool _anaSonra = true, _kodVar = true, _kaydettim = false, _anladim = false;
  bool _simge = true, _agIzin = true, _acilis = false;
  bool _herkes = true;
  late final _yer = TextEditingController(text: _setup ? KurulumIsi.varsayilanYer() : '');
  String _guncelSecim = 'guncelle', _yedekYeri = 'klasor';

  List<AgBulunan> _ofisler = [];
  AgBulunan? _ofis;
  List<OfisYedegi> _yedekler = [];
  AcikYedek? _acik;
  int _secYedek = 0;
  String _acikParola = '';

  // Sayfa geçişinde eski ve yeni sayfa bir an birlikte durur; her sayfanın formu ayrıdır.
  final _formlar = <String, GlobalKey<FormState>>{};
  GlobalKey<FormState> get _form => _formlar.putIfAbsent(_adim, GlobalKey<FormState>.new);
  final _ofisAd = TextEditingController(), _ad = TextEditingController(), _kul = TextEditingController();
  final _s1 = TextEditingController(), _s2 = TextEditingController(), _kod = TextEditingController();
  final _ip = TextEditingController();
  String _ofisKodu = '', _yonKodu = '';
  bool _kopyalandi = false, _indirildi = false;

  // Kurulum ve sonrası
  final _ilerleme = ValueNotifier<double>(0);
  ({String yer, bool herkes, bool ag, bool acilis})? _onceki;
  bool _guncelleme = false, _guncelYedek = false;
  double _oran = 0;
  Future<void> Function()? _sonra;

  AppState get _s => context.read<AppState>();
  AgMotor get _m => AgMotor.ornek;

  @override
  void initState() {
    super.initState();
    if (_setup) {
      // Kurulum penceresinde AgKapisi yoktur: motora kayıtları sihirbaz verir. Verilmezse yedek alma, silme, geri
      // yükleme, ofise katılma ve taşıma çalışmaz.
      unawaited(_m.hazirla(_s).catchError((Object e) => Gunluk.yaz('KURULUM motor hazırlanamadı HATA $e')));
      unawaited(
        KurulumIsi.onceki().then((o) {
          if (o == null || !mounted) return;
          setState(() {
            _onceki = o;
            _yer.text = o.yer;
            _herkes = o.herkes;
            _agIzin = o.ag;
            _acilis = o.acilis;
          });
        }),
      );
    }
  }

  @override
  void dispose() {
    for (final c in [_yer, _ofisAd, _ad, _kul, _s1, _s2, _kod, _ip]) {
      c.dispose();
    }
    KurulumSihirbazi.suruyor = false;
    _ilerleme.dispose();
    unawaited(_acik?.temizle());
    super.dispose();
  }

  void _git(String a, {bool iz = true}) {
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      if (iz) _gecmis.add(_adim);
      _adim = a;
      _hata = null;
      _bekle = false;
    });
  }

  void _geri() {
    if (_gecmis.isEmpty) return;
    setState(() {
      _adim = _gecmis.removeLast();
      _hata = null;
      _bekle = false;
    });
  }

  /// Bu bilgisayarda daha önce kullanılmış mı?
  bool get _kurulu => (_s.ayar['ag_mod'] ?? '').isNotEmpty || Giris.kurulu(_s) || _s.mulkler.isNotEmpty;

  // ---------------- Geçişler ----------------

  Future<void> _aranarak(String sonraki) async {
    _git('ara');
    final l = await agAra(sure: const Duration(milliseconds: 2400));
    if (!mounted || _adim != 'ara') return;
    _ofisler = l;
    _ofis = l.firstOrNull;
    _git(l.isEmpty ? (sonraki == 'ana' ? 'anakim' : sonraki == 'yonetici' ? 'nereye' : 'ofisyok') : 'ofis', iz: false);
  }

  void _kimDevam() {
    switch (_kim) {
      case 'tek':
        _sonra = () async {
          if ((_s.ayar['ag_mod'] ?? '') != 'tek') await _s.setAyar('ag_mod', 'tek');
        };
        _bitirmeyeGit();
      case 'ana':
        unawaited(_yedekAra());
      default:
        unawaited(_aranarak(_kim));
    }
  }

  Future<void> _yedekAra() async {
    _git('ara');
    final sonuc = await Future.wait([
      agAra(sure: const Duration(milliseconds: 2400)),
      () async {
        try {
          final l = await TamYedek.liste(await KurulumIsi.yedekYerleri(await _m.yedekKlasorleri()));
          final gorulen = <String>{};
          return [
            for (final y in l)
              if ((y.mulk + y.musteri) > 0 && gorulen.add('${y.tarih}')) y,
          ];
        } catch (e) {
          Gunluk.yaz('KURULUM yedek aranamadı HATA $e');
          return <OfisYedegi>[];
        }
      }(),
    ]);
    if (!mounted || _adim != 'ara') return;
    _ofisler = sonuc[0] as List<AgBulunan>;
    _ofis = _ofisler.firstOrNull;
    _yedekler = (sonuc[1] as List<OfisYedegi>).take(8).toList();
    _secYedek = 0;
    _git(_ofis != null ? 'anavar' : (_yedekler.isNotEmpty ? 'yedekler' : 'anakim'), iz: false);
  }

  void _bitirmeyeGit() {
    if (_setup) {
      _git(_onceki != null ? 'kur' : 'nasil');
      if (_onceki != null) unawaited(_kur());
    } else {
      unawaited(_uygula());
    }
  }

  Future<void> _kapan() async {
    KurulumSihirbazi.suruyor = false;
    _setup ? await KurulumIsi.programiAc(_yer.text) : widget.onBitti();
  }

  Future<void> _uygula() async {
    setState(() => _bekle = true);
    KurulumSihirbazi.suruyor = !_setup;
    try {
      await _sonra?.call();
      if (!mounted) return;
      // Taşıma ve geri yükleme sonucunu kendi sayfasında gösterir.
      if (!const {'tasi', 'geriyukle', 'hazir'}.contains(_adim)) await _kapan();
    } catch (e) {
      KurulumSihirbazi.suruyor = false;
      Gunluk.yaz('KURULUM uygulanamadı HATA $e');
      if (mounted) {
        setState(() {
          _bekle = false;
          _hata = L.t('kur.kurulamadi');
        });
      }
    }
  }

  // ---------------- Yönetici hesabı ve kodlar ----------------

  Future<void> _hesapOlustur() async {
    if (!_form.currentState!.validate()) return;
    if (_ofisKodu.isEmpty) {
      _ofisKodu = OfisKodu.uret(2);
      _yonKodu = OfisKodu.uret(3);
    }
    final ofisAd = _ofisAd.text.trim(), ad = _ad.text.trim(), kul = _kul.text.trim().toLowerCase(), sifre = _s1.text;
    final gecici = _kim == 'yonetici' && _anaSonra;
    _sonra = () async {
      final s = _s;
      await s.setAyar('giris_kullanici', kul);
      await s.setAyar('ad', ad);
      for (final k in ['giris_soru', 'giris_cevap', 'giris_tuz2']) {
        if ((s.ayar[k] ?? '').isNotEmpty) await s.setAyar(k, '');
      }
      await s.setAyar('ag_ofis_ad', ofisAd);
      await s.setAyar('ofis_kod_tuz', Giris.tuzUret());
      await s.setAyar('ofis_kodu', _ofisKodu);
      final tuz = Giris.tuzUret();
      await s.setAyar('yonetici_kod_tuz', tuz);
      await s.setAyar('yonetici_kod_ozet', Giris.ozet(OfisKodu.duz(_yonKodu), tuz));
      await s.setAyar('ag_gecici', gecici ? '1' : '');
      await Giris.sifreKaydet(s, sifre);
      await s.setAyar('ag_mod', 'ana'); // en son: yarıda kalırsa kurulmamış sayılır
    };
    _git('kodlar');
  }

  String get _kodMetni => [
    kTamAd,
    '${L.t('kur.ofis_adi')}: ${_ofisAd.text.trim()}',
    '${L.t('kur.yonetici_adi')}: ${_kul.text.trim().toLowerCase()}',
    '${L.t('kur.ofis_kodu')}: $_ofisKodu',
    '${L.t('kur.yonetici_kodu')}: $_yonKodu',
    '',
    L.t('kur.kod_not'),
  ].join('\r\n');

  Future<void> _txt() async {
    try {
      final yol = await FilePicker.platform.saveFile(
        fileName: '$kTamAd.txt',
        type: FileType.custom,
        allowedExtensions: ['txt'],
      );
      if (yol == null) return;
      await File(yol.toLowerCase().endsWith('.txt') ? yol : '$yol.txt').writeAsString('\uFEFF$_kodMetni');
      if (mounted) setState(() => _indirildi = true);
    } catch (e) {
      Gunluk.yaz('KURULUM kodlar yazılamadı HATA $e');
      if (mounted) setState(() => _hata = L.t('kur.kurulamadi'));
    }
  }

  // ---------------- Ofise bağlanma ----------------

  String _kodHatasi(String h) {
    if (h.startsWith('bekle:')) return L.t('kur.kod_bekle', {'n': ((int.tryParse(h.substring(6)) ?? 60) / 60).ceil()});
    return L.t(switch (h) {
      'kod' => 'kur.kod_yanlis',
      'var' => 'ag.kullanici_var',
      'yok' => 'kur.ofis_eski',
      'yedek' => 'kur.kurulamadi',
      'degisti' => 'kur.tasi_degisti',
      _ => 'ag.ulasilamadi',
    });
  }

  String get _adres => _ofis!.adres;

  Future<void> _katil() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _bekle = true;
      _hata = null;
    });
    final h = await _m.katil(_adres, _kod.text, _ad.text.trim(), _kul.text, _s1.text);
    if (!mounted) return;
    if (h != null) {
      setState(() {
        _bekle = false;
        _hata = _kodHatasi(h);
      });
      return;
    }
    _sonra = () async {};
    // Programın içinde ayar değişince bekleme ekranı kendiliğinden açılır.
    if (_setup) _bitirmeyeGit();
  }

  Future<void> _girisYap() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _bekle = true;
      _hata = null;
    });
    final iz = await guvenlikKoduOnayi(context, _adres);
    if (!mounted) return;
    KurulumSihirbazi.suruyor = !_setup;
    final r = iz == null
        ? 'ulasilamadi'
        : iz.isEmpty
        ? 'vazgec'
        : await _m.baglan(_adres, _kul.text.trim(), _s1.text, iz: iz);
    if (!mounted) return;
    if (r != null) {
      KurulumSihirbazi.suruyor = false;
      setState(() {
        _bekle = false;
        _hata = r == 'vazgec'
            ? null
            : L.t(switch (r) {
              'hatali' => 'ag.hatali',
              'yedek' => 'ag.katil_yedek_hata',
              _ => 'ag.ulasilamadi',
            });
      });
      return;
    }
    if (_setup) {
      await _m.durdur();
      _sonra = () async {};
      _bitirmeyeGit();
    } else {
      await _kapan();
    }
  }

  void _tasimayaGit() {
    if (OfisKodu.duz(_kod.text).length != 12) {
      setState(() => _hata = L.t('kur.kod_yanlis'));
      return;
    }
    _sonra = () async {
      _git('tasi', iz: false);
      final h = await _m.ofisiTasi(
        _adres,
        _kod.text,
        ilerleme: (_, o) {
          if (mounted) setState(() => _oran = o);
        },
      );
      if (!mounted) return;
      if (h == null) {
        if (_setup) await _m.durdur();
        _git('hazir', iz: false);
      } else {
        setState(() => _hata = _kodHatasi(h));
      }
    };
    _bitirmeyeGit();
  }

  // ---------------- Yedekten dönme ----------------

  Future<void> _yedekAc(File f) async {
    setState(() {
      _bekle = true;
      _hata = null;
    });
    try {
      await _acik?.temizle();
      _acik = await TamYedek.ac(f);
      _s1.clear();
      _git('yedekparola');
    } catch (_) {
      _acik = null;
      if (mounted) {
        setState(() {
          _bekle = false;
          _hata = L.t('yedekleme.yuklenemedi');
        });
      }
    }
  }

  int _parolaYanlis = 0;
  void _yedekParola() {
    if (_parolaYanlis >= 5) return;
    final kim = _acik!.parola(_s, _s1.text);
    if (kim == null) {
      _parolaYanlis++;
      setState(
        () => _hata = _parolaYanlis >= 5 ? L.t('giris.cok_deneme') : L.t('giris.yanlis', {'n': 5 - _parolaYanlis}),
      );
      return;
    }
    _acikParola = kim;
    _sonra = () async {
      _git('geriyukle', iz: false);
      try {
        await _m.geriYukle(_acik!, simdikiParola: _acikParola == 'simdiki');
        if ((_s.ayar['ag_mod'] ?? '').isEmpty) await _s.setAyar('ag_mod', 'tek');
        if (_setup) await _m.durdur();
        _git('hazir', iz: false);
      } catch (e) {
        Gunluk.yaz('KURULUM geri yükleme HATA $e');
        if (mounted) setState(() => _hata = L.t('yedekleme.yuklenemedi'));
      }
    };
    _bitirmeyeGit();
  }

  Future<void> _driveAra() async {
    setState(() {
      _bekle = true;
      _hata = null;
    });
    final d = Drive.ornek;
    try {
      await d.yukle();
      if (!d.bagli) await d.bagla();
      final l = await d.liste();
      if (l.isEmpty) {
        setState(() {
          _bekle = false;
          _hata = L.t('kur.yedek_yok');
        });
        return;
      }
      final f = await d.indir(l.first, await Directory.systemTemp.createTemp('compass_yedek_'));
      await _yedekAc(f);
    } catch (e) {
      Gunluk.yaz('KURULUM Drive HATA $e');
      if (mounted) {
        setState(() {
          _bekle = false;
          _hata = L.t('kur.drive_olmadi');
        });
      }
    }
  }

  Future<void> _dosyaSec() async {
    final sec = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: [TamYedek.uzanti]);
    final yol = sec?.files.single.path;
    if (yol != null && mounted) await _yedekAc(File(yol));
  }

  // ---------------- Güncelleme ----------------

  Future<void> _guncelDevam() async {
    if (_guncelSecim == 'vazgec') exit(0);
    if (_guncelSecim == 'yeniden') return _git('silinecek');
    setState(() => _bekle = true);
    _guncelleme = true;
    if (!_m.bagliMod && (_s.mulkler.isNotEmpty || _s.musteriler.isNotEmpty)) {
      try {
        await _m.yedekle(tur: 'guncelleme');
        _guncelYedek = true;
      } catch (e) {
        Gunluk.yaz('KURULUM güncelleme öncesi yedek HATA $e');
        if (!mounted) return;
        setState(() {
          _bekle = false;
          _hata = _yedekHatasi(e);
        });
        return;
      }
    }
    _sonra = () async {};
    _bitirmeyeGit();
  }

  Future<void> _yedekleSil() async {
    setState(() {
      _bekle = true;
      _hata = null;
    });
    try {
      if (_yedekYeri == 'drive') {
        final d = Drive.ornek;
        await d.yukle();
        if (!d.bagli) await d.bagla();
        await d.gonder(_s, await _m.yedekle());
        if (d.hata != null) throw StateError(d.hata!);
      } else {
        final yer = await FilePicker.platform.getDirectoryPath();
        if (yer == null) return setState(() => _bekle = false);
        await TamYedek.olustur(_s, _m, Directory(yer));
      }
      _s1.clear();
      _anladim = false;
      _git('silonay');
    } catch (e) {
      Gunluk.yaz('KURULUM silmeden önce yedek HATA $e');
      if (mounted) {
        setState(() {
          _bekle = false;
          _hata = _yedekHatasi(e);
        });
      }
    }
  }

  /// Kurulumda günlük ekranı yoktur; neden, hatanın altında kısaca yazar.
  String _yedekHatasi(Object e) {
    final n = '$e'.replaceAll(RegExp(r'\s+'), ' ');
    return '${L.t('kur.yedek_alinamadi')}\n(${n.length > 160 ? n.substring(0, 160) : n})';
  }

  bool _parolaDogru(String v) {
    if (_m.bagliMod) return _m.yerelSifreDogru(v);
    return !Giris.kurulu(_s) || Giris.sifreDogru(_s, v);
  }

  Future<void> _sil() async {
    if (_parolaYanlis >= 5 || !_anladim) return;
    if (!_parolaDogru(_s1.text)) {
      _parolaYanlis++;
      setState(
        () => _hata = _parolaYanlis >= 5 ? L.t('giris.cok_deneme') : L.t('giris.yanlis', {'n': 5 - _parolaYanlis}),
      );
      return;
    }
    setState(() => _bekle = true);
    await _m.herSeyiSil();
    _s1.clear();
    _parolaYanlis = 0;
    _gecmis.clear();
    _git('kim', iz: false);
  }

  // ---------------- Dosyaları kurma ----------------

  Future<void> _kur() async {
    if (_yer.text.trim().isEmpty) return;
    _ilerleme.value = 0;
    _git('kur', iz: _adim != 'kur');
    final tamam = await KurulumIsi.kur(
      yer: _yer.text.trim(),
      herkes: _herkes,
      simge: _onceki == null && _simge,
      ag: _agIzin,
      acilis: _acilis,
      ilerleme: (v) => _ilerleme.value = v > _ilerleme.value ? v : _ilerleme.value,
    );
    if (!mounted || tamam) return;
    _git('kurulamadi', iz: false);
  }

  Future<void> _basla() async {
    if (_guncelleme) return _git('hazir', iz: false);
    await _uygula();
  }

  // ---------------- Görünüm ----------------

  Widget _dugme(String t, VoidCallback? f, {bool altin = false, bool kirmizi = false}) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 12),
    child: SizedBox(
      height: 48,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: kirmizi
              ? const Color(0xFFDC2626)
              : altin
              ? (f == null ? const Color(0x66E9B94E) : const Color(0xFFF0C768))
              : null,
          foregroundColor: altin ? const Color(0xFF0B1F3A) : Colors.white,
          disabledForegroundColor: altin ? const Color(0xAA0B1F3A) : Colors.white38,
          side: altin || kirmizi ? BorderSide.none : const BorderSide(color: Color(0x40FFFFFF), width: 1.4),
          padding: const EdgeInsets.symmetric(horizontal: 26),
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 16.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
        onPressed: f,
        child: Text(t),
      ),
    ),
  );

  Widget _baglanti(String t, VoidCallback? f) => TextButton(
    onPressed: f,
    child: Text(t, style: const TextStyle(color: _altinAcik, fontSize: 15, fontWeight: FontWeight.w600)),
  );

  Widget _p(String t, {double ust = 0, Color renk = _yazi}) => Padding(
    padding: EdgeInsets.only(top: ust),
    child: Text(t, style: TextStyle(color: renk, fontSize: 17, height: 1.45)),
  );

  /// Başlık, içerik ve alt düğmeler. [gece] null değilse solda resimli şerit olur.
  Widget _sayfa(String baslik, List<Widget> ic, List<Widget> dugmeler, {Widget? altSol, bool? gece}) {
    final govde = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(42, 30, 42, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        baslik,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: gece == null ? 27 : 30,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (gece == null) Image.asset('assets/logo/amblem_ikon.png', height: 50),
                  ],
                ),
                const SizedBox(height: 18),
                ...ic,
                if (_hata != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(
                      _hata!,
                      style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 15.5, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 16),
          decoration: const BoxDecoration(
            color: Color(0xFF07162D),
            border: Border(top: BorderSide(color: Color(0x1FFFFFFF))),
          ),
          child: Row(
            children: [
              if (_bekle)
                const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3, color: _altin))
              else
                if (altSol != null) altSol,
              const Spacer(),
              ...dugmeler,
            ],
          ),
        ),
      ],
    );
    if (gece == null) return govde;
    return Row(
      children: [
        Container(
          width: 330,
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage('assets/kurulum/sol_${gece ? 'gece' : 'gun'}.webp'),
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
            ),
            border: const BorderDirectional(end: BorderSide(color: Color(0x66E9B94E))),
          ),
          child: Column(
            children: [
              const SizedBox(height: 52),
              Image.asset('assets/logo/amblem.png', width: 165),
              const SizedBox(height: 18),
              Text(
                'COMPASS PRO',
                style: TextStyle(
                  fontFamily: 'DejaVuSerif',
                  fontSize: 23,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                  color: gece ? _altinAcik : const Color(0xFF0B1F3A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                kImza,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontFamily: 'GreatVibes',
                  fontSize: 30,
                  color: gece ? _altinAcik : const Color(0xFF0B1F3A),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: govde),
      ],
    );
  }

  Widget _sec(bool secili, String b, String a, VoidCallback f, {Color renk = _altin, Widget? on}) => Padding(
    padding: const EdgeInsets.only(bottom: 11),
    child: Semantics(
      selected: secili,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _bekle ? null : f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: secili ? renk.withValues(alpha: .11) : const Color(0x0DFFFFFF),
            border: Border.all(color: secili ? renk : const Color(0x26FFFFFF), width: 1.6),
          ),
          child: Row(
            children: [
              on ??
                  Icon(
                    secili ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: secili ? renk : _soluk,
                    size: 25,
                  ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    if (a.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(a, style: const TextStyle(color: _soluk, fontSize: 14.5, height: 1.35)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _kutu(String b, String a, Color renk, Widget on) => _sec(true, b, a, () {}, renk: renk, on: on);
  Widget get _uyariIkon => const Icon(Icons.warning_amber_rounded, color: Color(0xFFFBBF24), size: 32);
  Widget get _yesilNokta => const Icon(Icons.circle, color: Color(0xFF34D399), size: 13);

  Widget _onay(bool v, String t, ValueChanged<bool> f, {String? alt}) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: () => setState(() => f(!v)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(v ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: v ? _altin : _soluk, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: const TextStyle(color: Colors.white, fontSize: 17, height: 1.45)),
                if (alt != null) Text(alt, style: const TextStyle(color: _soluk, fontSize: 14, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _not(String t) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(9),
      color: const Color(0x14E9B94E),
      border: Border.all(color: const Color(0x4DE9B94E)),
    ),
    child: Text(t, style: const TextStyle(color: _altinAcik, fontSize: 15, height: 1.4)),
  );

  Widget _alan(TextEditingController c, String e, {bool odak = false, VoidCallback? gonder, String? Function(String)? k}) =>
      TextFormField(
        controller: c,
        autofocus: odak,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        style: const TextStyle(color: Colors.white, fontSize: 16.5),
        decoration: InputDecoration(labelText: e),
        validator: (v) => (v ?? '').trim().isEmpty ? L.t('giris.bos') : k?.call(v!.trim()),
        onFieldSubmitted: gonder == null ? null : (_) => gonder(),
      );

  Widget _sifre(TextEditingController c, String e, {bool tekrar = false, bool kural = true, bool odak = false, VoidCallback? gonder}) =>
      SifreAlani(
        c: c,
        etiket: e,
        autofocus: odak,
        validator: (v) => tekrar
            ? (v != _s1.text ? L.t('giris.eslesmiyor') : null)
            : (kural && (v ?? '').length < 6 ? L.t('giris.kisa') : null),
        onSubmitted: gonder == null ? null : (_) => gonder(),
      );

  Widget _iki(Widget a, Widget b) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Expanded(child: a), const SizedBox(width: 16), Expanded(child: b)],
    ),
  );

  Widget _ilerlemeCubugu(String t, double? v) => Padding(
    padding: const EdgeInsets.only(top: 120),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 17))),
            if (v != null)
              Text(
                '%${(v * 100).round()}',
                textDirection: TextDirection.ltr,
                style: const TextStyle(color: _altinAcik, fontWeight: FontWeight.w800, fontSize: 17),
              ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: LinearProgressIndicator(value: v, minHeight: 15, color: _altin, backgroundColor: const Color(0x26FFFFFF)),
        ),
      ],
    ),
  );

  Widget _tamam(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        const Icon(Icons.check_rounded, color: Color(0xFF34D399), size: 23),
        const SizedBox(width: 10),
        Expanded(child: Text(t, style: const TextStyle(color: _yazi, fontSize: 17))),
      ],
    ),
  );

  Widget get _geriDugme => _dugme(L.t('giris.geri'), _bekle || _gecmis.isEmpty ? null : _geri);
  Widget _devam(VoidCallback? f, [String? t]) => _dugme(t ?? L.t('ag.devam'), _bekle ? null : f, altin: true);
  String get _sayilar => L.t('kur.sayilar', {'m': _s.mulkler.length, 'c': _s.musteriler.length});

  Widget _icerik() {
    switch (_adim) {
      case 'hosgeldin':
        return _sayfa(
          L.t('kur.hosgeldin'),
          [
            _p(L.t('kur.hosgeldin_alt')),
            const SizedBox(height: 26),
            Row(
              children: [
                Text(L.t('kur.dil'), style: const TextStyle(color: _soluk, fontSize: 17)),
                const SizedBox(width: 14),
                SizedBox(
                  width: 240,
                  child: DropdownButtonFormField<String>(
                    initialValue: L.kod,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [for (final d in kDiller) DropdownMenuItem(value: d.kod, child: Text(d.yerelAd))],
                    onChanged: (k) async {
                      if (k != null) await L.sec(k);
                      if (mounted) setState(() {});
                    },
                  ),
                ),
              ],
            ),
          ],
          [_dugme(L.t('kur.vazgec'), () => exit(0)), _devam(() => _git(_kurulu ? 'kurulu' : 'kim'))],
          gece: true,
        );

      case 'kim':
        return _sayfa(
          L.t('kur.kim'),
          [
            for (final k in ['yonetici', 'danisman', 'ana', 'tek'])
              _sec(_kim == k, L.t('kur.$k'), L.t('kur.${k}_alt'), () => setState(() => _kim = k)),
          ],
          [if (_gecmis.isNotEmpty) _geriDugme, _devam(_kimDevam)],
        );

      case 'ara':
        return _sayfa(
          L.t('kur.araniyor'),
          [
            const SizedBox(height: 120),
            const Center(
              child: SizedBox(width: 58, height: 58, child: CircularProgressIndicator(strokeWidth: 5, color: _altin)),
            ),
          ],
          [_geriDugme],
        );

      case 'ofisyok':
        return _sayfa(
          L.t('kur.ofis_yok'),
          [
            _p(L.t('kur.ofis_yok_alt')),
            const SizedBox(height: 18),
            Form(
              key: _form,
              child: _alan(
                _ip,
                L.t('ag.ip_adresi'),
                k: (v) => RegExp(r'^[\w.\-]+(:\d+)?$').hasMatch(v) ? null : L.t('ag.ip_adresi'),
                gonder: _elleBaglan,
              ),
            ),
          ],
          [_geriDugme, _dugme(L.t('ag.yeniden_ara'), _yeniden), _devam(_elleBaglan)],
        );

      case 'ofis':
        return _sayfa(
          L.t('kur.ofis_sizin'),
          [
            for (final o in _ofisler)
              _sec(_ofis == o, o.ad, L.t('kur.ofis_hazir'), () => setState(() => _ofis = o), renk: const Color(0xFF34D399)),
          ],
          [
            _dugme(L.t('kur.hayir'), () => _git(_kim == 'yonetici' ? 'nereye' : 'ofisyok')),
            _devam(() => _git(_kim == 'yonetici' ? 'giris' : 'katil'), L.t('kur.evet_baglan')),
          ],
          altSol: _baglanti(L.t('giris.geri'), _geri),
        );

      case 'katil':
        return _sayfa(
          L.t('kur.katil'),
          [
            Form(
              key: _form,
              child: Column(
                children: [
                  _iki(_alan(_kod, L.t('kur.ofis_kodu'), odak: true), _alan(_ad, L.t('profile.ad_soyad'))),
                  Padding(padding: const EdgeInsets.only(bottom: 13), child: _alan(_kul, L.t('giris.kullanici'))),
                  _iki(
                    _sifre(_s1, L.t('giris.sifre')),
                    _sifre(_s2, L.t('giris.sifre_tekrar'), tekrar: true, gonder: _katil),
                  ),
                ],
              ),
            ),
            _not(L.t('kur.katil_not')),
          ],
          [_geriDugme, _devam(_katil, L.t('kur.katil_gonder'))],
          altSol: _baglanti(L.t('kur.adim_var'), () => _git('giris')),
        );

      case 'giris':
        return _sayfa(
          L.t(_kim == 'yonetici' ? 'kur.yonetici_giris' : 'ag.ofise_baglan'),
          [
            _kutu(_ofis!.ad, L.t('kur.ofis_hazir'), const Color(0xFF34D399), _yesilNokta),
            const SizedBox(height: 6),
            Form(
              key: _form,
              child: Column(
                children: [
                  _alan(_kul, L.t('giris.kullanici'), odak: true),
                  const SizedBox(height: 13),
                  _sifre(_s1, L.t('giris.sifre'), kural: false, gonder: _girisYap),
                ],
              ),
            ),
          ],
          [_geriDugme, _devam(_girisYap, L.t('giris.giris'))],
        );

      case 'nereye':
        return _sayfa(
          L.t('kur.nereye'),
          [
            _p(L.t('kur.nereye_alt')),
            const SizedBox(height: 16),
            _sec(_anaSonra, L.t('kur.sonra'), L.t('kur.sonra_alt'), () => setState(() => _anaSonra = true)),
            _sec(!_anaSonra, L.t('kur.burasi'), L.t('kur.burasi_alt'), () => setState(() => _anaSonra = false)),
          ],
          [_geriDugme, _devam(() => _git('hesap'))],
        );

      case 'anakim':
        return _sayfa(
          L.t('kur.ana_sor'),
          [
            _sec(_kodVar, L.t('kur.kodum_var'), L.t('kur.kodum_var_alt'), () => setState(() => _kodVar = true)),
            _sec(!_kodVar, L.t('kur.ilk_kurulum'), L.t('kur.ilk_kurulum_alt'), () => setState(() => _kodVar = false)),
            Row(
              children: [
                _baglanti(L.t('kur.drive_ara'), _bekle ? null : _driveAra),
                _baglanti(L.t('kur.dosya_sec'), _bekle ? null : _dosyaSec),
              ],
            ),
          ],
          [_geriDugme, _devam(() => _git(!_kodVar ? 'hesap' : (_ofis == null ? 'ofisyok' : 'kodgir')))],
        );

      case 'anavar':
        return _sayfa(
          L.t('kur.ana_var'),
          [
            _kutu(_ofis!.ad, L.t('kur.ana_var_alt'), const Color(0xFFF59E0B), _uyariIkon),
            const SizedBox(height: 6),
            _p(L.t('kur.ana_var_not')),
          ],
          [_geriDugme, _devam(() => _git('kodgir'), L.t('kur.kodum_var'))],
          altSol: _baglanti(L.t('kur.baska_ofis'), () => _git(_yedekler.isEmpty ? 'hesap' : 'yedekler')),
        );

      case 'kodgir':
        return _sayfa(
          L.t('kur.yonetici_kodu'),
          [
            _kutu(_ofis!.ad, L.t('kur.ofis_hazir'), const Color(0xFF34D399), _yesilNokta),
            const SizedBox(height: 6),
            Form(key: _form, child: _alan(_kod, L.t('kur.yonetici_kodu'), odak: true, gonder: _tasimayaGit)),
            _not(L.t('kur.tasi_not')),
          ],
          [_geriDugme, _devam(_tasimayaGit)],
        );

      case 'tasi':
        return _sayfa(
          L.t('kur.tasiniyor'),
          [if (_hata == null) _ilerlemeCubugu(_ofis?.ad ?? '', _oran > 0 && _oran < 1 ? _oran : null), _p(L.t('kur.tasi_not'), ust: 26, renk: _soluk)],
          [
            if (_hata != null) ...[
              _dugme(L.t('kur.kodu_duzelt'), () => _git('kodgirson', iz: false)),
              _devam(() => unawaited(_uygula()), L.t('kur.yeniden_dene')),
            ],
          ],
        );

      case 'kodgirson':
        return _sayfa(
          L.t('kur.yonetici_kodu'),
          [Form(key: _form, child: _alan(_kod, L.t('kur.yonetici_kodu'), odak: true))],
          [_devam(() => unawaited(_uygula()))],
        );

      case 'hesap':
        return _sayfa(
          L.t('kur.hesap'),
          [
            Form(
              key: _form,
              child: Column(
                children: [
                  _iki(_alan(_ofisAd, L.t('kur.ofis_adi'), odak: true), _alan(_ad, L.t('profile.ad_soyad'))),
                  Padding(padding: const EdgeInsets.only(bottom: 13), child: _alan(_kul, L.t('kur.yonetici_adi'))),
                  _iki(
                    _sifre(_s1, L.t('giris.sifre')),
                    _sifre(_s2, L.t('giris.sifre_tekrar'), tekrar: true, gonder: _hesapOlustur),
                  ),
                ],
              ),
            ),
            _not(L.t('kur.hesap_not')),
          ],
          [_geriDugme, _devam(_hesapOlustur, L.t('giris.olustur'))],
        );

      case 'kodlar':
        Widget satir(String a, String b, {bool kod = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              SizedBox(width: 190, child: Text(a, style: const TextStyle(color: _soluk, fontSize: 16))),
              Expanded(
                child: SelectableText(
                  b,
                  textDirection: kod ? TextDirection.ltr : null,
                  style: TextStyle(
                    color: kod ? _altinAcik : Colors.white,
                    fontSize: kod ? 19 : 16.5,
                    letterSpacing: kod ? 1.6 : 0,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        );
        return _sayfa(
          L.t('kur.bilgiler'),
          [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x80E9B94E)),
                color: const Color(0x0DFFFFFF),
              ),
              child: Column(
                children: [
                  satir(L.t('kur.ofis_adi'), _ofisAd.text.trim()),
                  satir(L.t('kur.yonetici_adi'), _kul.text.trim().toLowerCase()),
                  satir(L.t('kur.ofis_kodu'), _ofisKodu, kod: true),
                  satir(L.t('kur.yonetici_kodu'), _yonKodu, kod: true),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Transform.translate(
                  offset: const Offset(-12, 0),
                  child: Row(
                    children: [
                      _dugme('${_kopyalandi ? '✓ ' : ''}${L.t('kur.kopyala')}', () async {
                        await Clipboard.setData(ClipboardData(text: _kodMetni));
                        if (mounted) setState(() => _kopyalandi = true);
                      }),
                      _dugme('${_indirildi ? '✓ ' : ''}${L.t('kur.txt')}', _txt),
                    ],
                  ),
                ),
              ],
            ),
            _p(L.t('kur.kod_not'), ust: 12, renk: _soluk),
            _onay(_kaydettim, L.t('kur.kaydettim'), (v) => _kaydettim = v),
          ],
          [_geriDugme, _devam(_kaydettim ? () => Drive.ornek.hazir ? _git('drive') : _bitirmeyeGit() : null)],
        );

      case 'drive':
        final d = Drive.ornek;
        return ListenableBuilder(
          listenable: d,
          builder: (_, _) => _sayfa(
            L.t('kur.drive'),
            [
              _p(L.t('kur.drive_alt')),
              const SizedBox(height: 18),
              if (d.bagli)
                _kutu(L.t('kur.drive_bagli'), d.eposta, const Color(0xFF34D399), _yesilNokta)
              else
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Transform.translate(
                    offset: const Offset(-12, 0),
                    child: _dugme(
                      L.t('kur.drive_bagla'),
                      d.baglaniyor
                          ? null
                          : () async {
                            setState(() => _hata = null);
                            try {
                              await d.yukle();
                              await d.bagla();
                            } catch (_) {
                              if (mounted) setState(() => _hata = L.t('kur.drive_olmadi'));
                            }
                          },
                      altin: true,
                    ),
                  ),
                ),
            ],
            [
              _geriDugme,
              if (!d.bagli) _dugme(L.t('kur.simdi_degil'), _bitirmeyeGit),
              _devam(d.bagli ? _bitirmeyeGit : null),
            ],
          ),
        );

      case 'nasil':
        return _sayfa(
          L.t('kur.nasil'),
          [
            _onay(_simge, L.t('kur.simge'), (v) => _simge = v),
            _onay(_agIzin, L.t('kur.ag_izin'), (v) => _agIzin = v, alt: L.t('kur.ag_izin_alt')),
            _onay(_acilis, L.t('kur.acilista'), (v) => _acilis = v),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _yer,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    decoration: InputDecoration(labelText: L.t('kur.yer')),
                  ),
                ),
                _dugme(L.t('kur.degistir'), () async {
                  final d = await FilePicker.platform.getDirectoryPath();
                  if (d != null && mounted) {
                    setState(() => _yer.text = p.basename(d) == 'Compass Pro' ? d : p.join(d, 'Compass Pro'));
                  }
                }),
              ],
            ),
            if (_herkes) _p(L.t('kur.izin_sorar'), ust: 16, renk: _soluk),
          ],
          [_geriDugme, _devam(_kur, L.t('kur.kur'))],
        );

      case 'kur':
        return KurulumSahnesi(ilerleme: _ilerleme, onBasla: _basla, dugme: _guncelleme ? L.t('ag.devam') : null);

      case 'kurulamadi':
        return _sayfa(
          L.t('kur.kurulamadi'),
          [_p(L.t(_herkes ? 'kur.izin_yok' : 'kur.kurulamadi_alt'))],
          [
            _dugme(L.t('kur.vazgec'), () => exit(0)),
            if (_herkes)
              _dugme(L.t('kur.yalniz_ben'), () {
                _herkes = false;
                _agIzin = false;
                _yer.text = KurulumIsi.varsayilanYer(herkes: false);
                unawaited(_kur());
              }),
            _devam(_kur, L.t('kur.yeniden_dene')),
          ],
        );

      case 'yedekler':
        String yer(OfisYedegi y) => p.dirname(y.dosya.path);
        return _sayfa(
          L.t('kur.yedek_bulundu'),
          [
            for (final (i, y) in _yedekler.indexed)
              _sec(
                _secYedek == i,
                DateFormat('d MMMM y HH:mm', L.kod).format(y.tarih),
                '${L.t('kur.sayilar', {'m': y.mulk, 'c': y.musteri})}\n${yer(y)}',
                () => setState(() => _secYedek = i),
              ),
            Row(
              children: [
                _baglanti(L.t('kur.drive_ara'), _bekle ? null : _driveAra),
                _baglanti(L.t('kur.dosya_sec'), _bekle ? null : _dosyaSec),
              ],
            ),
          ],
          [_geriDugme, _devam(() => _yedekAc(_yedekler[_secYedek].dosya), L.t('kur.bu_yedek'))],
          altSol: _baglanti(L.t('kur.yedeksiz'), () => _git('anakim')),
        );

      case 'yedekparola':
        final b = _acik!.bilgi;
        return _sayfa(
          L.t('kur.parola_sor'),
          [
            _kutu(
              b.ofis.isEmpty ? 'Compass Pro' : b.ofis,
              '${DateFormat('d MMMM y HH:mm', L.kod).format(b.tarih)} · ${L.t('kur.sayilar', {'m': b.mulk, 'c': b.musteri})}',
              const Color(0xFF34D399),
              _yesilNokta,
            ),
            const SizedBox(height: 6),
            _sifre(_s1, L.t('kur.parola_sor'), kural: false, odak: true, gonder: _yedekParola),
          ],
          [_geriDugme, _devam(_yedekParola, L.t('kur.geri_yukle'))],
        );

      case 'geriyukle':
        return _sayfa(
          L.t('kur.geri_yukleniyor'),
          [if (_hata == null) _ilerlemeCubugu(_acik?.bilgi.ofis ?? '', null)],
          [if (_hata != null) _devam(() => unawaited(_uygula()), L.t('kur.yeniden_dene'))],
        );

      case 'hazir':
        final ofis = _s.ayar['ag_ofis_ad'] ?? '';
        return _sayfa(
          L.t(_guncelleme ? 'kur.guncellendi' : 'kur.hazir'),
          [
            if (ofis.isNotEmpty) _tamam(ofis),
            _tamam(L.t('kur.yerinde', {'s': _sayilar})),
            if (_guncelYedek) _tamam(L.t('kur.yedegi_alindi')),
            if (!_guncelleme) _tamam(L.t('kur.her_gun')),
          ],
          [_devam(_kapan, L.t('kur.ac'))],
          gece: false,
        );

      // ---- Güncelleme ----
      case 'kurulu':
        final eski = _s.ayar['son_surum'] ?? '', e = KurulumIsi.surumNo(eski), y = KurulumIsi.surumNo(kSurumNo);
        final yeniVar = e > y && y > 0, ayni = e == y && e > 0;
        return _sayfa(
          L.t(yeniVar ? 'kur.yeni_var' : 'kur.kurulu'),
          [
            Row(
              children: [
                if (e > 0) Expanded(child: _p(L.t('kur.surumler', {'a': e, 'b': y}), renk: _altinAcik)) else const Spacer(),
                Text(_sayilar, style: const TextStyle(color: _soluk, fontSize: 15.5)),
              ],
            ),
            const SizedBox(height: 14),
            if (!yeniVar) ...[
              _sec(
                _guncelSecim == 'guncelle',
                L.t(ayni ? 'kur.onar' : 'kur.guncelle'),
                L.t('kur.guncelle_alt'),
                () => setState(() => _guncelSecim = 'guncelle'),
              ),
              _sec(
                _guncelSecim == 'yeniden',
                L.t('kur.yeniden'),
                L.t('kur.yeniden_alt'),
                () => setState(() => _guncelSecim = 'yeniden'),
              ),
              _sec(
                _guncelSecim == 'vazgec',
                L.t('kur.vazgec'),
                L.t('kur.vazgec_alt'),
                () => setState(() => _guncelSecim = 'vazgec'),
              ),
            ] else
              _p(L.t('kur.vazgec_alt')),
          ],
          [_geriDugme, yeniVar ? _devam(() => exit(0), L.t('kur.kapat')) : _devam(_guncelDevam)],
        );

      case 'silinecek':
        final bagli = _m.bagliMod;
        return _sayfa(
          L.t('kur.silinecek'),
          [
            _kutu(L.t('kur.geri_alinamaz'), L.t('kur.silinecek_alt', {'s': _sayilar}), const Color(0xFFF59E0B), _uyariIkon),
            if (!bagli) ...[
              _p(L.t('kur.once_yedek'), ust: 8),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _sec(
                      _yedekYeri == 'klasor',
                      L.t('kur.yedek_klasor'),
                      L.t('kur.yedek_klasor_alt'),
                      () => setState(() => _yedekYeri = 'klasor'),
                    ),
                  ),
                  if (Drive.ornek.hazir) ...[
                    const SizedBox(width: 14),
                    Expanded(
                      child: _sec(
                        _yedekYeri == 'drive',
                        'Google Drive',
                        Drive.ornek.eposta,
                        () => setState(() => _yedekYeri = 'drive'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
          [
            _geriDugme,
            if (bagli) _devam(() => _git('silonay')) else _devam(_yedekleSil, L.t('kur.yedek_al_devam')),
          ],
          altSol: bagli
              ? null
              : TextButton(
                onPressed: () => _git('silonay'),
                child: Text(L.t('kur.yedeksiz_devam'), style: const TextStyle(color: _soluk, fontSize: 15)),
              ),
        );

      case 'silonay':
        return _sayfa(
          L.t('kur.silinecek'),
          [
            _kutu(L.t('kur.geri_alinamaz'), L.t('kur.silinecek_alt', {'s': _sayilar}), const Color(0xFFF59E0B), _uyariIkon),
            const SizedBox(height: 8),
            if (_m.bagliMod || Giris.kurulu(_s)) _sifre(_s1, L.t('giris.sifre'), kural: false, odak: true),
            const SizedBox(height: 10),
            _onay(_anladim, L.t('kur.anladim'), (v) => _anladim = v),
          ],
          [_geriDugme, _dugme(L.t('kur.sil_yukle'), _anladim && !_bekle ? _sil : null, kirmizi: true)],
        );
    }
    return const SizedBox.shrink();
  }

  void _yeniden() {
    _geri();
    _kim == 'ana' ? unawaited(_yedekAra()) : unawaited(_aranarak(_kim));
  }

  void _elleBaglan() {
    if (!_form.currentState!.validate()) return;
    var a = _ip.text.trim();
    if (!a.contains(':')) a = '$a:47820';
    _ofis = AgBulunan(ofisId: '', ad: a, adres: a, kisi: 0);
    _git(switch (_kim) {
      'ana' => 'kodgir',
      'yonetici' => 'giris',
      _ => 'katil',
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final sayfa = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: KeyedSubtree(key: ValueKey(_adim), child: _icerik()),
    );
    final kutu = Theme(
      data: kurulumTemasi(),
      child: Material(
        color: const Color(0xFF0B1C36),
        child: SizedBox.fromSize(size: KurulumSahnesi.olcu, child: sayfa),
      ),
    );
    if (_setup) {
      // Kurulum penceresi bu ölçüdedir; ekran ölçeği farklıysa içerik oranını koruyarak sığar.
      return Scaffold(
        backgroundColor: const Color(0xFF0B1C36),
        body: Center(child: FittedBox(child: kutu)),
      );
    }
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.4, -0.8),
            radius: 1.3,
            colors: [Color(0xFF13305E), Color(0xFF06111F)],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0x66E9B94E)),
                  boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 40, offset: Offset(0, 16))],
                ),
                child: kutu,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

ThemeData kurulumTemasi() => ThemeData.dark(useMaterial3: true).copyWith(
  colorScheme: const ColorScheme.dark(primary: _altin),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.05),
    labelStyle: const TextStyle(color: _soluk, fontSize: 16),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: Color(0x33FFFFFF), width: 1.4),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: _altin, width: 1.6),
    ),
  ),
);

/// Danışmanın katılma isteği yöneticide: onaylanana kadar bu bilgisayara hiçbir kayıt gelmez.
class KatilmaBekleme extends StatefulWidget {
  const KatilmaBekleme({super.key, required this.onBaglandi, this.aralik = const Duration(seconds: 5)});
  final VoidCallback onBaglandi;
  final Duration aralik;
  @override
  State<KatilmaBekleme> createState() => _KatilmaBeklemeState();
}

class _KatilmaBeklemeState extends State<KatilmaBekleme> {
  Timer? _t;
  String _durum = 'bekliyor';
  bool _soruyor = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(widget.aralik, (_) => _sor());
    unawaited(_sor());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _sor() async {
    if (_soruyor || _durum == 'red' || _durum == 'yok') return;
    _soruyor = true;
    try {
      final d = await AgMotor.ornek.katilDurum();
      if (!mounted) return;
      if (d == 'onay') {
        _t?.cancel();
        return widget.onBaglandi();
      }
      setState(() => _durum = d);
    } finally {
      _soruyor = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = AgMotor.ornek.katilma;
    final bitti = _durum == 'red' || _durum == 'yok';
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.4),
            radius: 1.1,
            colors: [Color(0xFF1D3B6E), Color(0xFF0B1F3A), Color(0xFF06111F)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/logo/amblem_ikon.png', height: 120),
                const SizedBox(height: 24),
                Text(
                  L.t(bitti ? 'kur.istek_red' : 'kur.onay_bekle'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Text(
                  L.t(
                    bitti
                        ? 'kur.istek_red_alt'
                        : _durum == 'ulasilamadi'
                        ? 'ag.ulasilamadi'
                        : _durum == 'yedek'
                        ? 'ag.katil_yedek_hata'
                        : 'kur.onay_bekle_alt',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _yazi, fontSize: 17),
                ),
                if (!bitti)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: SizedBox(width: 42, height: 42, child: CircularProgressIndicator(strokeWidth: 4, color: _altin)),
                  )
                else
                  const SizedBox(height: 24),
                if (k != null)
                  Text('${k['ad']} · ${k['ofisAd']}', style: const TextStyle(color: _soluk, fontSize: 15)),
                const SizedBox(height: 18),
                TextButton(
                  onPressed: () async {
                    _t?.cancel();
                    await AgMotor.ornek.katilmaktanVazgec();
                  },
                  child: Text(
                    L.t(bitti ? 'kur.bastan' : 'kur.vazgec'),
                    style: const TextStyle(color: _altinAcik, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Yöneticinin ekranında üstte açılan "Yeni danışman isteği" kartı. "Sonra" denirse Ofis ağı sayfasında bekler.
class IstekKarti extends StatefulWidget {
  const IstekKarti({super.key, required this.child});
  final Widget child;
  @override
  State<IstekKarti> createState() => _IstekKartiState();
}

class _IstekKartiState extends State<IstekKarti> {
  final _ertelenen = <int>{};

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      ListenableBuilder(
        listenable: AgMotor.ornek,
        builder: (context, _) {
          final m = AgMotor.ornek;
          final i = m.yonetici ? m.istekler.where((i) => !_ertelenen.contains(i.no)).firstOrNull : null;
          if (i == null) return const SizedBox.shrink();
          return Positioned(
            top: 24,
            left: 0,
            right: 0,
            child: Center(
              child: IstekPaneli(istek: i, onSonra: () => setState(() => _ertelenen.add(i.no)), key: ValueKey(i.no)),
            ),
          );
        },
      ),
    ],
  );
}

class IstekPaneli extends StatefulWidget {
  const IstekPaneli({super.key, required this.istek, this.onSonra});
  final KatilmaIstegi istek;
  final VoidCallback? onSonra;
  @override
  State<IstekPaneli> createState() => _IstekPaneliState();
}

class _IstekPaneliState extends State<IstekPaneli> {
  bool _bekle = false;
  String? _hata;

  Future<void> _karar(bool onay) async {
    setState(() {
      _bekle = true;
      _hata = null;
    });
    final r = await AgMotor.ornek.istekKarar(widget.istek.no, onay);
    if (!mounted) return;
    setState(() {
      _bekle = false;
      _hata = switch (r) {
        'var' => L.t('ag.kullanici_var'),
        'ulasilamadi' => L.t('ag.ulasilamadi'),
        _ => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.istek;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 560,
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
        decoration: BoxDecoration(
          color: const Color(0xFF0F2444),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _altin, width: 1.4),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 36, offset: Offset(0, 14))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              L.t('kur.istek_baslik'),
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              '${i.ad} (${i.kullanici})',
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              '${i.cihazAd} · ${DateFormat('d MMM HH:mm', L.kod).format(i.zaman)}',
              style: const TextStyle(color: _soluk, fontSize: 14),
            ),
            const SizedBox(height: 10),
            Text(L.t('kur.istek_not'), style: const TextStyle(color: _altinAcik, fontSize: 14.5, height: 1.4)),
            if (_hata != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_hata!, style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w700)),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (widget.onSonra != null)
                  TextButton(
                    onPressed: widget.onSonra,
                    child: Text(L.t('kur.simdi_degil'), style: const TextStyle(color: _soluk)),
                  ),
                const Spacer(),
                OutlinedButton(
                  onPressed: _bekle ? null : () => _karar(false),
                  child: Text(L.t('kur.reddet'), style: const TextStyle(color: Colors.white)),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _altin, foregroundColor: const Color(0xFF0B1F3A)),
                  onPressed: _bekle ? null : () => _karar(true),
                  child: Text(L.t('kur.onayla'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
