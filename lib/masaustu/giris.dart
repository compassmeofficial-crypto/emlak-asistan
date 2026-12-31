import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../theme.dart' show Yazi;
import 'ag/ofis_kodu.dart';

/// Windows girişi: ilk açılışta kullanıcı adı, şifre ve gizli soru belirlenir; sonraki her
/// açılışta şifre sorulur. Şifre ve cevap düz yazı olarak değil, tuzlu özet olarak saklanır.
class Giris {
  static const sorular = ['giris.s1', 'giris.s2', 'giris.s3', 'giris.s4', 'giris.s5'];

  static String tuzUret() {
    final r = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  /// Tuzlu, 20.000 kez tekrarlanan SHA-256 özeti (kaba kuvvetle denemeyi yavaşlatır).
  static String ozet(String metin, String tuz) {
    List<int> b = utf8.encode('$tuz|$metin');
    for (var i = 0; i < 20000; i++) {
      b = sha256.convert(b).bytes;
    }
    return base64Url.encode(b);
  }

  /// Cevap büyük/küçük harf ve boşluktan bağımsız karşılaştırılır.
  static String cevapDuz(String c) =>
      c.trim().replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static bool kurulu(AppState s) => (s.ayar['giris_ozet'] ?? '').isNotEmpty;

  static Future<void> sifreKaydet(AppState s, String sifre) async {
    final tuz = tuzUret();
    await s.setAyar('giris_tuz', tuz);
    await s.setAyar('giris_ozet', ozet(sifre, tuz));
  }

  static bool sifreDogru(AppState s, String sifre) => ozet(sifre, s.ayar['giris_tuz'] ?? '') == s.ayar['giris_ozet'];

  static bool cevapDogru(AppState s, String cevap) =>
      ozet(cevapDuz(cevap), s.ayar['giris_tuz2'] ?? '') == s.ayar['giris_cevap'];
}

/// Uygulamanın önündeki kapı: hesap yoksa oluşturma, varsa şifre ekranı; doğruysa [child].
class GirisKapisi extends StatefulWidget {
  const GirisKapisi({super.key, required this.child, this.acik = false});
  final Widget child;

  /// Parola az önce belirlendi, şimdi sorulmaz.
  final bool acik;

  @override
  State<GirisKapisi> createState() => _GirisKapisiState();
}

class _GirisKapisiState extends State<GirisKapisi> {
  late bool _acik = widget.acik;

  @override
  Widget build(BuildContext context) {
    if (_acik) return widget.child;
    final s = context.watch<AppState>();
    final ac = () => setState(() => _acik = true);
    return Giris.kurulu(s) ? _Kilit(onAcildi: ac) : _HesapOlustur(onBitti: ac);
  }
}

// ---- Ortak görünüm ----

class GirisZemin extends StatelessWidget {
  const GirisZemin({super.key, required this.child, this.genislik = 440});
  final Widget child;
  final double genislik;

  @override
  Widget build(BuildContext context) {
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: genislik),
              child: Container(
                padding: const EdgeInsets.fromLTRB(28, 26, 28, 24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0F2444), Color(0xFF0B1C36)],
                  ),
                  border: Border.all(color: const Color(0x66E9B94E)),
                  boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 40, offset: Offset(0, 16))],
                ),
                child: Theme(
                  data: ThemeData.dark(useMaterial3: true).copyWith(
                    colorScheme: const ColorScheme.dark(primary: Color(0xFFE9B94E)),
                    inputDecorationTheme: InputDecorationTheme(
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE9B94E), width: 1.6),
                      ),
                    ),
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget girisUst(String baslik, String alt) => Column(
  children: [
    Image.asset('assets/logo/amblem_ikon.png', height: 96),
    const SizedBox(height: 10),
    ShaderMask(
      shaderCallback:
          (r) => const LinearGradient(
            colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A)],
          ).createShader(r),
      blendMode: BlendMode.srcIn,
      child: const Text(
        'COMPASS PRO',
        style: TextStyle(fontFamily: 'DejaVuSerif', fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 2),
      ),
    ),
    const SizedBox(height: 14),
    Text(
      baslik,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
    ),
    const SizedBox(height: 4),
    Text(alt, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF9FB0CC), fontSize: 13.5)),
    const SizedBox(height: 18),
  ],
);

Widget girisDugme(String yazi, VoidCallback? onTap) => SizedBox(
  height: 48,
  child: FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFFE9B94E),
      foregroundColor: const Color(0xFF0B1F3A),
      textStyle: const TextStyle(fontFamily: Yazi.sans, fontWeight: FontWeight.w800, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    onPressed: onTap,
    child: Text(yazi),
  ),
);

