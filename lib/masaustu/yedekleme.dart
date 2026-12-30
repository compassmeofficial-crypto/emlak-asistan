import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../screens/paywall.dart';
import '../screens/profile_screen.dart';
import '../widgets.dart';
import '../yedek.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ui.dart' show boyutMetni;
import 'drive/drive.dart';
import 'kabuk.dart';
import 'ortak.dart';
import 'tam_yedek.dart';
import 'tel/tel_sunucu.dart';

String _zaman(DateTime t) =>
    DateFormat(t.year == DateTime.now().year ? 'd MMMM HH:mm' : 'd MMMM y HH:mm', L.intlYerel).format(t);

/// Listedeki yedek: bilgisayarda, Drive'da ya da ikisinde birden.
class _Kayit {
  _Kayit(this.bilgi, {this.yerel, this.drive});
  final OfisYedegi bilgi;
  final File? yerel;
  DriveYedegi? drive;
}

String driveHataMetni(String kod) => switch (kod) {
  'ag' => L.t('drive.hata_ag'),
  'izin' => L.t('drive.hata_izin'),
  'dolu' => L.t('drive.hata_dolu'),
  'kapsam' => L.t('drive.hata_kapsam'),
  _ => L.t('drive.hata_diger'),
};

/// Ofisin yedekleri: durum, şimdi yedekle, bilgisayara indir, günlük yedek ve geri yükleme.
class MYedekleme extends StatefulWidget {
  const MYedekleme({super.key});
  @override
  State<MYedekleme> createState() => _MYedeklemeState();
}

class _MYedeklemeState extends State<MYedekleme> {
  List<OfisYedegi>? _liste;
  List<DriveYedegi> _drivedaki = [];
  String? _okunan, _driveOkunan;
  final _drive = Drive.ornek;

  @override
  void initState() {
    super.initState();
    _drive.addListener(_driveDegisti);
    if (_drive.hazir) _drive.yukle().then((_) => _driveDegisti());
  }

  @override
  void dispose() {
    _drive.removeListener(_driveDegisti);
    super.dispose();
  }

  /// Hesap değişince ya da yeni yedek gidince Drive listesi yenilenir.
  void _driveDegisti() {
    if (!mounted) return;
    setState(() {});
    final durum = _drive.bagli ? '${_drive.eposta}|${_drive.sonGonderim}' : null;
    if (_drive.mesgul || _drive.baglaniyor || durum == _driveOkunan) return;
    _driveOkunan = durum;
    if (durum == null) {
      setState(() => _drivedaki = []);
    } else {
      _driveOku();
    }
  }

  Future<void> _driveOku() async {
    try {
      final l = await _drive.liste();
      if (mounted) setState(() => _drivedaki = l);
    } on DriveHata catch (_) {} // nedeni günlükte; bilgisayardaki yedekler yine listelenir
  }

  List<_Kayit>? get _kayitlar {
    final l = _liste;
    if (l == null) return null;
    final k = {for (final y in l) p.basename(y.dosya.path): _Kayit(y, yerel: y.dosya)};
    for (final d in _drivedaki) {
      final v = k[d.ad];
      if (v != null && v.bilgi.boyut == d.bilgi.boyut) {
        v.drive = d;
      } else {
        k['${d.ofisId}/${d.ad}'] = _Kayit(d.bilgi, drive: d);
      }
    }
    return k.values.toList()..sort((a, b) => b.bilgi.tarih.compareTo(a.bilgi.tarih));
  }

  /// Yeni hesap bağlanana kadar eskisi geçerli kalır.
  Future<void> _driveBagla() async {
    try {
      await _drive.bagla();
    } on DriveHata catch (e) {
      if (mounted && e.kod != 'iptal') snack(context, driveHataMetni(e.kod));
    }
  }

