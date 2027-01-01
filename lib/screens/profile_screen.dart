import '../arka_plan.dart';
import '../kartvizit.dart';
import '../l10n.dart';
import '../tur.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../bildirim.dart';
import '../main.dart' show kSurum;
import '../theme.dart';
import '../ui.dart';
import '../yedek.dart';
import '../disa_aktar.dart';
import '../doviz.dart';
import '../foto.dart';
import '../gunluk.dart';
import '../profil_resmi.dart';
import '../widgets.dart';
import 'paywall.dart';
import '../tel/eslestir_ekrani.dart';
import 'dil_menusu.dart' show DovizSecici;

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.yedegeGit = false});

  /// Açılışta yedek sorusuna "Evet" denince yedek bölümüne kaydırır.
  final bool yedegeGit;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _ad = TextEditingController();
  final _ofis = TextEditingController();
  final _tel = TextEditingController();
  final _yetkiNo = TextEditingController();
  bool _loaded = false;
  final _kaydir = ScrollController();

  // Sürüm yazısına 7 kez art arda dokununca gizli günlük ekranı açılır.
  int _surumDokunus = 0;
  DateTime _sonDokunus = DateTime(0);

  @override
  void initState() {
    super.initState();
    if (widget.yedegeGit) {
      // Yedek bölümü sayfanın alt kısmında; yerleşim oturunca oraya kaydır.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (mounted && _kaydir.hasClients) {
          await _kaydir.animateTo(_kaydir.position.maxScrollExtent,
              duration: const Duration(milliseconds: 500), curve: Curves.easeOut);
        }
      });
    }
  }

  @override
  void dispose() {
    _kaydir.dispose();
    _ad.dispose();
    _ofis.dispose();
    _tel.dispose();
    _yetkiNo.dispose();
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    await s.setAyar('ad', _ad.text.trim());
    await s.setAyar('ofis', _ofis.text.trim());
    await s.setAyar('telefon', _tel.text.trim());
    await s.setAyar('yetki_no', _yetkiNo.text.trim());
    if (mounted) snack(context, L.t('profile.kaydedildi'));
  }

  /// Uzun işlerde (yedekleme, geri yükleme) ilerleme penceresi açar; kapatmak için dönen işlevi çağır.
  VoidCallback _ilerlemePenceresi(ValueNotifier<String> metin) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: metin,
                builder: (_, t, __) => Text(t),
              ),
            ),
          ]),
        ),
      ),
    );
    return () {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    };
  }

  Future<bool> _onay(String baslik, String metin, String evet) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(baslik),
        content: SingleChildScrollView(child: Text(metin)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L.t('profile.vazgec'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(evet)),
        ],
      ),
    );
    return r ?? false;
  }

  /// "Telefona kaydet" dosyayı belleğe okur; bundan büyük yedekte yalnızca paylaşma sunulur.
  static const _kaydetSiniri = 150 * 1024 * 1024;

  Future<void> _yedekAl(AppState s) async {
    final boyut = await Yedek.medyaBoyutu(s);
    if (!mounted) return;
    final tamam = await _onay(
      L.t('profile.yedek_alinsin_mi'),
      L.t('profile.yedek_onay_metni', {'m': s.mulkler.length, 'c': s.musteriler.length, 'boyut': yedekTahminMetni(boyut)}),
      L.t('profile.yedek_al'),
    );
    if (!tamam || !mounted) return;
    final metin = ValueNotifier<String>(L.t('profile.hazirlaniyor'));
    final kapat = _ilerlemePenceresi(metin);
    YedekSonuc sonuc;
    try {
      sonuc = await Yedek.olustur(s, ilerleme: (t) => metin.value = t);
    } catch (e) {
      kapat();
      if (mounted) snack(context, L.t('profile.yedek_alinamadi', {'hata': e}));
      return;
    }
    kapat();
    if (!mounted) return;
    final f = sonuc.dosya!;
    final bayt = await f.length();
    if (!mounted) return;
    // Büyük yedekte dosya belleğe okunacağı için "Telefona kaydet" yalnızca makul boyutta sunulur.
    final kaydetOlur = bayt <= _kaydetSiniri;
    final secim = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.t('profile.yedek_hazir')),
        content: Text(L.t('profile.yedek_hazir_metni', {'boyut': yedekBoyutMetni(bayt), 'kaydet': kaydetOlur ? L.t('profile.telefona_kaydet_aciklama') : ''})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('profile.vazgec'))),
          OutlinedButton(onPressed: () => Navigator.pop(ctx, 'paylas'), child: Text(L.t('profile.paylas'))),
          if (kaydetOlur)
            FilledButton(onPressed: () => Navigator.pop(ctx, 'kaydet'), child: Text(L.t('profile.telefona_kaydet'))),
        ],
      ),
    );
    if (secim == null || !mounted) return;
    var tamamlandi = false;
    if (secim == 'kaydet') {
      try {
        final yol = await FilePicker.platform.saveFile(
          dialogTitle: L.t('profile.yedegi_nereye_kaydedelim'),
          fileName: f.uri.pathSegments.last,
          bytes: await f.readAsBytes(),
          type: FileType.custom,
          allowedExtensions: [f.path.split('.').last],
        );
        tamamlandi = yol != null;
        if (tamamlandi) {
          try {
            await f.delete(); // geçici kopya telefonda yer tutmasın
          } catch (_) {}
        }
        if (mounted) snack(context, tamamlandi ? L.t('profile.yedek_kaydedildi') : L.t('profile.kaydedilmedi'));
      } catch (e) {
        if (mounted) snack(context, L.t('profile.yedek_kaydedilemedi', {'hata': e}));
      }
    } else {
      final r = await Share.shareXFiles(
        [
          XFile(f.path,
              mimeType: f.path.endsWith('.zip') ? 'application/zip' : 'application/octet-stream',
              name: f.uri.pathSegments.last)
        ],
        text: L.t('profile.compass_pro_yedegi'),
      );
      tamamlandi = r.status != ShareResultStatus.dismissed;
    }
    if (tamamlandi) {
      await s.setAyar('son_yedek', DateTime.now().toIso8601String());
    }
    if (mounted && sonuc.eksik > 0) {
      snack(context, L.t('profile.eksik_medya', {'n': sonuc.eksik}));
    }
  }

  Future<void> _geriYukle(AppState s) async {
    // .compass Android'in tanıdığı bir tür değil; filtre dosyayı gizler. İçerik Yedek.ac'ta doğrulanır.
    final sec = await FilePicker.platform.pickFiles(type: FileType.any);
    final yol = sec?.files.single.path;
    if (yol == null || !mounted) return;
    final metin = ValueNotifier<String>(L.t('profile.yedek_aciliyor'));
    final kapat = _ilerlemePenceresi(metin);
    YedekOnizleme onizleme;
    try {
      onizleme = await Yedek.ac(File(yol));
    } on FormatException catch (e) {
      kapat();
      if (mounted) snack(context, e.message);
      return;
    } catch (e) {
      kapat();
      if (mounted) snack(context, L.t('profile.yedek_acilamadi', {'hata': e}));
      return;
    }
    kapat();
    if (!mounted) return;
    final tamam = await _onay(
      L.t('profile.yedekten_geri_yuklensin_mi'),
      L.t('profile.geri_yukleme_onay', {'m': onizleme.mulk, 'c': onizleme.musteri}),
      L.t('profile.geri_yukle'),
    );
    if (!tamam || !mounted) {
      await onizleme.temizle();
      return;
    }
    final metin2 = ValueNotifier<String>(L.t('profile.geri_yukleniyor'));
    final kapat2 = _ilerlemePenceresi(metin2);
    try {
      final sonuc = await Yedek.geriYukle(s, onizleme, ilerleme: (t) => metin2.value = t);
      kapat2();
      if (mounted) {
        snack(context,
            L.t('profile.geri_yuklendi', {'m': sonuc.mulk, 'c': sonuc.musteri, 'f': sonuc.foto, 'v': sonuc.video}) +
            (sonuc.eksik > 0 ? L.t('profile.dosya_bulunamadi', {'n': sonuc.eksik}) : ''));
      }
    } catch (e) {
      kapat2();
      if (mounted) snack(context, L.t('profile.geri_yuklenemedi', {'hata': e}));
    } finally {
      await onizleme.temizle();
    }
  }

  Future<void> _hatirlatmaSec(BuildContext context) async {
    final s = context.read<AppState>();
    final secilen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(L.t('hatirlatici.aciklama')),
            ),
            for (final dk in Bildirimler.secenekler)
              ListTile(
                leading: Icon(dk == s.hatirlatmaDk
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked),
                title: Text(Bildirimler.etiket(dk)),
                onTap: () => Navigator.pop(ctx, dk),
              ),
          ],
        ),
      ),
    );
    if (secilen == null) return;
    await s.setHatirlatmaDk(secilen);
    if (secilen > 0 && !await Bildirimler.izinVar()) {
      await Bildirimler.izinIste();
      if (!await Bildirimler.izinVar() && context.mounted && Bildirimler.desteklenir) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(L.t('hatirlatici.izin_yok'))));
      }
    }
    await s.setHatirlatmaDk(secilen);
  }

  /// Galeriden profil resmi seçer; eskisini siler.
  Future<void> _fotoSec(AppState s) async {
    final adlar = await FotoDeposu.sec(kamera: false, kalan: 1);
    if (adlar.isEmpty) return;
    final eski = s.ayar['profil_foto'] ?? '';
    await s.setAyar('profil_foto', adlar.first);
    await s.setAyar('profil_foto_zaman', '${DateTime.now().millisecondsSinceEpoch}'); // eşleşen cihaza en yenisi geçer
    if (eski.isNotEmpty) await FotoDeposu.sil(eski);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!_loaded) {
      _ad.text = s.adSoyad;
      _ofis.text = s.ofis;
      _tel.text = s.telefon;
      _yetkiNo.text = s.yetkiNo;
      _loaded = true;
    }
    return DefaultTabController(
      length: 3,
      initialIndex: widget.yedegeGit ? 2 : 0,
      child: Scaffold(
      appBar: AppBar(
        title: Text(L.t('profile.profil')),
        bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(icon: const Icon(Icons.badge_rounded), child: Text(L.t('tab.bilgiler'))), Tab(icon: const Icon(Icons.tune_rounded), child: Text(L.t('tab.ayarlar'))), Tab(icon: const Icon(Icons.backup_rounded), child: Text(L.t('tab.veri')))],
          ),
      ),
      body: TabBarView(children: [
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          if (FotoDeposu.destekli)
            Center(
              child: Column(children: [
                GestureDetector(
                  onTap: () => _fotoSec(s),
                  child: ProfilResmi(ad: s.ayar['profil_foto'] ?? '', boyut: 104, pro: s.isPro),
                ),
                const SizedBox(height: 8),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton.icon(
                    onPressed: () => _fotoSec(s),
                    icon: const Icon(Icons.photo_camera_back_outlined),
                    label: Text(L.t('profil.foto_sec')),
                  ),
                  if ((s.ayar['profil_foto'] ?? '').isNotEmpty)
                    TextButton.icon(
                      onPressed: () async {
                        final eski = s.ayar['profil_foto'] ?? '';
                        await s.setAyar('profil_foto', '');
                        await s.setAyar('profil_foto_zaman', '${DateTime.now().millisecondsSinceEpoch}'); // eşleşen cihaza en yenisi geçer
                        if (eski.isNotEmpty) await FotoDeposu.sil(eski);
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: Text(L.t('profil.foto_kaldir')),
                    ),
                ]),
              ]),
            ),
          SectionTitle(L.t('profile.sunum_bilgileri')),
          Text(L.t('profile.pdf_sunumlarin_basliginda_gorunur')),
          const SizedBox(height: 8),
          Kart(
            color: s.isPro ? Renk.lacivertAcik : Renk.notrAcik,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(s.isPro ? Icons.workspace_premium_outlined : Icons.info_outline,
                    color: Renk.lacivert),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.isPro
                        ? L.t('profile.pro_oldugun_icin_pdf_ve')
                        : L.t('profile.ucretsiz_planda_pdf_lerin_altinda'),
                    style: const TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          textField(_ad, L.t('profile.ad_soyad')),
          textField(_ofis, L.t('profile.ofis_adi')),
          textField(_tel, L.t('profile.telefon'), keyboard: TextInputType.phone),
          textField(_yetkiNo, L.t('profile.yetki_no')),
          const Padding(padding: EdgeInsets.only(bottom: 12), child: DovizSecici()),
          FilledButton(onPressed: () => _save(s), child: Text(L.t('profile.kaydet'))),
        ]),
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          Card(
            child: ListTile(
              leading: Icon(s.isPro ? Icons.verified : Icons.workspace_premium_outlined),
              title: Text(s.isPro ? L.t('profile.pro_aktif') : L.t('profile.ucretsiz_plan')),
              subtitle: Text(s.isPro
                  ? L.t('profile.tum_sinirlar_kaldirildi')
                  : L.t('profile.ucretsiz_limitler', {'m': AppState.freeMulkLimit, 'c': AppState.freeMusteriLimit, 'd': AppState.freeDegerleme})),
              trailing: s.isPro
                  ? null
                  : FilledButton(
                      onPressed: () => showPaywall(context),
                      child: Text(L.t('profile.pro_ya_gec'))),
            ),
          ),
          if (s.isPro)
            Card(
              child: ListTile(
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text(L.t('paywall.aboneligi_yonet')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => abonelikYonet(context),
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(L.t('kartvizit.baslik')),
              subtitle: Text(L.t('kartvizit.alt')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KartvizitEkrani())),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.wallpaper_rounded),
              title: Text(L.t('arka.baslik')),
              subtitle: Text(L.t('arka.${ArkaPlan.secim.name}')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ArkaPlanEkrani()));
                if (mounted) setState(() {});
              },
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text(L.t('hatirlatici.baslik')),
              subtitle: Text(Bildirimler.etiket(s.hatirlatmaDk)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _hatirlatmaSec(context),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.qr_code_scanner_rounded),
              title: Text(L.t('tel.eslestir')),
              subtitle: Text(L.t('tel.ayar_alt')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EslestirEkrani())),
            ),
          ),
          SectionTitle(L.t('modul.baslik')),
          Text(L.t('modul.aciklama'), style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
          for (final id in AppState.moduller)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.modul(id),
              title: Text(L.t('modul.$id')),
              subtitle: Text(L.t('modul.${id}_a'), style: const TextStyle(fontSize: 12.5)),
              onChanged: (v) async {
                await s.setModul(id, v);
                if (id == 'yabanci' && !v) await Doviz.sec('TRY');
              },
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              turIstegi.value++; // Ana kabuk dinler ve turu baştan başlatır.
            },
            icon: const Icon(Icons.tour_outlined),
            label: Text(L.t('profile.turu_yeniden_goster')),
          ),
          TextButton.icon(
            onPressed: () => openUri(context, Uri.parse(kGizlilikAdresi)),
            icon: const Icon(Icons.privacy_tip_outlined, size: 18),
            label: Text(L.t('profile.gizlilik')),
          ),
          Center(
            child: GestureDetector(
              key: const ValueKey('surum-yazisi'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                final simdi = DateTime.now();
                _surumDokunus = simdi.difference(_sonDokunus).inSeconds < 2 ? _surumDokunus + 1 : 1;
                _sonDokunus = simdi;
                if (_surumDokunus >= 7) {
                  _surumDokunus = 0;
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GunlukEkrani()));
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(L.t('profile.derleme', {'surum': kSurum}),
                    style: TextStyle(fontSize: 12, color: Renk.soluk)),
              ),
            ),
          ),
        ]),
        ListView(controller: _kaydir, padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          SectionTitle(L.t('profile.veri_ve_yedek')),
          Kart(
            color: Renk.kirmiziAcik,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: Renk.kirmizi),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    L.t('profile.verileriniz_yalnizca_bu_telefonda_'),
                    style: TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          Text(yedekDurumMetni(s.sonYedek, DateTime.now()),
              style: TextStyle(color: Renk.soluk, fontSize: 13)),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => _yedekAl(s),
            icon: const Icon(Icons.backup_outlined),
            label: Text(L.t('profile.yedek_al')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _geriYukle(s),
            icon: const Icon(Icons.restore_outlined),
            label: Text(L.t('profile.yedekten_geri_yukle')),
          ),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              title: Text(L.t('profile.google_yedek')),
              subtitle: Text(L.t('profile.google_yedek_aciklama')),
              value: s.googleYedek,
              onChanged: (v) => s.setAyar('google_yedek', v ? '1' : '0'),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await DisaAktar.paylas(s);
              } catch (e) {
                if (context.mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
              }
            },
            icon: const Icon(Icons.table_view_outlined),
            label: Text(L.t('aktar.buton')),
          ),
          Text(L.t('aktar.aciklama'), style: TextStyle(color: Renk.soluk, fontSize: 12)),
        ]),
      ]),
    ),
    );
  }
}
