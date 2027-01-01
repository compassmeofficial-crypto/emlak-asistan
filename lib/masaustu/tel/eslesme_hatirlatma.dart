import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n.dart';
import '../ortak.dart';
import 'tel_sunucu.dart';
import 'tel_ui.dart';

/// Hangi karekod, hangi tarif: kamera; kullanıcı kendisi uygulama içini seçti; kamerayla olmadı.
enum EslesmeYolu { kamera, uygulama, kameraOlmadi }

/// Eşleşme penceresi. [hatirlatma] ise telefon bağlanmadığı için kendiliğinden açılmıştır ve altında
/// "Bugün tekrar gösterme" kutusu durur; değilse kullanıcı menüdeki karekoda tıklamıştır.
/// Üç sonuçsuz denemeden ya da iki dakikadan sonra uygulama içi koda döner. Kamera uygulamayı hiç
/// açamadıysa bilgisayarın haberi olmaz; süre bunun içindir.
class EslesmePenceresi extends StatefulWidget {
  const EslesmePenceresi({super.key, this.hatirlatma = false, required this.onProfil});
  final bool hatirlatma;
  final VoidCallback onProfil;

  static const enCokDeneme = 3;
  static const bekleme = Duration(minutes: 2);

  /// Pencere kapanınca "bugün gösterme" seçildiyse true döner.
  static Future<bool> ac(BuildContext context, {bool hatirlatma = false, required VoidCallback onProfil}) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => EslesmePenceresi(hatirlatma: hatirlatma, onProfil: onProfil),
      ) ??
      false;

  @override
  State<EslesmePenceresi> createState() => _EslesmePenceresiState();
}

class _EslesmePenceresiState extends State<EslesmePenceresi> {
  final _t = TelSunucu.ornek;
  var _yol = EslesmeYolu.kamera;
  var _bugun = false;
  late final _eslesen = _t.eslesen;
  late int _ilk;
  Timer? _saat;

  @override
  void initState() {
    super.initState();
    _eslesen;
    unawaited(_t.agiYenile()); // açılan karekod bilgisayarın şu anki ağını taşısın
    _basla();
    _t.basarisiz.addListener(_denemeBitti);
    _t.addListener(_degisti);
  }

  @override
  void dispose() {
    _saat?.cancel();
    _t.basarisiz.removeListener(_denemeBitti);
    _t.removeListener(_degisti);
    super.dispose();
  }

  void _basla() {
    _ilk = _t.basarisiz.value;
    _saat?.cancel();
    _saat = Timer(EslesmePenceresi.bekleme, _sureDoldu);
  }

  void _sureDoldu() {
    // Onay penceresi açıksa telefon zaten ulaşmıştır; kod elinin altından değişmesin.
    final t = _t.talep.value;
    if (t != null && !t.bitti) {
      _saat = Timer(const Duration(seconds: 20), _sureDoldu);
    } else {
      _dus();
    }
  }

  void _denemeBitti() {
    if (_t.basarisiz.value - _ilk >= EslesmePenceresi.enCokDeneme) _dus();
  }

  void _dus() {
    if (mounted && _t.hazir && _yol == EslesmeYolu.kamera) setState(() => _yol = EslesmeYolu.kameraOlmadi);
  }