  Future<void> _driveGonder() async {
    final s = context.read<AppState>();
    final kapat = _bekletme(L.t('yedekleme.suruyor'));
    OfisYedegi? y;
    String mesaj = '';
    try {
      y = await AgMotor.ornek.yedekle();
    } catch (e) {
      mesaj = _hata(e);
    }
    kapat();
    if (y != null) {
      try {
        await _drive.gonder(s, y);
        mesaj = L.t('drive.gonderildi');
      } on DriveHata catch (e) {
        mesaj = driveHataMetni(e.kod);
      }
    }
    if (mounted) snack(context, mesaj);
  }

  Future<void> _driveKes() async {
    final tamam = await showDialog<bool>(
      context: context,
      builder:
          (c) => AlertDialog(
            title: Text(L.t('drive.kes')),
            content: SizedBox(width: 420, child: Text(L.t('drive.kes_onay'))),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(L.t('profile.vazgec'))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L.t('drive.kes'))),
            ],
          ),
    );
    if (tamam == true) await _drive.kes();
  }

  /// Listedeki yedeği yükler; yalnızca Drive'daysa önce indirir.
  Future<void> _kayittanYukle(_Kayit k) async {
    if (k.yerel != null) return _geriYukle(k.yerel!);
    final gecici = await (await getTemporaryDirectory()).createTemp('drive_');
    if (!mounted) return;
    final kapat = _bekletme(L.t('drive.indiriliyor'), ilerleme: true);
    File? f;
    try {
      f = await _drive.indir(k.drive!, gecici);
    } on DriveHata catch (e) {
      if (mounted) snack(context, driveHataMetni(e.kod));
    }
    kapat();
    try {
      if (f != null && mounted) await _geriYukle(f);
    } finally {
      try {
        await gecici.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _oku() async {
    final l = await AgMotor.ornek.yedekler();
    if (mounted) setState(() => _liste = l);
  }

  String _hata(Object e) =>
      e is TamYedekHata
          ? switch (e.kod) {
            'degil' => L.t('yedek.bu_dosya_bir_compass_pro'),
            'yeni' => L.t('yedek.bu_yedek_uygulamanin_daha_yeni'),
            'bagli' => L.t('yedekleme.bagli'),
            _ => L.t('yedekleme.bozuk'),
          }
          : '${L.t('ag.yedek_alinamadi')}: ${AgMotor.diskDoluMu(e) ? L.t('ag.yedek_disk') : L.t('ag.yedek_diger')}';

  /// Uzun iş boyunca kapatılamayan pencere; dönen işlev kapatır.
  VoidCallback _bekletme(String metin, {bool ilerleme = false}) {
    final gezgin = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => PopScope(
            canPop: false,
            child: AlertDialog(
              content: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
                  const SizedBox(width: 18),
                  Flexible(
                    child:
                        ilerleme
                            ? ListenableBuilder(
                              listenable: _drive,
                              builder: (_, _) => Text('$metin %${((_drive.ilerleme ?? 0) * 100).round()}'),
                            )
                            : Text(metin),
                  ),
                ],
              ),
            ),
          ),
    );
    return () => gezgin.pop();
  }

  Future<void> _simdi() async {
    final kapat = _bekletme(L.t('yedekleme.suruyor'));
    String mesaj;
    try {
      await AgMotor.ornek.yedekle();
      mesaj = L.t('ag.yedek_alindi');
    } catch (e) {
      mesaj = _hata(e);
    }
    kapat();
    await _oku();
    if (mounted) snack(context, mesaj);
  }

  Future<void> _indir() async {
    final d = await FilePicker.platform.getDirectoryPath();
    if (d == null || !mounted) return;
    final kapat = _bekletme(L.t('yedekleme.suruyor'));
    String mesaj;
    try {
      final y = await TamYedek.olustur(context.read<AppState>(), AgMotor.ornek, Directory(d));
      mesaj = L.t('yedekleme.kaydedildi', {'ad': p.basename(y.dosya.path)});
    } catch (e) {
      mesaj = _hata(e);
    }
    kapat();
    if (mounted) snack(context, mesaj);
  }

  Future<void> _baskaDosya() async {
    final sec = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [TamYedek.uzanti, 'compass', 'zip'],
    );
    final yol = sec?.files.single.path;
    if (yol == null || !mounted) return;
    final f = File(yol);
    // Telefondan alınan yedek ofisi değiştirmez, kayıtlarını ekler.
    if (yol.toLowerCase().endsWith('.${TamYedek.uzanti}') || await TamYedek.bilgi(f) != null) return _geriYukle(f);
    return _telefonYedegi(f);
  }

  Future<void> _geriYukle(File f) async {
    var kapat = _bekletme(L.t('profile.yedek_aciliyor'));
    AcikYedek y;
    try {
      y = await TamYedek.ac(f);
    } catch (e) {
      kapat();
      if (mounted) snack(context, _hata(e is TamYedekHata ? e : const TamYedekHata('bozuk')));
      return;
    }
    kapat();
    try {
      if (!mounted) return;
      final s = context.read<AppState>();
      final kim = await showDialog<String>(context: context, builder: (_) => GeriYukleOnayi(yedek: y, s: s));
      if (kim == null || !mounted) return;
      kapat = _bekletme(L.t('profile.geri_yukleniyor'));
      String mesaj;
      try {
        // Telefon bu sırada kayıt yazmasın; yeni kimlikle yeniden başlar.
        await TelSunucu.ornek.durdur();
        try {
          await AgMotor.ornek.geriYukle(y, simdikiParola: kim == 'simdiki');
        } finally {
          await TelSunucu.ornek.baslat(s);
        }
        MasaustuSecim.mulk.value = null;
        MasaustuSecim.musteri.value = null;
        MasaustuSecim.asistanFiltre.value = null;
        mesaj = L.t('yedekleme.yuklendi', {'t': _zaman(y.bilgi.tarih)});
      } catch (e) {
        mesaj = L.t('yedekleme.yuklenemedi');
      }
      kapat();
      await _oku();
      if (mounted) snack(context, mesaj);
    } finally {
      await y.temizle();
    }
  }

  Future<void> _telefonYedegi(File f) async {
    final s = context.read<AppState>();
    var kapat = _bekletme(L.t('profile.yedek_aciliyor'));
    YedekOnizleme o;
    try {
      o = await Yedek.ac(f);
    } catch (e) {
      kapat();
      if (mounted) {
        snack(context, e is FormatException ? e.message : L.t('profile.yedek_acilamadi', {'hata': e}));
      }
      return;
    }
    kapat();
    try {
      if (!mounted) return;
      final sinir = yedekSinirMesaji(
        pro: s.isPro,
        mevcutAktifMulk: s.mulkler.where((m) => !m.kapandi).length,
        mevcutMusteri: s.musteriler.length,
        yedekAktifMulk: o.aktifMulk,
        yedekMusteri: o.musteri,
        mulkSiniri: AppState.freeMulkLimit,
        musteriSiniri: AppState.freeMusteriLimit,
      );
      if (sinir != null) return await showPaywall(context, reason: sinir);
      final tamam = await showDialog<bool>(
        context: context,
        builder:
            (c) => AlertDialog(
              title: Text(L.t('profile.yedekten_geri_yuklensin_mi')),
              content: SizedBox(
                width: 460,
                child: Text(L.t('profile.geri_yukleme_onay', {'m': o.mulk, 'c': o.musteri})),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c), child: Text(L.t('profile.vazgec'))),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L.t('profile.geri_yukle'))),
              ],
            ),
      );
      if (tamam != true || !mounted) return;
      kapat = _bekletme(L.t('profile.geri_yukleniyor'));
      String mesaj;
      try {
        final r = await Yedek.geriYukle(s, o);
        mesaj = L.t('profile.geri_yuklendi', {'m': r.mulk, 'c': r.musteri, 'f': r.foto, 'v': r.video});
        if (r.eksik > 0) mesaj += L.t('profile.dosya_bulunamadi', {'n': r.eksik});
      } catch (e) {
        mesaj = L.t('profile.geri_yuklenemedi', {'hata': e});
      }
      kapat();
      if (mounted) snack(context, mesaj);
    } finally {
      await o.temizle();
    }
  }

  void _tumu(List<_Kayit> l) {
    pencereAc<_Kayit>(
      context,
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(L.t('profile.yedekten_geri_yukle'), style: _baslikYazi),
            const SizedBox(height: 10),
            Flexible(
              child: Builder(
                builder:
                    (c) => ListView(
                      shrinkWrap: true,
                      children: [for (final k in l) _YedekSatiri(k, onTap: () => Navigator.pop(c, k))],
                    ),
              ),
            ),
          ],
        ),
      ),
      genislik: 640,
    ).then((k) {
      if (k != null && mounted) _kayittanYukle(k);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = context.watch<AgMotor>();
    final baslik = Row(
      children: [
        Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: CizgiDugme('', ikon: Icons.arrow_back_rounded, onTap: () => MasaustuKabuk.git(context, MS.profil)),
        ),
        const SizedBox(width: 14),
        Expanded(child: SayfaBasligi(L.t('yedekleme.baslik'), alt: L.t('yedekleme.alt'))),
      ],
    );
    if (m.bagliMod) {
      return ListView(
        children: [
          baslik,
          const SizedBox(height: 14),
          _Kart(
            ikon: Icons.dns_outlined,
            baslik: L.t('yedekleme.bagli'),
            alt: L.t('yedekleme.bagli_alt'),
            altta: CizgiDugme(
              L.t('yedekleme.kopya'),
              onTap: () => masaustuAc(context, const ProfileScreen(yedegeGit: true)),
            ),
          ),
        ],
      );
    }
    // Otomatik yedek arkada alınınca liste kendiliğinden yenilensin.
    final surum = '${s.ayar['oto_yedek_son']}|${s.ayar['oto_yedek_klasor']}';
    if (_okunan != surum) {
      _okunan = surum;
      _oku();
    }
    final l = _kayitlar;
    final kapali = m.yedekte || _drive.mesgul;
    final sol = Column(
      children: [
        _Kart(
          ikon: Icons.install_desktop_rounded,
          baslik: L.t('yedekleme.indir'),
          alt: L.t('yedekleme.indir_alt'),
          altta: CizgiDugme(L.t('yedekleme.yer_sec'), onTap: kapali ? null : _indir),
        ),
        const SizedBox(height: 14),
        if (_drive.hazir) ...[
          _DriveKarti(
            d: _drive,
            onBagla: _driveBagla,
            onDegistir: _driveBagla,
            onGonder: m.yedekte ? null : _driveGonder,
            onKes: _driveKes,
          ),
          const SizedBox(height: 14),
        ],
        _GunlukYedek(s: s, m: m),
      ],
    );
    final sag = Panel(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(L.t('profile.yedekten_geri_yukle'), style: _baslikYazi)),
              _Baglanti(L.t('yedekleme.baska'), kapali ? null : _baskaDosya),
            ],
          ),
          const SizedBox(height: 6),
          if (l == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (l.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Bosluk(L.t('masaustu.yedek_yok')))
          else ...[
            for (final k in l.take(5)) _YedekSatiri(k, onTap: kapali ? null : () => _kayittanYukle(k)),
            if (l.length > 5)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _Baglanti('${L.t('yedekleme.tumu')} (${l.length})', () => _tumu(l)),
              ),
          ],
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, k) {
        final genis = k.maxWidth >= 860;
        return ListView(
          padding: const EdgeInsets.only(bottom: 90),
          children: [
            baslik,
            const SizedBox(height: 14),
            _Durum(son: _liste?.firstOrNull, yuklendi: l != null, m: m, onYedekle: kapali ? null : _simdi),
            const SizedBox(height: 14),
            if (genis)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Expanded(flex: 9, child: sol), const SizedBox(width: 14), Expanded(flex: 11, child: sag)],
              )
            else ...[
              sol,
              const SizedBox(height: 14),
              sag,
            ],
          ],
        );
      },
    );
  }
}

