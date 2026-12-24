import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import '../../foto.dart';
import '../../l10n.dart';
import 'asistan_aletler.dart';
import 'ilan_cek.dart';

/// İlan sayfasını açıp okuyan taraf (testte sahtesi konur).
abstract class IlanSayfasi {
  Future<void> ac(Uri u);

  /// [ilanSayfaBetigi] sonucu; sayfa henüz hazır değilse null.
  Future<Map<String, dynamic>?> oku();
  Widget gorunum();
  Future<void> kapat();
}

class WebviewIlanSayfasi implements IlanSayfasi {
  final _c = WebviewController();
  bool _hazir = false;
  LoadingState _durum = LoadingState.none;
  StreamSubscription<LoadingState>? _dinle;

  @override
  Future<void> ac(Uri u) async {
    if (!_hazir) {
      await _c.initialize();
      _hazir = true;
      _dinle = _c.loadingState.listen((s) => _durum = s);
    }
    _durum = LoadingState.loading;
    await _c.loadUrl('$u');
  }

  @override
  Future<Map<String, dynamic>?> oku() async {
    if (!_hazir || _durum == LoadingState.loading) return null;
    final r = await _c.executeScript(ilanSayfaBetigi);
    return r is Map ? Map<String, dynamic>.from(r) : null;
  }

  @override
  Widget gorunum() => _hazir ? Webview(_c) : const Center(child: CircularProgressIndicator());

  @override
  Future<void> kapat() async {
    await _dinle?.cancel();
    if (_hazir) await _c.dispose();
  }
}

/// "Webden ekle": link ister, sayfayı küçük pencerede açar, ilan okunur okunmaz resim ve videolarıyla
/// döner. Vazgeçilirse null.
Future<IlanAktarimi?> webdenEkle(BuildContext context, {IlanSayfasi? sayfa, Uri? link}) => showDialog<IlanAktarimi>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _WebdenEkle(sayfa ?? WebviewIlanSayfasi(), link),
);

class _WebdenEkle extends StatefulWidget {
  const _WebdenEkle(this.sayfa, this.link);
  final IlanSayfasi sayfa;

  /// Asistana yapıştırılan link: pencere açılınca kendiliğinden okunur.
  final Uri? link;

  @override
  State<_WebdenEkle> createState() => _WebdenEkleState();
}

class _WebdenEkleState extends State<_WebdenEkle> {
  final _link = TextEditingController();
  Timer? _bak;
  bool _acildi = false, _okuyor = false, _iniyor = false, _kapandi = false;
  String _durum = '';
  int _oncekiMedya = -1, _onceki = 0;

  @override
  void initState() {
    super.initState();
    if (widget.link == null) {
      unawaited(_panodan());
    } else {
      _link.text = '${widget.link}';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_getir());
      });
    }
  }

  @override
  void dispose() {
    _kapandi = true;
    _bak?.cancel();
    _link.dispose();
    unawaited(widget.sayfa.kapat());
    super.dispose();
  }

  /// Panoda link varsa hazır gelsin.
  Future<void> _panodan() async {
    try {
      final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
      if (!mounted || _link.text.isNotEmpty || !RegExp(r'^https?://\S+$').hasMatch(t)) return;
      _link.text = t;
      _link.selection = TextSelection(baseOffset: 0, extentOffset: t.length);
    } catch (_) {}
  }

  /// Yapıştırılan link için düğmeye basmak gerekmez.
  void _degisti(String s) {
    final yapistirildi = s.length - _onceki > 10;
    _onceki = s.length;
    if (yapistirildi && RegExp(r'^\s*https?://\S+\.\S+\s*$').hasMatch(s)) unawaited(_getir());
  }

  Future<void> _getir() async {
    if (_iniyor) return;
    // WhatsApp'tan kopyalanan "şuna bak https://…" gibi yazıların içindeki link de alınır.
    final s = RegExp(r'https?://\S+').stringMatch(_link.text) ?? _link.text.trim();
    final u = s.contains(' ') ? null : asistanWebAdresi(s, '');
    if (u == null) {
      setState(() => _durum = L.t('ilan.link_gecersiz'));
      return;
    }
    _bak?.cancel();
    _oncekiMedya = -1;
    setState(() {
      _acildi = true;
      _durum = L.t('ilan.sayfa_bekleniyor');
    });
    try {
      await widget.sayfa.ac(u);
    } catch (_) {
      if (mounted) setState(() => _durum = L.t('asistan.tarayici_acilamadi'));
      return;
    }
    if (!mounted) return;
    setState(() {});
    _bak = Timer.periodic(const Duration(seconds: 1), (_) => _oku());
  }

  /// Sayfa ilan olana kadar saniyede bir bakar (robot kontrolünü kullanıcı geçerken bekler).
  /// Resim sayısı iki bakışta aynıysa sayfa tamamlanmış sayılır.
  Future<void> _oku() async {
    if (_okuyor || _iniyor) return;
    _okuyor = true;
    try {
      final v = await widget.sayfa.oku();
      final a = v == null ? null : ilanAktarimi(v);
      if (a == null || !mounted) return;
      if (a.medyaSayisi != _oncekiMedya) {
        _oncekiMedya = a.medyaSayisi;
        return;
      }
      _iniyor = true;
      _bak?.cancel();
      await _indir(a);
    } catch (_) {
      // Sayfa değişirken okunamayabilir; bir sonraki bakışta yeniden denenir.
    } finally {
      _okuyor = false;
    }
  }

  Future<void> _indir(IlanAktarimi a) async {
    void yaz(int i) {
      if (mounted) setState(() => _durum = L.t('ilan.resim_aliniyor', {'i': i, 'n': a.medyaSayisi}));
    }

    yaz(0);
    await ilanMedyasiniIndir(a, ilerleme: yaz);
    if (_kapandi || !mounted) {
      await FotoDeposu.silHepsini([...a.fotoAdlari, ...a.videoAdlari]);
      return;
    }
    Navigator.of(context).pop(a);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(L.t('ilan.webden_ekle')),
      content: SizedBox(
        width: 900,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('webden-link'),
                    controller: _link,
                    autofocus: true,
                    enabled: !_iniyor,
                    onChanged: _degisti,
                    onSubmitted: (_) => _getir(),
                    decoration: InputDecoration(hintText: L.t('ilan.link_ipucu'), prefixIcon: const Icon(Icons.link_rounded)),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(onPressed: _iniyor ? null : _getir, child: Text(L.t('ilan.getir'))),
              ],
            ),
            if (_durum.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_durum),
            ],
            if (_iniyor) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
            if (_acildi && !_iniyor) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: (MediaQuery.sizeOf(context).height - 360).clamp(160, 560),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: widget.sayfa.gorunum()),
              ),
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(L.t('tel.vazgec')))],
    );
  }
}