  void _degisti() {
    if (!mounted) return;
    if (_t.eslesen != _eslesen) {
      // Üstte onay penceresi olabilir: yalnızca bu pencere kapanır.
      final r = ModalRoute.of(context);
      if (r != null && r.isActive) Navigator.of(context).removeRoute(r);
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => EslesmeGorunumu(
    kamera: _t.hazir ? _t.karekod : '',
    uygulama: _t.hazir ? _t.eskiKarekod : '',
    yol: _yol,
    onYol: (y) => setState(() {
      _yol = y;
      if (y == EslesmeYolu.kamera) _basla();
    }),
    onProfil: () {
      Navigator.of(context).pop(_bugun);
      widget.onProfil();
    },
    onKapat: () => Navigator.of(context).pop(_bugun),
    bugunGosterme: widget.hatirlatma ? _bugun : null,
    onBugunGosterme: (v) => setState(() => _bugun = v),
  );
}

/// Pencerenin görünümü.
class EslesmeGorunumu extends StatelessWidget {
  const EslesmeGorunumu({
    super.key,
    required this.kamera,
    required this.uygulama,
    required this.yol,
    required this.onYol,
    required this.onProfil,
    required this.onKapat,
    this.bugunGosterme,
    this.onBugunGosterme,
  });

  /// Karekodların içeriği; profil eksikse boştur.
  final String kamera, uygulama;
  final EslesmeYolu yol;
  final ValueChanged<EslesmeYolu> onYol;
  final VoidCallback onProfil, onKapat;

  /// Boşsa kutu görünmez (pencereyi kullanıcı kendisi açtıysa).
  final bool? bugunGosterme;
  final ValueChanged<bool>? onBugunGosterme;

  @override
  Widget build(BuildContext context) {
    final dar = MediaQuery.sizeOf(context).width < 860;
    final uygulamadan = yol != EslesmeYolu.kamera;
    final olmadi = yol == EslesmeYolu.kameraOlmadi;
    final adimlar = uygulamadan
        ? ['tel.dus_adim1', 'tel.qr_alt', 'tel.dus_adim3']
        : ['tel.hat_adim1', 'tel.hat_adim2', 'tel.hat_adim3'];
    final yazi = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(colors: [Color(0xFFF4D27A), Color(0xFFE0A83A)]),
          ),
          child: Icon(
            uygulamadan ? Icons.phone_android_rounded : Icons.photo_camera_rounded,
            color: MR.lacivert,
            size: 28,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          L.t(olmadi ? 'tel.dus_baslik' : (bugunGosterme == null ? 'tel.qr_baslik' : 'tel.hat_baslik')),
          style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 10),
        Text(
          L.t(olmadi ? 'tel.dus_metin' : 'tel.hat_metin'),
          style: const TextStyle(color: MR.ikincil, fontSize: 14.5, height: 1.5),
        ),
        const SizedBox(height: 20),
        for (final (i, a) in adimlar.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: MR.altin, width: 1.5)),
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(color: MR.altinAcik, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(L.t(a), style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.35)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Icon(Icons.wifi_rounded, color: Color(0xFF6EE7B7), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                L.t('tel.hat_wifi'),
                style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 13, height: 1.35),
              ),
            ),
          ],
        ),
      ],
    );
    final boyut = dar ? 240.0 : 290.0;
    final kod = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: MR.altin, width: 2),
            color: const Color(0x14E9B94E),
          ),
          child:
              kamera.isEmpty
                  ? SizedBox(
                    width: boyut,
                    height: boyut,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.badge_outlined, color: MR.altinAcik, size: 54),
                          const SizedBox(height: 14),
                          Flexible(
                            child: SingleChildScrollView(
                              child: Text(
                                L.t('tel.qr_profil'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.45),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(onPressed: onProfil, child: Text(L.t('tel.hat_profil'))),
                        ],
                      ),
                    ),
                  )
                  : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Karekod(uygulamadan ? uygulama : kamera, key: ValueKey(uygulamadan), boyut: boyut),
                  ),
        ),
        const SizedBox(height: 8),
        if (kamera.isNotEmpty)
          SizedBox(
            width: boyut + 20,
            child: TextButton.icon(
              onPressed: () => onYol(uygulamadan ? EslesmeYolu.kamera : EslesmeYolu.uygulama),
              icon: Icon(uygulamadan ? Icons.photo_camera_outlined : Icons.phone_android_rounded, size: 18),
              label: Text(
                L.t(olmadi ? 'tel.dus_geri' : (uygulamadan ? 'tel.qr_s_kamera' : 'tel.qr_s_uygulama')),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: dar ? 440 : 800,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF16305A), Color(0xFF0A1A33)],
          ),
          border: Border.all(color: const Color(0x59E9B94E)),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 50, offset: Offset(0, 20))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(32, 32, 32, 20),
                child: dar
                    ? Column(children: [yazi, const SizedBox(height: 20), kod])
                    : Row(children: [Expanded(child: yazi), const SizedBox(width: 32), kod]),
              ),
            ),
            const Divider(height: 1, color: MR.cizgi),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 24, 14),
              child: Row(
                children: [
                  if (bugunGosterme != null)
                    Expanded(
                      child: CheckboxListTile(
                        value: bugunGosterme,
                        onChanged: (v) => onBugunGosterme?.call(v ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeColor: MR.altin,
                        checkColor: MR.lacivert,
                        title: Text(
                          L.t('tel.hat_bugun'),
                          style: const TextStyle(color: MR.ikincil, fontSize: 13.5),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  FilledButton(
                    onPressed: onKapat,
                    child: Text(L.t(bugunGosterme == null ? 'veri.kapat' : 'tel.hat_sonra')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