const _baslikYazi = TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800);
const _altYazi = TextStyle(color: MR.ikincil, fontSize: 13, height: 1.4);

class _Baglanti extends StatelessWidget {
  const _Baglanti(this.metin, this.onTap);
  final String metin;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(foregroundColor: MR.altinAcik, padding: const EdgeInsets.symmetric(horizontal: 6)),
    child: Text(metin, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
  );
}

class _Ikon extends StatelessWidget {
  const _Ikon(this.ikon, {this.renk = MR.altinAcik});
  final IconData ikon;
  final Color renk;
  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(color: renk.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
    child: Icon(ikon, color: renk, size: 23),
  );
}

class _Kart extends StatelessWidget {
  const _Kart({required this.ikon, required this.baslik, required this.alt, this.altta, this.sag});
  final IconData ikon;
  final String baslik, alt;
  final Widget? altta, sag;
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Ikon(ikon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(baslik, style: _baslikYazi),
              const SizedBox(height: 3),
              Text(alt, style: _altYazi),
              if (altta != null) ...[const SizedBox(height: 11), altta!],
            ],
          ),
        ),
        if (sag != null) ...[const SizedBox(width: 10), sag!],
      ],
    ),
  );
}

/// Üstteki durum: güncelse yeşil, alınamadıysa ya da eskidiyse turuncu ve nedeni.
class _Durum extends StatelessWidget {
  const _Durum({required this.son, required this.yuklendi, required this.m, required this.onYedekle});
  final OfisYedegi? son;
  final bool yuklendi;
  final AgMotor m;
  final VoidCallback? onYedekle;

