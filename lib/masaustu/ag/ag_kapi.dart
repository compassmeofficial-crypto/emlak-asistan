import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../gunluk.dart';
import '../../l10n.dart';
import '../../main.dart' show kSurumNo;
import '../giris.dart';
import 'ag_motor.dart';
import 'ag_pencere.dart';
import 'ag_ui.dart' show guvenlikKoduOnayi;
import '../tel/tel_sunucu.dart';

/// Windows açılışı: ilk kez ofis kipi seçilir (ana bilgisayar, ofise bağlan, tek başıma);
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
    if (mod.isEmpty) {
      return AgKurulumEkrani(onBaglandi: () => setState(() => _acik = true));
    }
    if (mod == 'bagli') {
      if (!_acik) return AgGirisEkrani(onAcildi: () => setState(() => _acik = true));
      return _MotorBaslatici(child: widget.child);
    }
    return GirisKapisi(child: _MotorBaslatici(child: widget.child));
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
  Widget build(BuildContext context) => widget.child;
}

/// Ofis kipindeyken pencere kapatılınca program tepside çalışmaya devam eder.
Future<void> tepsiGuncelle() async {
  if (AgMotor.ornek.ofis) {
    await AgPencere.tepsiKur(ac: L.t('ag.tepsi_ac'), cikis: L.t('ag.tepsi_cikis'), ipucu: 'Compass Pro');
  } else {
    await AgPencere.tepsiKaldir();
  }
}

// ---------------- İlk açılış ----------------

class AgKurulumEkrani extends StatefulWidget {
  const AgKurulumEkrani({super.key, required this.onBaglandi, this.pencere = false});
  final VoidCallback onBaglandi;

  /// Profil'den açıldıysa (kip değiştirme) üst bilgi kısa tutulur.
  final bool pencere;
  @override
  State<AgKurulumEkrani> createState() => _AgKurulumEkraniState();
}

class _AgKurulumEkraniState extends State<AgKurulumEkrani> {
  String _secim = 'ana';
  List<AgBulunan> _bulunan = [];
  bool _araniyor = false, _bekliyor = false;
  String? _seciliAdres;
  String? _hata;
  final _ip = TextEditingController();
  final _kullanici = TextEditingController();
  final _sifre = TextEditingController();
  bool _elle = false;

  /// Güvenlik kodu onaylanan adres ve kimliği (şifre yanlış yazılınca kod yeniden sorulmaz).
  (String, String)? _onayli;

  @override
  void initState() {
    super.initState();
    _ara();
  }

