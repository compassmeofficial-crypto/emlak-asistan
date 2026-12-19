import '../tur.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../main.dart' show kSurum;
import '../theme.dart';
import '../ui.dart';
import '../yedek.dart';
import '../widgets.dart';
import 'paywall.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _ad = TextEditingController();
  final _ofis = TextEditingController();
  final _tel = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _ad.dispose();
    _ofis.dispose();
    _tel.dispose();
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    await s.setAyar('ad', _ad.text.trim());
    await s.setAyar('ofis', _ofis.text.trim());
    await s.setAyar('telefon', _tel.text.trim());
    if (mounted) snack(context, 'Kaydedildi.');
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
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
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
      'Yedek alınsın mı?',
      '${s.mulkler.length} mülk, ${s.musteriler.length} müşteri ve tüm fotoğraf/videolar '
          'tek bir zip dosyasında toplanır. Mülkler ve müşteriler ayrı klasörlerde olur.\n\n'
          'Yaklaşık boyut: ${yedekBoyutMetni(boyut)}.\n\n'
          'Sonra açılan pencereden dosyayı Google Drive\'a, e-postaya ya da bilgisayara kaydedin. '
          'Yedeği yalnızca bu telefonda bırakırsanız, uygulamayla birlikte gider.',
      'Yedek al',
    );
    if (!tamam || !mounted) return;
    final metin = ValueNotifier<String>('Hazırlanıyor');
    final kapat = _ilerlemePenceresi(metin);
    YedekSonuc sonuc;
    try {
      sonuc = await Yedek.olustur(s, ilerleme: (t) => metin.value = t);
    } catch (e) {
      kapat();
      if (mounted) snack(context, 'Yedek alınamadı: $e');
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
        title: const Text('Yedek hazır'),
        content: Text(
          'Dosya boyutu: ${yedekBoyutMetni(bayt)}.\n\n'
          '${kaydetOlur ? 'Telefona kaydet: açılan pencerede Drive\'ı ya da İndirilenler\'i seçebilirsiniz.\n\n' : ''}'
          'Paylaş: Drive, WhatsApp, e-posta gibi uygulamalara gönderir.\n\n'
          'Yedeği telefonun dışında da saklayın; yalnızca telefonda kalırsa uygulamayla birlikte gider.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          OutlinedButton(onPressed: () => Navigator.pop(ctx, 'paylas'), child: const Text('Paylaş')),
          if (kaydetOlur)
            FilledButton(onPressed: () => Navigator.pop(ctx, 'kaydet'), child: const Text('Telefona kaydet')),
        ],
      ),
    );
    if (secim == null || !mounted) return;
    var tamamlandi = false;
    if (secim == 'kaydet') {
      try {
        final yol = await FilePicker.platform.saveFile(
          dialogTitle: 'Yedeği nereye kaydedelim?',
          fileName: f.uri.pathSegments.last,
          bytes: await f.readAsBytes(),
          type: FileType.custom,
          allowedExtensions: ['zip'],
        );
        tamamlandi = yol != null;
        if (tamamlandi) {
          try {
            await f.delete(); // geçici kopya telefonda yer tutmasın
          } catch (_) {}
        }
        if (mounted) snack(context, tamamlandi ? 'Yedek kaydedildi.' : 'Kaydedilmedi.');
      } catch (e) {
        if (mounted) snack(context, 'Yedek kaydedilemedi: $e');
      }
    } else {
      final r = await Share.shareXFiles(
        [XFile(f.path, mimeType: 'application/zip', name: f.uri.pathSegments.last)],
        text: 'Compass Pro yedeği',
      );
      tamamlandi = r.status != ShareResultStatus.dismissed;
    }
    if (tamamlandi) {
      await s.setAyar('son_yedek', DateTime.now().toIso8601String());
    }
    if (mounted && sonuc.eksik > 0) {
      snack(context, '${sonuc.eksik} fotoğraf/video telefonda bulunamadığı için yedeğe girmedi.');
    }
  }

  Future<void> _geriYukle(AppState s) async {
    final sec = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    final yol = sec?.files.single.path;
    if (yol == null || !mounted) return;
    final metin = ValueNotifier<String>('Yedek açılıyor');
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
      if (mounted) snack(context, 'Yedek açılamadı: $e');
      return;
    }
    kapat();
    if (!mounted) return;
    final sinir = yedekSinirMesaji(
      pro: s.isPro,
      mevcutAktifMulk: s.mulkler.where((m) => !m.kapandi).length,
      mevcutMusteri: s.musteriler.length,
      yedekAktifMulk: onizleme.aktifMulk,
      yedekMusteri: onizleme.musteri,
      mulkSiniri: AppState.freeMulkLimit,
      musteriSiniri: AppState.freeMusteriLimit,
    );
    if (sinir != null) {
      await onizleme.temizle();
      if (mounted) await showPaywall(context, reason: sinir);
      return;
    }
    final tamam = await _onay(
      'Yedekten geri yüklensin mi?',
      '${onizleme.mulk} mülk ve ${onizleme.musteri} müşteri bulundu.\n\n'
          'Bunlar telefondaki mevcut kayıtlara EKLENİR, hiçbir şey silinmez. Aynı yedeği iki kez '
          'yüklerseniz kayıtlar iki kez görünür.',
      'Geri yükle',
    );
    if (!tamam || !mounted) {
      await onizleme.temizle();
      return;
    }
    final metin2 = ValueNotifier<String>('Geri yükleniyor');
    final kapat2 = _ilerlemePenceresi(metin2);
    try {
      final sonuc = await Yedek.geriYukle(s, onizleme, ilerleme: (t) => metin2.value = t);
      kapat2();
      if (mounted) {
        snack(context,
            '${sonuc.mulk} mülk, ${sonuc.musteri} müşteri, ${sonuc.foto} fotoğraf ve ${sonuc.video} video geri yüklendi.'
            '${sonuc.eksik > 0 ? ' ${sonuc.eksik} dosya yedekte bulunamadı.' : ''}');
      }
    } catch (e) {
      kapat2();
      if (mounted) snack(context, 'Geri yüklenemedi: $e');
    } finally {
      await onizleme.temizle();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!_loaded) {
      _ad.text = s.adSoyad;
      _ofis.text = s.ofis;
      _tel.text = s.telefon;
      _loaded = true;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(s.isPro ? Icons.verified : Icons.workspace_premium_outlined),
              title: Text(s.isPro ? 'Pro aktif' : 'Ücretsiz plan'),
              subtitle: Text(s.isPro
                  ? 'Tüm sınırlar kaldırıldı.'
                  : '${AppState.freeMulkLimit} mülk, ${AppState.freeMusteriLimit} müşteri, '
                      'ayda ${AppState.freeDegerlemeAylik} değerleme'),
              trailing: s.isPro
                  ? null
                  : FilledButton(
                      onPressed: () => showPaywall(context),
                      child: const Text('Pro\'ya geç')),
            ),
          ),
          const SectionTitle('Sunum bilgileri'),
          const Text('PDF sunumların başlığında görünür.'),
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
                        ? 'Pro olduğun için PDF ve ilan metinlerinin altında Compass Pro logosu yerine '
                            'şirket bilgilerin yer alır. Aşağıdaki ad, ofis ve telefon alanlarını doldur.'
                        : 'Ücretsiz planda PDF\'lerin altında Compass Pro logosu görünür. Pro\'da bunun '
                            'yerine şirket bilgilerin (ad, ofis, telefon) yer alır.',
                    style: const TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          textField(_ad, 'Ad soyad'),
          textField(_ofis, 'Ofis adı'),
          textField(_tel, 'Telefon', keyboard: TextInputType.phone),
          FilledButton(onPressed: () => _save(s), child: const Text('Kaydet')),
          const SectionTitle('Veri ve yedek'),
          Kart(
            color: Renk.kirmiziAcik,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Icon(Icons.warning_amber_rounded, color: Renk.kirmizi),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Verileriniz yalnızca bu telefonda saklanır; bizim sunucumuzda kopyası yoktur. '
                    'Uygulamayı silerseniz, telefonu sıfırlarsanız ya da kaybederseniz mülkleriniz, '
                    'müşterileriniz, fotoğraf ve videolarınız GERİ GELMEZ. Düzenli yedek alın ve '
                    'yedeği telefon dışında (Google Drive, e-posta, bilgisayar) saklayın.',
                    style: TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          Text(yedekDurumMetni(s.sonYedek, DateTime.now()),
              style: const TextStyle(color: Renk.soluk, fontSize: 13)),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => _yedekAl(s),
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Yedek al'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _geriYukle(s),
            icon: const Icon(Icons.restore_outlined),
            label: const Text('Yedekten geri yükle'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              turIstegi.value++; // Ana kabuk dinler ve turu baştan başlatır.
            },
            icon: const Icon(Icons.tour_outlined),
            label: const Text('Turu yeniden göster'),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text('Derleme: $kSurum',
                style: const TextStyle(fontSize: 12, color: Colors.black45)),
          ),
        ],
      ),
    );
  }
}