  @override
  Widget build(BuildContext context) {
    final h = m.yedekHata;
    final y = son;
    final eski = y == null || DateTime.now().difference(y.tarih) > const Duration(hours: 48);
    final iyi = h == null && !eski;
    final renk = iyi || !yuklendi ? const Color(0xFF6EE7B7) : const Color(0xFFFDBA74);
    final ozet =
        y == null ? null : L.t('yedekleme.ozet', {'t': _zaman(y.tarih), 'm': y.mulk, 'c': y.musteri, 'f': y.foto});
    final baslik =
        !yuklendi || iyi
            ? L.t('yedekleme.guncel')
            : h != null
            ? '${L.t('ag.yedek_alinamadi')}: ${h.endsWith('|disk') ? L.t('ag.yedek_disk') : L.t('ag.yedek_diger')}'
            : y == null
            ? L.t('masaustu.yedek_yok')
            : L.t('yedekleme.eski');
    return AnimatedOpacity(
      opacity: yuklendi ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF0F2444), Color(0xFF0B1C36)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: renk.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            _Ikon(iyi ? Icons.verified_user_outlined : Icons.warning_amber_rounded, renk: renk),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(baslik, style: _baslikYazi),
                  const SizedBox(height: 3),
                  if (h != null) Text(L.t('ag.yedek_cozum'), style: _altYazi),
                  if (ozet != null) Text(ozet, style: _altYazi),
                  if (y != null && y.eksik > 0)
                    Text(L.t('yedekleme.eksik', {'n': y.eksik}), style: const TextStyle(color: MR.soluk, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            AltinDugme(L.t('yedekleme.simdi'), yukseklik: 44, onTap: onYedekle),
          ],
        ),
      ),
    );
  }
}