class SifreAlani extends StatefulWidget {
  const SifreAlani({
    super.key,
    required this.c,
    required this.etiket,
    this.validator,
    this.onSubmitted,
    this.autofocus = false,
  });
  final TextEditingController c;
  final String etiket;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  State<SifreAlani> createState() => _SifreAlaniState();
}

class _SifreAlaniState extends State<SifreAlani> {
  bool _gizli = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.c,
      obscureText: _gizli,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      autofocus: widget.autofocus,
      validator: widget.validator,
      onFieldSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.etiket,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          tooltip: L.t('giris.goster'),
          icon: Icon(_gizli ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _gizli = !_gizli),
        ),
      ),
    );
  }
}

String? _bosOlmasin(String? v) => (v ?? '').trim().isEmpty ? L.t('giris.bos') : null;
String? _sifreKurali(String? v) => (v ?? '').length < 6 ? L.t('giris.kisa') : null;

// ---- İlk açılış: hesap oluştur ----

class _HesapOlustur extends StatefulWidget {
  const _HesapOlustur({required this.onBitti});
  final VoidCallback onBitti;

  @override
  State<_HesapOlustur> createState() => _HesapOlusturState();
}

class _HesapOlusturState extends State<_HesapOlustur> {
  final _form = GlobalKey<FormState>();
  final _ad = TextEditingController();
  final _sifre = TextEditingController();
  final _tekrar = TextEditingController();
  final _cevap = TextEditingController();
  String _soru = Giris.sorular.first;
  bool _isleniyor = false;

  @override
  void dispose() {
    for (final c in [_ad, _sifre, _tekrar, _cevap]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _isleniyor = true);
    final s = context.read<AppState>();
    final tuz2 = Giris.tuzUret();
    await s.setAyar('giris_kullanici', _ad.text.trim());
    await s.setAyar('giris_soru', _soru);
    await s.setAyar('giris_tuz2', tuz2);
    await s.setAyar('giris_cevap', Giris.ozet(Giris.cevapDuz(_cevap.text), tuz2));
    // Profildeki ad boşsa kullanıcı adıyla doldurulur (selamda görünsün).
    if (s.adSoyad.trim().isEmpty) await s.setAyar('ad', _ad.text.trim());
    await Giris.sifreKaydet(s, _sifre.text); // en son: yarıda kalırsa hesap kurulmamış sayılır
    if (mounted) widget.onBitti();
  }

  @override
  Widget build(BuildContext context) {
    return GirisZemin(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            girisUst(L.t('giris.olustur_baslik'), L.t('giris.olustur_alt')),
            TextFormField(
              controller: _ad,
              autofocus: true,
              validator: _bosOlmasin,
              decoration: InputDecoration(
                labelText: L.t('giris.kullanici'),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            SifreAlani(c: _sifre, etiket: L.t('giris.sifre'), validator: _sifreKurali),
            const SizedBox(height: 12),
            SifreAlani(
              c: _tekrar,
              etiket: L.t('giris.sifre_tekrar'),
              validator: (v) => v != _sifre.text ? L.t('giris.eslesmiyor') : null,
            ),
            const SizedBox(height: 18),
            Text(L.t('giris.soru_aciklama'), style: const TextStyle(color: Color(0xFF9FB0CC), fontSize: 12.5)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _soru,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: L.t('giris.soru'),
                prefixIcon: const Icon(Icons.help_outline_rounded),
              ),
              items: [for (final k in Giris.sorular) DropdownMenuItem(value: k, child: Text(L.t(k)))],
              onChanged: (v) => setState(() => _soru = v ?? _soru),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _cevap,
              validator: _bosOlmasin,
              decoration: InputDecoration(labelText: L.t('giris.cevap'), prefixIcon: const Icon(Icons.key_outlined)),
              onFieldSubmitted: (_) => _kaydet(),
            ),
            const SizedBox(height: 20),
            girisDugme(L.t('giris.olustur'), _isleniyor ? null : _kaydet),
          ],
        ),
      ),
    );
  }
}

// ---- Her açılış: şifre ----

class _Kilit extends StatefulWidget {
  const _Kilit({required this.onAcildi});
  final VoidCallback onAcildi;

  @override
  State<_Kilit> createState() => _KilitState();
}

