import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../arac_kaydi.dart';
import '../kesif.dart';
import '../l10n.dart';
import '../foto.dart';
import '../main.dart' show kSurumNo;
import '../models.dart';
import '../pro_sorusu.dart';
import '../profil_resmi.dart';
import '../screens/paywall.dart' show ofisPaketiMaili;
import '../screens/arama_screen.dart';
import '../screens/portfolio_screen.dart' show MulkFormScreen;
import '../theme.dart';
import '../widgets.dart';
import 'asistan/asistan_aletler.dart';
import 'asistan/asistan_motor.dart';
import 'asistan/asistan_ui.dart';
import 'asistan/ilan_cek.dart';
import 'asistan/tarayici.dart';
import 'asistan/webden_ekle.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ortak.dart';
import 'ag/ag_ui.dart';
import 'tel/tel_sunucu.dart';
import 'tel/eslesme_gosterisi.dart';
import 'tel/eslesme_hatirlatma.dart';
import 'tel/tel_ui.dart';
import 'yayin_akisi.dart';
import 'ajanda.dart';
import 'araclar.dart';
import 'belgeler.dart';
import 'bugun.dart';
import 'gelir.dart';
import 'harita.dart';
import 'mesajlar.dart';
import 'musteriler.dart';
import 'ortak.dart';
import 'piyasa.dart';
import 'portfoy.dart';
import 'profil.dart';
import 'yedekleme.dart';
import 'aura/aura_tur.dart';
import 'aura/tur_hedef.dart';

/// Windows (ve diğer masaüstü) sürümü mü? Telefon ve tablette false.
bool get masaustuMu =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Masaüstü sayfaları (menü sırası).
class MS {
  static const bugun = 0, portfoy = 1, musteriler = 2, ajanda = 3, harita = 4;
  static const piyasa = 5, gelir = 6, belgeler = 7, araclar = 8, profil = 9, mesajlar = 10;

  /// Menüde yok; asistan ya da web araması açınca görünen program içi tarayıcı.
  static const tarayici = 11;

  /// Menüde yok; Profil'deki "Yedeklemeyi aç" ile açılır.
  static const yedekleme = 12;
  static const sayi = 13;
}

/// Sayfalar arasında paylaşılan seçim: Bugün'de tıklanan mülk Portföy'de açık gelir.
class MasaustuSecim {
  static final mulk = ValueNotifier<int?>(null);
  static final musteri = ValueNotifier<int?>(null);

  /// Asistanın portföye uyguladığı süzgeç (ekranda çarpıyla kaldırılır).
  static final asistanFiltre = ValueNotifier<AsistanFiltre?>(null);
}

/// Masaüstü iskeleti: solda lacivert-altın menü, üstte arama çubuğu, sağda seçili sayfa.
class MasaustuKabuk extends StatefulWidget {
  const MasaustuKabuk({super.key});

  /// Başka bir masaüstü sayfasına geçer.
  static void git(BuildContext context, int sayfa) => context.findAncestorStateOfType<MasaustuKabukState>()?.sec(sayfa);

  @override
  State<MasaustuKabuk> createState() => MasaustuKabukState();
}

class MasaustuKabukState extends State<MasaustuKabuk> {
  int _sayfa = MS.bugun;
  int _tarayicidanOnce = MS.bugun;
  final _acilan = <int>{MS.bugun};

  /// Sayfanın istediği ofis yetkisi; menüde görünmeyen sayfa başka yoldan da (asistan, arama) açılmaz.
  static const _sayfaYetkisi = {MS.gelir: 'gelir', MS.belgeler: 'belgeler', MS.yedekleme: 'yedek'};

  /// Aracın istediği ofis yetkisi.
  static const _aracYetkisi = {
    'gelir': 'gelir',
    'excel': 'disa_aktar',
    'yedek': 'yedek',
    'kira': 'kira',
    'toplu_mesaj': 'toplu_mesaj',
    'sozlesme': 'sozlesme',
    'degerleme': 'degerleme',
  };

  bool _izinli(String? y) {
    if (y == null || _motor.yetkili(y)) return true;
    snack(context, L.t('ag.yetki_yok'));
    return false;
  }

  bool _aracKapisi(String id) {
    if (!_izinli(_aracYetkisi[id])) return true;
    if (id != 'yedek') return false;
    Navigator.of(context).popUntil((r) => r.isFirst);
    sec(MS.yedekleme);
    return true;
  }