/// Google Drive: bağlı değilse tanıtım, bağlıysa hesap, son gönderim ve varsa sorun.
class _DriveKarti extends StatelessWidget {
  const _DriveKarti({
    required this.d,
    required this.onBagla,
    required this.onDegistir,
    required this.onGonder,
    required this.onKes,
  });
  final Drive d;
  final VoidCallback onBagla, onDegistir, onKes;
  final VoidCallback? onGonder;

  @override
  Widget build(BuildContext context) {
    final i = d.ilerleme;
    final izinYok = d.hata == 'izin' || d.hata == 'kapsam';
    final alt =
        d.baglaniyor
            ? L.t('drive.bekleniyor')
            : !d.bagli
            ? L.t('drive.tanitim')
            : [
              L.t('drive.bagli', {'e': d.eposta}),
              d.sonGonderim == null ? L.t('drive.hic') : L.t('drive.son', {'t': _zaman(d.sonGonderim!)}),
              L.t('drive.saklama'),
            ].join('\n');
    return _Kart(
      ikon: Icons.cloud_upload_outlined,
      baslik: L.t('drive.baslik'),
      alt: alt,
      altta: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (d.hata != null && !d.mesgul && !d.baglaniyor) ...[
            Text(
              driveHataMetni(d.hata!),
              style: const TextStyle(color: Color(0xFFFDBA74), fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
          ],
          if (d.baglaniyor)
            CizgiDugme(L.t('profile.vazgec'), onTap: d.vazgec)
          else if (i != null) ...[
            Text(
              '${L.t('drive.gonderiliyor')} %${(i * 100).round()}',
              style: const TextStyle(color: MR.altinAcik, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: i,
                minHeight: 6,
                color: MR.altin,
                backgroundColor: const Color(0x22FFFFFF),
              ),
            ),
          ] else if (!d.bagli)
            CizgiDugme(L.t('drive.bagla'), ikon: Icons.link_rounded, onTap: onBagla)
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                izinYok
                    ? CizgiDugme(L.t('drive.bagla'), ikon: Icons.link_rounded, onTap: onBagla)
                    : CizgiDugme(L.t('drive.gonder'), onTap: onGonder),
                _Baglanti(L.t('drive.degistir'), onDegistir),
                _Baglanti(L.t('drive.kes'), onKes),
              ],
            ),
        ],
      ),
    );
  }
}