class _KilitState extends State<_Kilit> {
  static const _hak = 5;
  static const _bekleme = 30;
  final _sifre = TextEditingController();
  int _yanlis = 0;
  int _kalanSn = 0;
  String? _hata;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _sifre.dispose();
    super.dispose();
  }

  void _dene() {
    if (_kalanSn > 0) return;
    final s = context.read<AppState>();
    if (Giris.sifreDogru(s, _sifre.text)) {
      widget.onAcildi();
      return;
    }
    _sifre.clear();
    _yanlis++;
    if (_yanlis >= _hak) {
      _yanlis = 0;
      _kalanSn = _bekleme;
      _t?.cancel();
      _t = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() {
          _kalanSn--;
          if (_kalanSn <= 0) {
            t.cancel();
            _hata = null;
          } else {
            _hata = L.t('giris.bekle', {'n': _kalanSn});
          }
        });
      });
      setState(() => _hata = L.t('giris.bekle', {'n': _kalanSn}));
    } else {
      setState(() => _hata = L.t('giris.yanlis', {'n': _hak - _yanlis}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return GirisZemin(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          girisUst(L.t('giris.hosgeldin', {'ad': s.ayar['giris_kullanici'] ?? ''}), L.t('giris.kilit_alt')),
          SifreAlani(c: _sifre, etiket: L.t('giris.sifre'), autofocus: true, onSubmitted: (_) => _dene()),
          if (_hata != null) ...[
            const SizedBox(height: 10),
            Text(_hata!, style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 18),
          girisDugme(L.t('giris.giris'), _kalanSn > 0 ? null : _dene),
          const SizedBox(height: 8),
          TextButton(
            onPressed:
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder:
                        (_) => _Sifirla(
                          onBitti: () {
                            Navigator.of(context).pop();
                            widget.onAcildi();
                          },
                        ),
                  ),
                ),
            child: Text(L.t('giris.unuttum'), style: const TextStyle(color: Color(0xFFF6D88A))),
          ),
        ],
      ),
    );
  }
}

// ---- Şifremi unuttum: gizli soru ----

class _Sifirla extends StatefulWidget {
  const _Sifirla({required this.onBitti});
  final VoidCallback onBitti;

  @override
  State<_Sifirla> createState() => _SifirlaState();
}

class _SifirlaState extends State<_Sifirla> {
  static bool _soruVar(AppState s) => (s.ayar['giris_cevap'] ?? '').isNotEmpty;
  final _form = GlobalKey<FormState>();
  final _cevap = TextEditingController();
  final _sifre = TextEditingController();
  final _tekrar = TextEditingController();
  int _yanlis = 0;
  String? _hata;

  @override
  void dispose() {
    for (final c in [_cevap, _sifre, _tekrar]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (!_form.currentState!.validate()) return;
    final s = context.read<AppState>();
    if (_yanlis >= 5) return;
    if (!(_soruVar(s) && Giris.cevapDogru(s, _cevap.text)) && !OfisKodu.yoneticiDogru(s, _cevap.text)) {
      setState(() {
        _yanlis++;
        _hata = _yanlis >= 5 ? L.t('giris.cok_deneme') : L.t('giris.cevap_yanlis');
      });
      return;
    }
    await Giris.sifreKaydet(s, _sifre.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(L.t('giris.sifirlandi'))));
    widget.onBitti();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return GirisZemin(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            girisUst(L.t('giris.sifirla_baslik'), 
              L.t(_soruVar(s) ? s.ayar['giris_soru'] ?? Giris.sorular.first : 'kur.kodla_sifirla'),
            ),
            TextFormField(
              controller: _cevap,
              autofocus: true,
              validator: _bosOlmasin,
              decoration: InputDecoration(
                labelText: L.t(_soruVar(s) ? 'giris.cevap' : 'kur.yonetici_kodu'),
                helperText: _soruVar(s) && OfisKodu.yoneticiVar(s) ? L.t('kur.kodla_sifirla') : null,
                prefixIcon: const Icon(Icons.key_outlined),
              ),
            ),
            const SizedBox(height: 12),
            SifreAlani(c: _sifre, etiket: L.t('giris.yeni_sifre'), validator: _sifreKurali),
            const SizedBox(height: 12),
            SifreAlani(
              c: _tekrar,
              etiket: L.t('giris.sifre_tekrar'),
              validator: (v) => v != _sifre.text ? L.t('giris.eslesmiyor') : null,
              onSubmitted: (_) => _kaydet(),
            ),
            if (_hata != null) ...[
              const SizedBox(height: 10),
              Text(_hata!, style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 18),
            girisDugme(L.t('giris.sifirla'), _yanlis >= 5 ? null : _kaydet),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(L.t('giris.geri'), style: const TextStyle(color: Color(0xFF9FB0CC))),
            ),
          ],
        ),
      ),
    );
  }
}