  void sec(int i) {
    if (_izinli(_sayfaYetkisi[i])) _sec(i);
  }

  void _sec(int i) => setState(() {
    if (i == MS.tarayici && _sayfa != MS.tarayici) _tarayicidanOnce = _sayfa;
    _sayfa = i;
    _acilan.add(i);
  });

  void _tarayiciyiKapat() {
    Tarayici.ornek.kapat();
    setState(() {
      _acilan.remove(MS.tarayici);
      _sayfa = _tarayicidanOnce;
    });
  }

  /// Açık sayfadaki ilanı yeni mülk formuna doldurur; doldurulan alan sayısı (sayfa yoksa null).
  Future<int?> _ilaniEkle() async {
    final t = Tarayici.ornek;
    if (t.aliniyor.isNotEmpty) return null;
    t.aliniyorYaz(L.t('ilan.aliniyor'));
    try {
      final veri = await t.ilanVerisi();
      if (veri == null) return null;
      final a = ilanAktarimi(veri);
      if (!mounted) return null;
      if (a == null) {
        snack(context, L.t('asistan.ilan_bulunamadi'));
        return 0;
      }
      await ilanMedyasiniIndir(a, ilerleme: (i) => t.aliniyorYaz(L.t('ilan.resim_aliniyor', {'i': i, 'n': a.medyaSayisi})));
      if (!mounted) {
        await FotoDeposu.silHepsini([...a.fotoAdlari, ...a.videoAdlari]);
        return null;
      }
      _ilanFormuAc(a);
      return a.dolu;
    } finally {
      t.aliniyorYaz('');
    }
  }

  /// Asistana yapıştırılan linkteki ilanı okur, dolu formu açar.
  Future<String?> _linktenEkle(Uri link) async {
    final a = await webdenEkle(context, link: link);
    if (a == null) return null;
    if (!mounted) {
      await FotoDeposu.silHepsini([...a.fotoAdlari, ...a.videoAdlari]);
      return null;
    }
    _ilanFormuAc(a);
    return a.ozet;
  }

  void _ilanFormuAc(IlanAktarimi a) {
    final tur = medyaTurleri.keys.first;
    a.mulk.fotolar.addAll([for (final x in a.fotoAdlari) MedyaKaydi(x, tur)]);
    a.mulk.videolar.addAll([for (final x in a.videoAdlari) MedyaKaydi(x, tur)]);
    snack(context, a.ozet);
    unawaited(masaustuAc(context, MulkFormScreen(mulk: a.mulk, sayfadan: true, satici: a.satici, yasBos: !a.yasVar)));
  }

  static const _ekranNo = {
    'bugun': MS.bugun,
    'portfoy': MS.portfoy,
    'musteriler': MS.musteriler,
    'ajanda': MS.ajanda,
    'harita': MS.harita,
    'mesajlar': MS.mesajlar,
    'piyasa': MS.piyasa,
    'gelir': MS.gelir,
    'belgeler': MS.belgeler,
    'araclar': MS.araclar,
    'profil': MS.profil,
  };

  AsistanBaglam _asistanBaglami() => AsistanBaglam(
    durum: () => context.read<AppState>(),
    ekranAc: (e) => sec(_ekranNo[e] ?? MS.bugun),
    mulkFiltrele: (f) {
      MasaustuSecim.asistanFiltre.value = f.bos ? null : f;
      sec(MS.portfoy);
    },
    mulkSec: (id) {
      MasaustuSecim.mulk.value = id;
      sec(MS.portfoy);
    },
    musteriSec: (id) {
      MasaustuSecim.musteri.value = id;
      sec(MS.musteriler);
    },
    aracAc: (id) {
      if (_aracYetkisi[id] case final y? when !_motor.yetkili(y)) return false;
      final a = aracBul(id);
      if (a == null) return false;
      a.ac(context, context.read<AppState>());
      return true;
    },
    internetAcik: () => context.read<AppState>().ayar['asistan_internet'] != '0',
    webAc: (u) {
      Tarayici.ornek.ac(u);
      sec(MS.tarayici);
    },
    sayfaMetni: Tarayici.ornek.metin,
    ilaniPortfoyeEkle: _ilaniEkle,
    tarayicida: () => mounted && _sayfa == MS.tarayici,
    linktenEkle: _linktenEkle,
  );