class _GunlukYedek extends StatelessWidget {
  const _GunlukYedek({required this.s, required this.m});
  final AppState s;
  final AgMotor m;

  @override
  Widget build(BuildContext context) {
    final klasor = s.ayar['oto_yedek_klasor'] ?? '';
    final acik = m.otoYedekAcik;
    return _Kart(
      ikon: Icons.schedule_rounded,
      baslik: L.t('yedekleme.her_gun'),
      alt: L.t('yedekleme.her_gun_alt'),
      sag: Switch(
        value: acik,
        activeThumbColor: MR.lacivert,
        activeTrackColor: MR.altin,
        onChanged: (v) => s.setAyar('oto_yedek', v ? '1' : '0'),
      ),
      altta: Opacity(
        opacity: acik ? 1 : 0.5,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Tooltip(
              message: L.t('ag.yedek_saati'),
              child: CizgiDugme(
                m.otoYedekSaat,
                yukseklik: 34,
                ikon: Icons.schedule_rounded,
                onTap: () async {
                  final b = m.otoYedekSaat.split(':');
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: int.tryParse(b[0]) ?? 23, minute: int.tryParse(b.last) ?? 0),
                  );
                  if (t != null) {
                    await s.setAyar(
                      'oto_yedek_saat',
                      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
                    );
                  }
                },
              ),
            ),
            Tooltip(
              message: L.t('ag.klasor'),
              child: CizgiDugme(
                klasor.isEmpty ? L.t('ag.varsayilan_klasor') : klasor,
                yukseklik: 34,
                ikon: Icons.folder_outlined,
                onTap: () async {
                  final d = await FilePicker.platform.getDirectoryPath();
                  if (d != null) await s.setAyar('oto_yedek_klasor', d);
                },
              ),
            ),
            if (klasor.isNotEmpty)
              Tooltip(
                message: L.t('ag.varsayilan_klasor'),
                child: CizgiDugme(
                  '',
                  yukseklik: 34,
                  ikon: Icons.close_rounded,
                  onTap: () => s.setAyar('oto_yedek_klasor', ''),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _YedekSatiri extends StatelessWidget {
  const _YedekSatiri(this.k, {required this.onTap});
  final _Kayit k;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final y = k.bilgi;
    final baskaOfis = k.yerel == null && y.ofis.isNotEmpty && y.ofis != context.read<AppState>().ofis;
    final tur = switch (y.tur) {
      'geri' => L.t('yedekleme.tur_geri'),
      'guncelleme' => L.t('yedekleme.tur_guncelleme'),
      _ => '',
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x18FFFFFF)))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _zaman(y.tarih),
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                Text(
                  [
                    L.t('yedekleme.satir', {'m': y.mulk, 'c': y.musteri, 'b': boyutMetni(y.boyut)}),
                    if (tur.isNotEmpty) tur,
                    if (baskaOfis) y.ofis,
                  ].join(' · '),
                  style: const TextStyle(color: MR.ikincil, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (k.yerel != null) Rozet(L.t('yedekleme.bilgisayar'), const Color(0x2634D399), const Color(0xFF6EE7B7)),
          if (k.yerel != null && k.drive != null) const SizedBox(width: 6),
          if (k.drive != null) const Rozet('Drive', Color(0x3360A5FA), Color(0xFFBFDBFE)),
          const SizedBox(width: 8),
          CizgiDugme(L.t('profile.geri_yukle'), yukseklik: 34, onTap: onTap),
        ],
      ),
    );
  }
}

