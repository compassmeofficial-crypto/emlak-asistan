import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../arac_kaydi.dart';
import '../../l10n.dart';
import 'asistan_aletler.dart';
import 'asistan_kilavuz.dart';

enum AsistanDurum { yok, indiriliyor, yukleniyor, hazir, hata }

class AsistanMesaj {
  AsistanMesaj(this.benden, this.metin, {this.yapilan = const []});
  final bool benden;
  final String metin;

  /// Bu cevapta yapılan işler (ör. `ekran:ajanda`, `filtre`).
  final List<String> yapilan;
}

/// Bilgisayarda çalışan yapay zekâ. Model bir kez indirilir, sonra internetsiz çalışır.
class AsistanMotor extends ChangeNotifier {
  AsistanMotor._();
  static final ornek = AsistanMotor._();

  static const modelAdi = 'Qwen3-4B-Instruct-2507-Q4_K_M.gguf';

  /// Sabit sürüm: depo güncellense bile hep aynı dosya iner.
  static const modelAdresi =
      'https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/'
      'a06e946bb6b655725eafa393f4a9745d460374c9/$modelAdi';
  static const modelSha256 = '3605803b982cb64aead44f6c1b2ae36e3acdb41d8e46c8a94c6533bc4c67e597';
  static const modelBayt = 2497281120;

  AsistanDurum durum = AsistanDurum.yok;
  int alinan = 0;
  String hata = '';
  bool dusunuyor = false;
  final mesajlar = <AsistanMesaj>[];

  /// Kabuk açılınca bağlanır; programdaki işleri bu yapar.
  AsistanBaglam? baglam;

  LlamaEngine? _motor;
  ChatSession? _oturum;
  ModelDownloadCancelToken? _iptal;
  DateTime _sonBildirim = DateTime(2000);

  double get ilerleme => (alinan / modelBayt).clamp(0.0, 1.0);
  bool get hazir => durum == AsistanDurum.hazir;
  bool get mesgul => durum == AsistanDurum.indiriliyor || durum == AsistanDurum.yukleniyor;

  Future<String> _klasor() async {
    final d = Directory(p.join((await getApplicationSupportDirectory()).path, 'asistan'));
    await d.create(recursive: true);
    return d.path;
  }

  /// Modeli indirir (yarım kaldıysa devam eder) ve yükler. [yalnizcaYukle]: daha önce indirildiyse
  /// internete çıkmadan diskteki dosyayı açar.
  Future<bool> baslat({bool yalnizcaYukle = false}) async {
    if (mesgul || hazir) return hazir;
    final iptal = _iptal = ModelDownloadCancelToken();
    durum = yalnizcaYukle ? AsistanDurum.yukleniyor : AsistanDurum.indiriliyor;
    hata = '';
    notifyListeners();
    final motor = _motor ??= LlamaEngine(LlamaBackend());
    try {
      await motor.setModel(
        LlamaModel(ModelSource.url(Uri.parse(modelAdresi), fileName: modelAdi)),
        params: const ModelParams(contextSize: 6144),
        download: ModelLoadOptions(
          cacheDirectory: await _klasor(),
          sha256: modelSha256,
          cancelToken: iptal,
          cachePolicy: yalnizcaYukle ? ModelCachePolicy.cacheOnly : ModelCachePolicy.preferCached,
        ),
        onProgress: (pr) {
          alinan = pr.receivedBytes;
          if (alinan >= modelBayt) durum = AsistanDurum.yukleniyor;
          final simdi = DateTime.now();
          if (simdi.difference(_sonBildirim).inMilliseconds > 250) {
            _sonBildirim = simdi;
            notifyListeners();
          }
        },
      );
      _oturum = ChatSession(motor, systemPrompt: asistanSistemMetni(), maxContextTokens: 5000);
      durum = AsistanDurum.hazir;
    } catch (e) {
      // Diskte model yoksa (silinmiş ya da hiç inmemiş) indirme ekranı gösterilir, hata değil.
      durum = iptal.isCancelled || yalnizcaYukle ? AsistanDurum.yok : AsistanDurum.hata;
      hata = '$e';
    }
    notifyListeners();
    return hazir;
  }

  void indirmeyiDurdur() => _iptal?.cancel();

  /// "Mülk ekle" dendi, ilanın linki bekleniyor.
  bool _linkBekliyor = false;