  final _motor = AgMotor.ornek;
  bool Function(Object, StackTrace)? _eskiHata;

  @override
  void initState() {
    super.initState();
    _motor.baglam = () => mounted ? context : null;
    Arac.kapi = _aracKapisi;
    TurDurumu.acik.addListener(_turDegisti);
    TurDurumu.ornek.addListener(_turDegisti);
    TurDurumu.durak.addListener(_turDegisti);
    if (_gercek.ayar['aura_tur'] != '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) TurDurumu.acik.value = true;
      });
    }
    AsistanMotor.ornek.baglam = _asistanBaglami();
    MulkFormScreen.webdenAl = webdenEkle;
    // Ofis ağında yetkisiz ya da iptal edilen kayıt işlemleri kullanıcıya kısa uyarıyla gösterilir.
    TelSunucu.ornek.kilit.addListener(_kilitle);
    TelSunucu.ornek.talep.addListener(_talepGeldi);
    _motor.mesajAc = (k) {
      acikKonusma.value = k;
      sec(MS.mesajlar);
    };
    HardwareKeyboard.instance.addHandler(_tus);
    _bosta = Timer.periodic(_kontrolAraligi, _bostaKontrol);
    _eskiHata = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (e, st) {
      if (e is YetkiYok || e is IslemIptal) {
        if (e is YetkiYok && mounted) snack(context, L.t('ag.yetki_yok'));
        return true;
      }
      return _eskiHata?.call(e, st) ?? false;
    };
  }

  /// Kabuğun üstündeki asıl ofis (turda ekranda örnek ofis olabilir).
  AppState get _gercek => Provider.of<AppState>(context, listen: false);

  /// Tur Bugün sayfasında geçer; açılınca oraya dönülür.
  void _turDegisti() {
    if (!mounted) return;
    if (TurDurumu.acik.value && _sayfa != MS.bugun) _sec(MS.bugun);
    setState(() {});
  }

  OverlayEntry? _kilit;

  /// Telefon eşleşmek isteyince telefonun bilgileriyle onay penceresi açılır.
  void _talepGeldi() {
    final t = TelSunucu.ornek.talep.value;
    if (t == null || t.bitti || !mounted) return;
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => TelEslesmePenceresi(talep: t)).then((_) async {
      if (!mounted || t.durum.value != 'eslesti') return;
      await eslesmeKutlamasi(context, ad: t.kisi.trim().isEmpty ? context.read<AppState>().adSoyad.trim() : t.kisi.trim());
      if (!mounted) return;
      // Telefon Pro, bilgisayar değilse: "bilgisayarda da Pro ister misiniz?" Pro kendiliğinden taşınmaz.
      final s = context.read<AppState>();
      eslesmeProSorusu(context,
          buCihazPro: s.isPro,
          karsiPro: t.telefonPro,
          soru: L.t('pro.tel_pro_soru'),
          evet: () => ofisPaketiMaili(context));
    });
  }

  /// Eşleşmiş telefonun bilgileri artık tutmuyorsa program kilitlenir; açık pencereler ve yarım işler kaybolmaz.
  void _kilitle() {
    final z = TelSunucu.ornek.kilit.value;
    if (z == null) return;
    _kilidiGoster(z, null);
  }

  void _kilidiGoster(DateTime z, String? metin) {
    if (_kilit != null || !mounted) return;
    _kilit = OverlayEntry(
      builder:
          (_) => TelKilitEkrani(
            zaman: z,
            metin: metin,
            onAcildi: () {
              _kilit?.remove();
              _kilit = null;
              TelSunucu.ornek.kilit.value = null;
              _sonHareket = DateTime.now();
            },
          ),
    );
    Overlay.of(context, rootOverlay: true).insert(_kilit!);
  }

  // Otomatik ekran kilidi: belirlenen süre fare ve klavye hareketi olmazsa kilitlenir.
  DateTime _sonHareket = DateTime.now();
  Timer? _bosta;

  void _hareket([Object? _]) => _sonHareket = DateTime.now();

  bool _tus(KeyEvent _) {
    _sonTus = _sonHareket = DateTime.now();
    return false;
  }

  // Eşleşmiş telefon yoksa 10 dakika kullanımdan sonra hatırlatılır: her açılışta (program açık kalırsa her gün)
  // bir kez, "Bugün tekrar gösterme" seçilmediyse.
  static const _hatirlatmaSuresi = Duration(minutes: 10);
  DateTime _sonTus = DateTime(2000);
  Duration _kullanim = Duration.zero;
  String _hatirlatmaGunu = '';

  Future<void> _telefonHatirlat(Duration gecen) async {
    final simdi = DateTime.now();
    final gun = '${simdi.year}-${simdi.month}-${simdi.day}';
    if (_hatirlatmaGunu == gun || _gercek.ayar['tel_hatirlatma_sus'] == gun || !TelSunucu.ornek.eslesmemis) return;
    // Yalnızca gerçekten kullanılan süre sayılır.
    if (simdi.difference(_sonHareket) < const Duration(minutes: 1)) _kullanim += gecen;
    if (_kullanim < _hatirlatmaSuresi) return;
    // Araya girmez: tanıtım turu, açık pencere, kilit ya da yazı yazma bitince çıkar.
    if (!mounted ||
        _kilit != null ||
        TurDurumu.acik.value ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        simdi.difference(_sonTus) < const Duration(seconds: 15)) {
      return;
    }
    _hatirlatmaGunu = gun;
    _kullanim = Duration.zero;
    final s = _gercek;
    final sus = await EslesmePenceresi.ac(context, hatirlatma: true, onProfil: () => sec(MS.profil));
    if (sus) await s.setAyar('tel_hatirlatma_sus', gun);
  }

  static const _kontrolAraligi = Duration(seconds: 20);

  void _bostaKontrol(Timer _) {
    unawaited(_telefonHatirlat(_kontrolAraligi));
    final dk = _motor.otoKilitDk;
    if (dk <= 0 || _kilit != null) return;
    if (DateTime.now().difference(_sonHareket) >= Duration(minutes: dk)) {
      _kilidiGoster(DateTime.now(), L.t('ofis.oto_kilit_metin', {'dk': dk}));
    }
  }

  @override
  void dispose() {
    TelSunucu.ornek.kilit.removeListener(_kilitle);
    TelSunucu.ornek.talep.removeListener(_talepGeldi);
    HardwareKeyboard.instance.removeHandler(_tus);
    _bosta?.cancel();
    _motor.mesajAc = null;
    Arac.kapi = null;
    TurDurumu.acik.removeListener(_turDegisti);
    TurDurumu.ornek.removeListener(_turDegisti);
    TurDurumu.durak.removeListener(_turDegisti);
    TurDurumu.kapat();
    AsistanMotor.ornek.baglam = null;
    _kilit?.remove();
    PlatformDispatcher.instance.onError = _eskiHata;
    _motor.baglam = null;
    super.dispose();
  }

  void _zarfAc() {
    final z = _motor.zarf.value;
    _motor.zarf.value = null;
    if (z != null) acikKonusma.value = z.konusma(_motor.ben);
    sec(MS.mesajlar);
  }

  Widget _olustur(int i) => switch (i) {
    MS.bugun => const MBugun(),
    MS.portfoy => const MPortfoy(),
    MS.musteriler => const MMusteriler(),
    MS.ajanda => const MAjanda(),
    MS.harita => const MHarita(),
    MS.piyasa => const MPiyasa(),
    MS.gelir => const MGelir(),
    MS.belgeler => const MBelgeler(),
    MS.araclar => const MAraclar(),
    MS.mesajlar => const MMesajlar(),
    MS.yedekleme => const MYedekleme(),
    MS.tarayici => TarayiciSayfasi(onKapat: _tarayiciyiKapat, ilaniEkle: _ilaniEkle),
    _ => const MProfil(),
  };

  void _ara() => masaustuAc(context, const AramaScreen());

  /// Geniş ekran (1800+): akış kartların yanında durur. Daha darsa kartları sıkıştırmamak için
  /// yanda ince şerit kalır, akış açıkken kartların üstüne kayan pencere olarak gelir.
  bool get _akisGenis => MediaQuery.sizeOf(context).width >= 1800;

  bool _akisAcik(BuildContext context) {
    // İlk açılışta herkes görsün diye açık başlar; kapatınca tercih hatırlanır.
    return context.watch<AppState>().ayar['akis_acik'] != '0';
  }

  Widget _yayinAkisi(BuildContext context, {required bool panel}) {
    final s = context.read<AppState>();
    final acik = _akisAcik(context);
    final Widget p = YayinAkisiPaneli(
      acik: panel && acik,
      ustteAcik: !panel && acik,
      onAcKapa: () => s.setAyar('akis_acik', acik ? '0' : '1'),
      onHaber: (u) {
        Tarayici.ornek.ac(u);
        sec(MS.tarayici);
      },
    );
    return panel ? TurHedef('akis', child: p) : p;
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Tur sırasında, gerçek kayıt yoksa ekranda örnek ofis görünür.
        ChangeNotifierProvider<AppState>.value(value: TurDurumu.ornek.value ?? context.watch<AppState>()),
        ChangeNotifierProvider<AgMotor>.value(value: _motor),
        ChangeNotifierProvider<TelSunucu>.value(value: TelSunucu.ornek),
      ],
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _hareket,
        onPointerHover: _hareket,
        onPointerSignal: _hareket,
        child: _govde(context),
      ),
    );
  }

  Widget _govde(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _ara,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            () => masaustuAc(context, const MulkFormScreen()),
        const SingleActivator(LogicalKeyboardKey.keyJ, control: true):
            () => AsistanKatmani.panelAcik.value = !AsistanKatmani.panelAcik.value,
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: Scaffold(
          backgroundColor: MR.zemin,
          body: DefaultTextStyle.merge(
            style: const TextStyle(color: MR.yazi),
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.4, -1.2),
                  radius: 1.3,
                  colors: [Color(0xFF13305E), MR.zemin],
                  stops: [0, 0.6],
                ),
              ),
              child: Row(
                children: [
                  _Menu(index: _sayfa, onSec: sec),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                      child: Column(
                        children: [
                          _UstBar(onAra: _ara),
                          const OfisSatiri(),
                          const CevrimdisiSeridi(),
                          const SizedBox(height: 14),
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Positioned.fill(
                                  child: IndexedStack(
                                    index: _sayfa,
                                    children: [
                                      for (var i = 0; i < MS.sayi; i++)
                                        KeyedSubtree(
                                          key: ValueKey('${L.kod}-ms$i'),
                                          child: _acilan.contains(i) ? _olustur(i) : const SizedBox.shrink(),
                                        ),
                                    ],
                                  ),
                                ),
                                // Gelen dosya/atama zarfı: sağ altta küçük; başka yere tıklanınca kaybolur.
                                ValueListenableBuilder<AgMesaj?>(
                                  valueListenable: _motor.zarf,
                                  builder: (context, z, _) {
                                    if (z == null || _sayfa == MS.mesajlar) return const SizedBox.shrink();
                                    return Stack(
                                      children: [
                                        Positioned.fill(
                                          child: Listener(
                                            behavior: HitTestBehavior.translucent,
                                            onPointerDown: (_) => _motor.zarf.value = null,
                                          ),
                                        ),
                                        Positioned(right: 8, bottom: 8, child: Zarf(mesaj: z, onAc: _zarfAc)),
                                      ],
                                    );
                                  },
                                ),
                                const Positioned(left: 0, bottom: 0, child: TelBildirimi()),
                                const Positioned(left: 0, bottom: 0, child: TelYanlisUyarisi()),
                                if (_sayfa == MS.bugun &&
                                    !_akisGenis &&
                                    _akisAcik(context) &&
                                    (!TurDurumu.acik.value || TurDurumu.durak.value == 'piyasa'))
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 40)],
                                      ),
                                      child: _yayinAkisi(context, panel: true),
                                    ),
                                  ),
                              ],
                            ),
                                ),
                                // Bugün ekranında sağda yayın akışı (dar ekranda ince şerit).
                                if (_sayfa == MS.bugun) ...[
                                  const SizedBox(width: 14),
                                  _yayinAkisi(context, panel: _akisGenis),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
              ),
            ),
            // Yardım asistanı: tanıtım, köşedeki asistan ve sohbet paneli.
            const Positioned.fill(child: AsistanKatmani()),
            if (TurDurumu.acik.value)
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: AuraTuru(s: _gercek, onBitti: () => TurDurumu.acik.value = false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UstBar extends StatelessWidget {
  const _UstBar({required this.onAra});
  final VoidCallback onAra;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final simdi = DateTime.now();
    final bekleyen = [
      for (final h in s.hatirlaticilar)
        if (!h.yapildi && h.zaman.isBefore(simdi.add(const Duration(days: 1)))) h,
    ]..sort((a, b) => a.zaman.compareTo(b.zaman));
    final kutu = BoxDecoration(
      color: Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x1FFFFFFF)),
    );
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onAra,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: kutu,
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, color: MR.soluk, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        L.t('masaustu.ara_ipucu'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: MR.soluk, fontSize: 14),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0x33FFFFFF)),
                      ),
                      child: const Text('Ctrl+K', style: TextStyle(color: MR.soluk, fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          PopupMenuButton<Hatirlatici>(
            tooltip: L.t('masaustu.hatirlaticilar'),
            offset: const Offset(0, 54),
            onSelected: (h) => s.toggleHatirlatici(h),
            itemBuilder:
                (_) =>
                    bekleyen.isEmpty
                        ? [PopupMenuItem<Hatirlatici>(enabled: false, child: Text(L.t('masaustu.hatirlatici_yok')))]
                        : [
                          for (final h in bekleyen.take(12))
                            PopupMenuItem(
                              value: h,
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.check_circle_outline_rounded),
                                title: Text(h.metin, maxLines: 2, overflow: TextOverflow.ellipsis),
                                subtitle: Text(fmtDateTime(h.zaman)),
                              ),
                            ),
                        ],
            child: Container(
              width: 48,
              height: 48,
              decoration: kutu,
              child: Badge(
                isLabelVisible: bekleyen.isNotEmpty,
                label: Text('${bekleyen.length}'),
                backgroundColor: MR.kirmizi,
                child: const Icon(Icons.notifications_none_rounded, color: Colors.white, size: 21),
              ),
            ),
          ),
          const SizedBox(width: 12),
          PopupMenuButton<String>(
            tooltip: L.t('masaustu.yeni'),
            offset: const Offset(0, 54),
            onSelected: (id) => aracBul(id)?.ac(context, s),
            itemBuilder:
                (_) => [
                  for (final id in hizliIslemler)
                    if (aracBul(id) case final a?)
                      PopupMenuItem(
                        value: id,
                        child: Row(
                          children: [Icon(a.ikon, color: a.renk, size: 20), const SizedBox(width: 10), Text(a.ad)],
                        ),
                      ),
                ],
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: MR.altinGradyan,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [BoxShadow(color: Color(0x4DE9B94E), blurRadius: 18, offset: Offset(0, 6))],
              ),
              child: Text(
                '+ ${L.t('masaustu.yeni')}',
                style: const TextStyle(color: MR.lacivert, fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const _BaglantiDurumu(),
        ],
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.index, required this.onSec});
  final int index;
  final ValueChanged<int> onSec;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final bugun = DateTime.now();
    Widget baslik(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
      child: Text(
        L.buyuk(t),
        style: const TextStyle(fontSize: 11, letterSpacing: 1.6, color: MR.etiket, fontWeight: FontWeight.w700),
      ),
    );
    Widget oge(int i, String ad, IconData ikon, Color renk, {int? sayi, bool rozet = false, bool kirmizi = false}) =>
        _Oge(
          ad: ad,
          ikon: ikon,
          renk: renk,
          secili: index == i,
          sayi: sayi,
          rozet: rozet,
          kirmizi: kirmizi,
          onTap: () => onSec(i),
        );
    final bugunRandevu = s.randevular.where((r) => Randevu.ayniGun(r.baslangic, bugun) && !r.yapildi).length;
    final m = context.watch<AgMotor>();
    return Container(
      width: 248,
      padding: const EdgeInsets.fromLTRB(16, 26, 16, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF20B1F3A), Color(0xF206111F)],
        ),
        border: Border(right: BorderSide(color: Color(0x26E9B94E))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(10, 0, 10, 14), child: _Logo()),
          TurHedef('profil', child: _ProfilKarti(onTap: () => onSec(MS.profil))),
          // Kısa pencerede menü kayar; alttaki keşfet ve karekod kartı sabit kalır.
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  baslik(L.t('masaustu.calisma_alani')),
                  oge(MS.bugun, L.t('main.bugun'), Icons.wb_sunny_outlined, const Color(0xFFF2A516)),
                  oge(
                    MS.portfoy,
                    L.t('main.portfoy'),
                    Icons.home_work_outlined,
                    const Color(0xFF0FA38A),
                    sayi: s.mulkler.where((m) => !m.kapandi).length,
                  ),
                  TurHedef(
                    'musteriler',
                    child: oge(
                      MS.musteriler,
                      L.t('main.musteriler'),
                      Icons.groups_outlined,
                      MR.mor,
                      sayi: s.musteriler.length,
                    ),
                  ),
                  oge(
                    MS.ajanda,
                    L.t('main.ajanda'),
                    Icons.calendar_month_outlined,
                    MR.mavi,
                    sayi: bugunRandevu == 0 ? null : bugunRandevu,
                    rozet: true,
                  ),
                  oge(MS.harita, L.t('masaustu.harita'), Icons.place_outlined, const Color(0xFFFB923C)),
                  if (m.ofis)
                    oge(
                      MS.mesajlar,
                      L.t('ag.mesajlar'),
                      Icons.forum_outlined,
                      const Color(0xFF4ADE80),
                      sayi: m.okunmamis == 0 ? null : m.okunmamis,
                      rozet: true,
                      kirmizi: true,
                    ),
                  baslik(L.t('masaustu.analiz')),
                  oge(MS.piyasa, L.t('piyasa.sekme'), Icons.show_chart_rounded, MR.yesil),
                  if (m.yetkili('gelir'))
                    oge(MS.gelir, L.t('masaustu.gelir_tahsilat'), Icons.bar_chart_rounded, const Color(0xFFFACC15)),
                  if (m.yetkili('belgeler'))
                    oge(MS.belgeler, L.t('masaustu.belgeler'), Icons.description_outlined, const Color(0xFFF472B6)),
                  oge(MS.araclar, L.t('main.araclar'), Icons.settings_suggest_outlined, const Color(0xFF22D3EE)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const _KesifOzeti(),
          const TelKarekodKarti(),
          if (kSurumNo.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('v$kSurumNo', textAlign: TextAlign.center, style: TextStyle(color: MR.soluk, fontSize: 11)),
            ),
        ],
      ),
    );
  }
}