/// Ne olacağını anlatır ve yönetici parolasını ister. Döner: 'yedek' | 'simdiki' ([AcikYedek.parola]).
class GeriYukleOnayi extends StatefulWidget {
  const GeriYukleOnayi({super.key, required this.yedek, required this.s});
  final AcikYedek yedek;
  final AppState s;
  @override
  State<GeriYukleOnayi> createState() => _GeriYukleOnayiState();
}

class _GeriYukleOnayiState extends State<GeriYukleOnayi> {
  final _sifre = TextEditingController();
  int _yanlis = 0;
  static const _hak = 5;

  @override
  void dispose() {
    _sifre.dispose();
    super.dispose();
  }

  void _dene() {
    if (_yanlis >= _hak) return;
    final k = widget.yedek.parola(widget.s, _sifre.text);
    if (k != null) return Navigator.pop(context, k);
    _sifre.clear();
    setState(() => _yanlis++);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.yedek.bilgi;
    return AlertDialog(
      title: Text(L.t('yedekleme.onay_baslik')),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (b.ofis.isNotEmpty) Text(b.ofis, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                '${_zaman(b.tarih)} · ${L.t('yedekleme.satir', {'m': b.mulk, 'c': b.musteri, 'b': boyutMetni(b.boyut)})}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(L.t('yedekleme.onay')),
              const SizedBox(height: 16),
              TextField(
                controller: _sifre,
                obscureText: true,
                autofocus: true,
                enabled: _yanlis < _hak,
                onSubmitted: (_) => _dene(),
                decoration: InputDecoration(
                  labelText: L.t('yedekleme.parola'),
                  errorMaxLines: 3,
                  errorText:
                      _yanlis == 0
                          ? null
                          : _yanlis >= _hak
                          ? L.t('giris.cok_deneme')
                          : L.t('yedekleme.parola_yanlis'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(L.t('profile.vazgec'))),
        FilledButton(onPressed: _yanlis >= _hak ? null : _dene, child: Text(L.t('profile.geri_yukle'))),
      ],
    );
  }
}