  void _soyle(String metin, [List<String> yapilan = const []]) {
    mesajlar.add(AsistanMesaj(false, metin, yapilan: yapilan));
    notifyListeners();
  }

  /// Modele sorulmadan yapılan işler: "mülk ekle" → link iste → yapıştırılan linkten ekle; sık
  /// istenen ekranları aç. Yapıldıysa true.
  @visibleForTesting
  Future<bool> hizliYol(String metin, AsistanBaglam b) async {
    final bekliyordu = _linkBekliyor;
    _linkBekliyor = false;
    final link = b.linktenEkle == null ? null : asistanIlanLinki(metin, bekleniyor: bekliyordu);
    if (link != null) {
      dusunuyor = true;
      _soyle(L.t('asistan.link_ekliyorum'));
      String? ozet;
      try {
        ozet = await b.linktenEkle!(link);
      } catch (e) {
        debugPrint('Asistan link: $e');
      }
      dusunuyor = false;
      _soyle(ozet ?? L.t('asistan.link_vazgecildi'), ozet == null ? const [] : const ['ilan']);
      return true;
    }
    if (bekliyordu && RegExp(r'(^|\s)(elle|kendim|manuel|manual|by hand)').hasMatch(metin.toLowerCase())) {
      final ok = b.aracAc('yeni_mulk');
      _soyle(
        ok ? L.t('asistan.kisayol_acildi', {'ad': aracBul('yeni_mulk')!.ad}) : L.t('ag.yetki_yok'),
        ok ? const ['arac:yeni_mulk'] : const [],
      );
      return true;
    }
    final kisayol = asistanKisayol(metin, tarayicida: b.tarayicida?.call() ?? false);
    if (kisayol == 'sayfadan') {
      dusunuyor = true;
      notifyListeners();
      int? n;
      try {
        n = await b.ilaniPortfoyeEkle();
      } catch (_) {}
      dusunuyor = false;
      final oldu = (n ?? 0) > 0;
      mesajlar.add(AsistanMesaj(
        false,
        oldu ? L.t('ilan.aktarildi', {'n': n}) : L.t('asistan.ilan_bulunamadi'),
        yapilan: oldu ? const ['ilan'] : const [],
      ));
      notifyListeners();
      return true;
    }
    if (kisayol == 'yeni_mulk' && b.linktenEkle != null) {
      _linkBekliyor = true;
      _soyle(L.t('asistan.link_iste'));
      return true;
    }
    if (kisayol != null && aracBul(kisayol) != null) {
      final ok = b.aracAc(kisayol);
      mesajlar.add(AsistanMesaj(
        false,
        ok ? L.t('asistan.kisayol_acildi', {'ad': aracBul(kisayol)!.ad}) : L.t('ag.yetki_yok'),
        yapilan: ok ? ['arac:$kisayol'] : const [],
      ));
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Kullanıcının mesajını gönderir; model gerekirse aletleri kullanır.
  Future<void> gonder(String metin) async {
    final o = _oturum;
    final b = baglam;
    metin = metin.trim();
    if (o == null || b == null || dusunuyor || metin.isEmpty) return;
    mesajlar.add(AsistanMesaj(true, metin));
    if (await hizliYol(metin, b)) return;
    dusunuyor = true;
    notifyListeners();
    final yapilan = <String>[];
    try {
      o.systemPrompt = asistanSistemMetni(); // dil değiştiyse yeni dilde cevap versin
      final r = await o.sendWithTools(
        metin,
        tools: asistanAletleri(b, yapilan),
        maxRounds: 4,
        enableThinking: false,
        params: const GenerationParams(maxTokens: 600, temp: 0.3),
      );
      var cevap = r.text.trim();
      if (cevap.isEmpty) cevap = yapilan.isEmpty ? L.t('asistan.anlayamadim') : L.t('asistan.tamam');
      mesajlar.add(AsistanMesaj(false, cevap, yapilan: yapilan));
    } catch (e) {
      debugPrint('Asistan: $e');
      mesajlar.add(AsistanMesaj(false, L.t('asistan.hata')));
    }
    dusunuyor = false;
    notifyListeners();
  }

  void durdur() => _motor?.cancelGeneration();

  void temizle() {
    if (dusunuyor) return;
    mesajlar.clear();
    _linkBekliyor = false;
    _oturum?.reset();
    notifyListeners();
  }

  @override
  void dispose() {
    _iptal?.cancel();
    unawaited(_motor?.dispose());
    super.dispose();
  }
}