/// Menünün altındaki "Compass Pro'yu keşfet" ilerlemesi; tıklanınca görev listesi açılır.
class _KesifOzeti extends StatelessWidget {
  const _KesifOzeti();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final kalan = [
      for (final id in kesifGorevleri)
        if (!kesifYapildi(s, id)) id,
    ];
    if (kalan.isEmpty) return const SizedBox.shrink();
    final biten = kesifGorevleri.length - kalan.length;
    final siradaki = aracBul(kalan.first)?.ad ?? '';
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap:
          () => pencereAc(
            context,
            const SingleChildScrollView(padding: EdgeInsets.all(12), child: _KesifListesi()),
            genislik: 520,
          ),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: SolukYazi(L.t('kesif.baslik'), renk: const Color(0xFFB9C6DD))),
                Text(
                  '$biten/${kesifGorevleri.length}',
                  style: const TextStyle(color: MR.altin, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: biten / kesifGorevleri.length,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.1),
                color: MR.altin,
              ),
            ),
            const SizedBox(height: 8),
            SolukYazi(L.t('masaustu.siradaki', {'ad': siradaki}), renk: const Color(0xFFB9C6DD), boyut: 11.5),
          ],
        ),
      ),
    );
  }
}

class _KesifListesi extends StatelessWidget {
  const _KesifListesi();
  @override
  Widget build(BuildContext context) => const KesifKarti();
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    Widget altin(Widget w) => ShaderMask(
      shaderCallback:
          (r) => const LinearGradient(
            colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A)],
          ).createShader(r),
      blendMode: BlendMode.srcIn,
      child: w,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        altin(
          const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'COMPASS PRO',
              style: TextStyle(fontFamily: Yazi.serif, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 1.5),
            ),
          ),
        ),
        altin(const Text('by Raina Kara', style: TextStyle(fontFamily: 'GreatVibes', fontSize: 21, height: 1))),
      ],
    );
  }
}