  @override
  void dispose() {
    for (final c in [_ip, _kullanici, _sifre]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _ara() async {
    setState(() => _araniyor = true);
    final l = await agAra();
    if (!mounted) return;
    setState(() {
      _bulunan = l;
      _araniyor = false;
      if (_seciliAdres == null && l.isNotEmpty) _seciliAdres = l.first.adres;
    });
  }

  Future<void> _devam() async {
    final s = context.read<AppState>();
    await s.setAyar('ag_mod', _secim);
  }

  Future<void> _baglan() async {
    var adres = _elle ? _ip.text.trim() : (_seciliAdres ?? '');
    if (adres.isEmpty) {
      setState(() => _hata = L.t('ag.ana_sec'));
      return;
    }
    if (!adres.contains(':')) adres = '$adres:47820';
    setState(() {
      _bekliyor = true;
      _hata = null;
    });
    if (_onayli?.$1 != adres) {
      final iz = await guvenlikKoduOnayi(context, adres);
      if (!mounted) return;
      if (iz == null || iz.isEmpty) {
        setState(() {
          _bekliyor = false;
          _hata = iz == null ? L.t('ag.ulasilamadi') : null;
        });
        return;
      }
      _onayli = (adres, iz);
    }
    final r = await AgMotor.ornek.baglan(adres, _kullanici.text.trim(), _sifre.text, iz: _onayli!.$2);
    if (!mounted) return;
    setState(() => _bekliyor = false);
    if (r == null) {
      await tepsiGuncelle();
      if (mounted && AgMotor.ornek.telefonAyrildi) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            content: Text(L.t('ag.katil_telefon')),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(L.t('masaustu.tamam')))],
          ),
        );
      }
      widget.onBaglandi();
    } else {
      setState(
        () => _hata = L.t(switch (r) {
          'hatali' => 'ag.hatali',
          'yedek' => 'ag.katil_yedek_hata',
          _ => 'ag.ulasilamadi',
        }),
      );
    }
  }

  Widget _secenek(String id, IconData ikon, String baslik, String alt) {
    final sec = _secim == id;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _secim = id),
        child: Container(
          constraints: const BoxConstraints(minHeight: 200),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: sec ? const Color(0xFFE9B94E) : Colors.white.withValues(alpha: 0.12), width: 1.5),
            color: sec ? const Color(0x1AE9B94E) : Colors.white.withValues(alpha: 0.03),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: sec ? const LinearGradient(colors: [Color(0xFFF6D88A), Color(0xFFE9B94E)]) : null,
                  color: sec ? null : Colors.white.withValues(alpha: 0.08),
                ),
                child: Icon(ikon, color: sec ? const Color(0xFF0B1F3A) : Colors.white),
              ),
              const SizedBox(height: 12),
              Text(baslik, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 6),
              Text(alt, style: const TextStyle(color: Color(0xFFB9C6DD), fontSize: 13, height: 1.4)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sol = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        girisUst(L.t('ag.kurulum_baslik'), L.t('ag.kurulum_alt')),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _secenek('ana', Icons.dns_rounded, L.t('ag.ana_bilgisayar'), L.t('ag.ana_aciklama')),
              const SizedBox(width: 12),
              _secenek('bagli', Icons.lan_rounded, L.t('ag.ofise_baglan'), L.t('ag.baglan_aciklama')),
              const SizedBox(width: 12),
              _secenek('tek', Icons.person_rounded, L.t('ag.tek_basima'), L.t('ag.tek_aciklama')),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0x1A60A5FA),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x4D60A5FA)),
          ),
          child: Text(L.t('ag.kurulum_not'), style: const TextStyle(color: Color(0xFFBFDBFE), fontSize: 12.5)),
        ),
        const SizedBox(height: 16),
        if (_secim != 'bagli') girisDugme(L.t('ag.devam'), _devam),
      ],
    );
    final sag = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                L.t('ag.ofise_baglan'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
            IconButton(
              tooltip: L.t('ag.yeniden_ara'),
              onPressed: _araniyor ? null : _ara,
              icon:
                  _araniyor
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh_rounded, color: Colors.white),
            ),
          ],
        ),
        Text(L.t('ag.bulunanlar'), style: const TextStyle(color: Color(0xFF8FA0BC), fontSize: 12.5)),
        const SizedBox(height: 10),
        if (_bulunan.isEmpty && !_araniyor)
          Text(L.t('ag.bulunamadi'), style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13)),
        for (final b in _bulunan)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap:
                  () => setState(() {
                    _seciliAdres = b.adres;
                    _elle = false;
                  }),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        !_elle && _seciliAdres == b.adres
                            ? const Color(0xFFE9B94E)
                            : Colors.white.withValues(alpha: 0.1),
                  ),
                  color: Colors.white.withValues(alpha: 0.03),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF34D399)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                          Text(
                            '${b.adres.split(':').first} · ${L.t('ag.n_bagli', {'n': b.kisi})}',
                            style: const TextStyle(color: Color(0xFF8FA0BC), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        TextButton(
          onPressed: () => setState(() => _elle = !_elle),
          child: Text(L.t('ag.ip_elle'), style: const TextStyle(color: Color(0xFFF6D88A))),
        ),
        if (_elle)
          TextField(
            controller: _ip,
            decoration: InputDecoration(labelText: L.t('ag.ip_adresi'), hintText: '192.168.1.20'),
          ),
        const SizedBox(height: 10),
        TextField(
          controller: _kullanici,
          decoration: InputDecoration(labelText: L.t('giris.kullanici'), prefixIcon: const Icon(Icons.person_outline)),
        ),
        const SizedBox(height: 10),
        SifreAlani(c: _sifre, etiket: L.t('giris.sifre'), onSubmitted: (_) => _baglan()),
        if (_hata != null) ...[
          const SizedBox(height: 10),
          Text(_hata!, style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 14),
        _bekliyor
            ? const Center(child: CircularProgressIndicator())
            : girisDugme(L.t('giris.giris'), _secim == 'bagli' ? _baglan : null),
        const SizedBox(height: 8),
        Text(
          L.t('ag.kullanici_notu'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF8FA0BC), fontSize: 12),
        ),
      ],
    );
    return GirisZemin(
      genislik: 1240,
      child: LayoutBuilder(
        builder: (context, k) {
          if (k.maxWidth < 900) return Column(children: [sol, const SizedBox(height: 24), sag]);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: sol),
              const SizedBox(width: 28),
              Container(width: 1, height: 560, color: Colors.white.withValues(alpha: 0.08)),
              const SizedBox(width: 28),
              Expanded(flex: 2, child: Opacity(opacity: _secim == 'bagli' ? 1 : 0.5, child: sag)),
            ],
          );
        },
      ),
    );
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
