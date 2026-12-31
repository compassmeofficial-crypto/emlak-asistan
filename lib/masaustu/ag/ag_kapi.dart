import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../gunluk.dart';
import '../../l10n.dart';
import '../../main.dart' show kSurumNo;
import '../../screens/acilis_ekrani.dart' show kTamAd;
import '../giris.dart';
import '../kurulum/sihirbaz.dart';
import 'ag_motor.dart';
import 'ag_pencere.dart';
import '../tel/tel_sunucu.dart';

/// Windows açılışı: ilk kez kurulum sihirbazı (yönetici, danışman, ana makine, tek başıma);
/// sonra kipe göre şifre kapısı ve ofis motoru.
class AgKapisi extends StatefulWidget {
  const AgKapisi({super.key, required this.child});
  final Widget child;
  @override
  State<AgKapisi> createState() => _AgKapisiState();
}

class _AgKapisiState extends State<AgKapisi> {
  bool _acik = false;

  @override
  void initState() {
    super.initState();
    AgMotor.ornek.hazirla(context.read<AppState>());
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final mod = s.ayar['ag_mod'] ?? '';
    if (mod.isEmpty || KurulumSihirbazi.suruyor) return KurulumSihirbazi(onBitti: () => setState(() => _acik = true));
    if (mod == 'bekliyor') return KatilmaBekleme(onBaglandi: () => setState(() => _acik = true));
    if (mod == 'bagli') {
      if (!_acik) return AgGirisEkrani(onAcildi: () => setState(() => _acik = true));
      return _MotorBaslatici(child: widget.child);
    }
    // Hesabı az önce sihirbazda açtıysa parola hemen yeniden sorulmaz.
    return GirisKapisi(acik: _acik && Giris.kurulu(s), child: _MotorBaslatici(child: widget.child));
  }
}

class _MotorBaslatici extends StatefulWidget {
  const _MotorBaslatici({required this.child});
  final Widget child;
  @override
  State<_MotorBaslatici> createState() => _MotorBaslaticiState();
}

class _MotorBaslaticiState extends State<_MotorBaslatici> {
  @override
  void initState() {
    super.initState();
    unawaited(_baslat());
  }

  Future<void> _baslat() async {
    final m = AgMotor.ornek;
    final s = context.read<AppState>();
    // Telefon eşleşmesi ofis ağından bağımsızdır: ağ hata verse de başlar.
    try {
      await m.baslat(s);
      await tepsiGuncelle();
    } catch (e) {
      Gunluk.yaz('OFİS AĞI başlatılamadı: $e');
    }
    await TelSunucu.ornek.baslat(s);
    await m.surumKontrol(kSurumNo);
  }

  @override
  Widget build(BuildContext context) => IstekKarti(child: widget.child);
}

/// Ofis kipindeyken pencere kapatılınca program tepside çalışmaya devam eder.
Future<void> tepsiGuncelle() async {
  if (AgMotor.ornek.ofis) {
    await AgPencere.tepsiKur(ac: L.t('ag.tepsi_ac'), cikis: L.t('ag.tepsi_cikis'), ipucu: kTamAd);
  } else {
    await AgPencere.tepsiKaldir();
  }
}

// ---------------- Bağlı bilgisayar: açılış şifresi ----------------

class AgGirisEkrani extends StatefulWidget {
  const AgGirisEkrani({super.key, required this.onAcildi});
  final VoidCallback onAcildi;
  @override
  State<AgGirisEkrani> createState() => _AgGirisEkraniState();
}

class _AgGirisEkraniState extends State<AgGirisEkrani> {
  final _sifre = TextEditingController();
  String? _hata;
  int _yanlis = 0;

  @override
  void dispose() {
    _sifre.dispose();
    super.dispose();
  }

  void _dene() {
    if (_yanlis >= 5) return;
    if (AgMotor.ornek.yerelSifreDogru(_sifre.text)) {
      widget.onAcildi();
      return;
    }
    _sifre.clear();
    _yanlis++;
    setState(() => _hata = _yanlis >= 5 ? L.t('giris.cok_deneme') : L.t('giris.yanlis', {'n': 5 - _yanlis}));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return GirisZemin(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          girisUst(
            L.t('giris.hosgeldin', {'ad': s.ayar['ag_ad'] ?? ''}),
            L.t('ag.giris_alt', {'ofis': s.ayar['ag_ofis_ad'] ?? ''}),
          ),
          SifreAlani(c: _sifre, etiket: L.t('giris.sifre'), autofocus: true, onSubmitted: (_) => _dene()),
          if (_hata != null) ...[
            const SizedBox(height: 10),
            Text(_hata!, style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 18),
          girisDugme(L.t('giris.giris'), _yanlis >= 5 ? null : _dene),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder:
                    (ctx) => AlertDialog(
                      content: Text(L.t('ag.ofis_degistir_onay')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('giris.geri'))),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('ag.devam'))),
                      ],
                    ),
              );
              if (ok == true) await s.setAyar('ag_mod', '');
            },
            child: Text(L.t('ag.ofis_degistir'), style: const TextStyle(color: Color(0xFFF6D88A))),
          ),
        ],
      ),
    );
  }
}