class _Oge extends StatelessWidget {
  const _Oge({
    required this.ad,
    required this.ikon,
    required this.renk,
    required this.secili,
    required this.onTap,
    this.sayi,
    this.rozet = false,
    this.kirmizi = false,
  });
  final bool kirmizi;
  final String ad;
  final IconData ikon;
  final Color renk;
  final bool secili;
  final VoidCallback onTap;
  final int? sayi;
  final bool rozet;

  @override
  Widget build(BuildContext context) {
    final yazi = secili ? MR.lacivert : MR.ikincil;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: secili ? MR.altinGradyan : null,
              boxShadow:
                  secili ? const [BoxShadow(color: Color(0x4DE9B94E), blurRadius: 18, offset: Offset(0, 6))] : null,
            ),
            child: Row(
              children: [
                Icon(ikon, size: 19, color: secili ? MR.lacivert : renk),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    ad,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: yazi, fontWeight: secili ? FontWeight.w800 : FontWeight.w600),
                  ),
                ),
                if (sayi != null)
                  rozet
                      ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(
                          color:
                              kirmizi
                                  ? MR.kirmizi
                                  : (secili ? MR.lacivert.withValues(alpha: 0.15) : const Color(0x3360A5FA)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$sayi',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: kirmizi ? Colors.white : (secili ? MR.lacivert : const Color(0xFFBFDBFE)),
                          ),
                        ),
                      )
                      : Text('$sayi', style: TextStyle(fontSize: 12, color: yazi)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Menünün başında kullanıcı kartı: fotoğraf, ad ve rol ya da ofis adı; tıklayınca Profil.
class _ProfilKarti extends StatelessWidget {
  const _ProfilKarti({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = context.watch<AgMotor>();
    final alt = [
      if (m.ofis) L.t('ag.rol_${m.rol}'),
      if (s.ofis.trim().isNotEmpty) s.ofis.trim() else if (m.ofis && m.ofisAd.isNotEmpty) m.ofisAd,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x26E9B94E), Color(0x0AE9B94E)],
              ),
              border: Border.all(color: const Color(0x59E9B94E)),
            ),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: MR.altinGradyan,
                  boxShadow: [BoxShadow(color: Color(0x40E9B94E), blurRadius: 16)],
                ),
                child: ProfilResmi(ad: s.ayar['profil_foto'] ?? '', boyut: 78, pro: s.isPro),
              ),
              const SizedBox(height: 10),
              Text(
                s.adSoyad.isEmpty ? L.t('ana_kart.profil') : s.adSoyad,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: Yazi.serif, color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
              ),
              if (alt.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  alt,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: MR.altinAcik, fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Sağ üstte bağlantı durumu. Ofis ağında ofisin durumu; tek başına çalışırken internet.
class _BaglantiDurumu extends StatefulWidget {
  const _BaglantiDurumu();
  @override
  State<_BaglantiDurumu> createState() => _BaglantiDurumuState();
}

class _BaglantiDurumuState extends State<_BaglantiDurumu> {
  bool? _internet;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _kontrol();
    _t = Timer.periodic(const Duration(minutes: 1), (_) => _kontrol());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  /// Kurların çekildiği sunucunun adı çözülebiliyorsa internet var sayılır.
  Future<void> _kontrol() async {
    bool var_;
    try {
      final r = await InternetAddress.lookup('www.tcmb.gov.tr').timeout(const Duration(seconds: 4));
      var_ = r.isNotEmpty;
    } catch (_) {
      var_ = false;
    }
    if (mounted && var_ != _internet) setState(() => _internet = var_);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final (bool acik, String metin) = m.ana
        ? (m.hata.isEmpty, L.t('ofis.durum_ana', {'n': m.kisiler.where((k) => k.cevrimici).length}))
        : m.bagliMod
            ? (m.bagli, m.bagli ? L.t('ofis.durum_bagli') : L.t('ag.cevrimdisi'))
            : (_internet ?? true, (_internet ?? true) ? L.t('ag.cevrimici') : L.t('ag.cevrimdisi'));
    final renk = acik ? MR.yesil : const Color(0xFFF59E0B);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: renk.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: renk.withValues(alpha: 0.45)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: renk,
            boxShadow: [BoxShadow(color: renk, blurRadius: 8)],
          ),
        ),
        const SizedBox(width: 9),
        Text(
          metin,
          style: TextStyle(color: Color.lerp(renk, Colors.white, 0.45), fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ]),
    );
  }
}
