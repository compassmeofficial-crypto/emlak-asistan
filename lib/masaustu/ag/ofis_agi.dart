
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../l10n.dart';
import '../../widgets.dart';
import '../ortak.dart';
import '../kurulum/sihirbaz.dart' show IstekPaneli;
import 'ag_kapi.dart';
import 'ag_motor.dart';
import 'ag_ortak.dart';
import 'ag_ui.dart';
import 'ofis_kodu.dart';
import 'ofis_ui.dart';

/// Profil › Ofis ağı: kip, kullanıcılar ve yetkiler, otomatik yedek, ofis günlüğü.
class OfisAgiEkrani extends StatelessWidget {
  const OfisAgiEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AgMotor>.value(
      value: AgMotor.ornek,
      child: Scaffold(
        backgroundColor: MR.zemin,
        appBar: AppBar(title: Text(L.t('ag.ofis_agi')), backgroundColor: MR.zemin),
        body: const Padding(padding: EdgeInsets.fromLTRB(24, 8, 24, 24), child: _Govde()),
      ),
    );
  }
}

class _Govde extends StatelessWidget {
  const _Govde();
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    if (m.ana) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 3, child: ListView(children: const [_Istekler(), _AnaDurum(), SizedBox(height: 14), _Kodlar(), SizedBox(height: 14), _Kullanicilar()])),
          const SizedBox(width: 14),
          Expanded(
            flex: 2,
            child: ListView(
              children: const [_OtoKilit(), SizedBox(height: 14), _Gunluk()],
            ),
          ),
        ],
      );
    }
    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 620,
        child: ListView(
          children: [
            const _Istekler(),
            if (m.bagliMod) const _BagliDurum() else const _TekDurum(),
            const SizedBox(height: 14),
            const _OtoKilit(),
          ],
        ),
      ),
    );
  }
}

class _AnaDurum extends StatelessWidget {
  const _AnaDurum();
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final cevrimici = m.kisiler.where((k) => k.cevrimici).length;
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(
            L.t('ag.ana_bilgisayar'),
            sag: Rozet(
              m.hata == 'port' ? L.t('ag.port_hata') : L.t('ag.calisiyor'),
              const Color(0x2E34D399),
              const Color(0xFF6EE7B7),
            ),
          ),
          FutureBuilder<List<String>>(
            future: m.yerelAdresler(),
            builder:
                (context, snap) => Text(
                  L.t('ag.ana_bilgi', {'ofis': m.ofisAd, 'ip': (snap.data ?? const []).join(', '), 'n': cevrimici}),
                  style: const TextStyle(color: MR.ikincil, fontSize: 13.5, height: 1.5),
                ),
          ),
          if (m.guvenlikKodu.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              L.t('ag.kod_goster', {'kod': '\u2066${m.guvenlikKodu}\u2069'}),
              style: const TextStyle(color: MR.altinAcik, fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CizgiDugme(
                L.t('ag.tek_basima_gec'),
                yukseklik: 36,
                onTap: () async {
                  if (await _onay(context, L.t('ag.tek_gec_onay'))) {
                    await m.tekKur();
                    await tepsiGuncelle();
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ofis koduyla gelen katılma istekleri.
class _Istekler extends StatelessWidget {
  const _Istekler();
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    if (!m.yonetici || m.istekler.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (final i in m.istekler)
          Padding(padding: const EdgeInsets.only(bottom: 14), child: IstekPaneli(istek: i, key: ValueKey(i.no))),
      ],
    );
  }
}

/// Ofis kodu her zaman görünür; yönetici kodu yalnızca oluşturulduğu an gösterilir.
class _Kodlar extends StatefulWidget {
  const _Kodlar();
  @override
  State<_Kodlar> createState() => _KodlarState();
}

class _KodlarState extends State<_Kodlar> {
  String? _yeni;

  Future<void> _yenile(String metin, Future<void> Function() is_) async {
    if (!await _onay(context, metin)) return;
    await is_();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Widget kod(String ad, String deger, String dugme, VoidCallback f, {bool kopyala = true}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 130, child: Text(ad, style: const TextStyle(color: MR.soluk, fontSize: 13.5))),
          Expanded(
            child: SelectableText(
              deger,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
              style: const TextStyle(color: MR.altinAcik, fontSize: 16.5, fontWeight: FontWeight.w800, letterSpacing: 1.2),
            ),
          ),
          if (kopyala)
            IconButton(
              tooltip: L.t('kur.kopyala'),
              icon: const Icon(Icons.copy_rounded, size: 18, color: MR.ikincil),
              onPressed: () => Clipboard.setData(ClipboardData(text: deger)),
            ),
          CizgiDugme(dugme, yukseklik: 34, onTap: f),
        ],
      ),
    );
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('kur.kodlar')),
          kod(
            L.t('kur.ofis_kodu'),
            OfisKodu.ofis(s),
            L.t('kur.yenile'),
            () => _yenile(L.t('kur.ofis_kod_yenile'), () => OfisKodu.ofisYenile(s)),
          ),
          kod(
            L.t('kur.yonetici_kodu'),
            _yeni ?? (OfisKodu.yoneticiVar(s) ? '••••-••••-••••' : '—'),
            L.t(OfisKodu.yoneticiVar(s) ? 'kur.yenile' : 'kur.kod_olustur'),
            () => _yenile(L.t('kur.yonetici_kod_yenile'), () async => _yeni = await OfisKodu.yoneticiYenile(s)),
            kopyala: _yeni != null,
          ),
          const SizedBox(height: 6),
          Text(L.t('kur.kod_not'), style: const TextStyle(color: MR.ikincil, fontSize: 13, height: 1.45)),
        ],
      ),
    );
  }
}

class _TekDurum extends StatelessWidget {
  const _TekDurum();
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('ag.tek_basima')),
          Text(L.t('ag.tek_bilgi'), style: const TextStyle(color: MR.ikincil, fontSize: 13.5, height: 1.5)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AltinDugme(
                L.t('ag.ana_yap'),
                yukseklik: 38,
                onTap: () async {
                  await m.anaKur();
                  await tepsiGuncelle();
                },
              ),
              CizgiDugme(
                L.t('ag.ofise_baglan'),
                yukseklik: 38,
                onTap: () async {
                  if (await _onay(context, L.t('ag.ofis_degistir_onay'))) {
                    if (context.mounted) await context.read<AppState>().setAyar('ag_mod', '');
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BagliDurum extends StatelessWidget {
  const _BagliDurum();
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(
            m.ofisAd,
            sag:
                m.bagli
                    ? Rozet(L.t('ag.bagli'), const Color(0x2E34D399), const Color(0xFF6EE7B7))
                    : Rozet(L.t('ag.cevrimdisi'), const Color(0x2EF59E0B), const Color(0xFFFDE68A)),
          ),
          Text(
            L.t('ag.bagli_bilgi', {'ad': m.benAd, 'rol': L.t('ag.rol_${m.rol}'), 'n': m.bekleyen}),
            style: const TextStyle(color: MR.ikincil, fontSize: 13.5, height: 1.5),
          ),
          if (m.hedef(m.ben, DateTime.now()) != null) ...[
            const SizedBox(height: 10),
            Text(
              L.t('ofis.hedefin'),
              style: const TextStyle(color: MR.altin, fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
            HedefSatiri(kullanici: m.ben),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AltinDugme(
                L.t('ag.simdi_esitle'),
                yukseklik: 38,
                onTap: () async {
                  await m.esitle();
                  if (context.mounted) snack(context, m.bagli ? L.t('ag.esitlendi') : L.t('ag.ulasilamadi'));
                },
              ),
              CizgiDugme(
                L.t('ag.ofisten_ayril'),
                yukseklik: 38,
                onTap: () async {
                  if (!await _onay(context, L.t('ag.ayril_onay'))) return;
                  await m.durdur();
                  if (context.mounted) await context.read<AppState>().setAyar('ag_mod', '');
                  await tepsiGuncelle();
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<bool> _onay(BuildContext context, String metin) async =>
    await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            content: Text(metin),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('giris.geri'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('ag.devam'))),
            ],
          ),
    ) ==
    true;

// ---------------- Kullanıcılar ve yetkiler ----------------

class _Kullanicilar extends StatefulWidget {
  const _Kullanicilar();
  @override
  State<_Kullanicilar> createState() => _KullanicilarState();
}

class _KullanicilarState extends State<_Kullanicilar> {
  String? _secili;

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final durum = {for (final k in m.kisiler) k.kullanici: k};
    return FutureBuilder<List<Map<String, Object?>>>(
      future: m.kullanicilar(),
      builder: (context, snap) {
        final l = snap.data ?? const [];
        final sec = l.where((r) => r['kullanici'] == _secili).firstOrNull;
        return Panel(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelBaslik(
                L.t('ag.kullanicilar'),
                sag: AltinDugme('+ ${L.t('ag.kullanici_ekle')}', yukseklik: 36, onTap: () => _ekle(context)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: m.dagitimAcik,
                activeThumbColor: MR.lacivert,
                activeTrackColor: MR.altin,
                title: Text(
                  L.t('ofis.dagit'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: Text(L.t('ofis.dagit_alt'), style: const TextStyle(color: MR.soluk, fontSize: 12)),
                onChanged: (v) async {
                  await m.dagitimAyarla(v);
                  await m.dagit();
                },
              ),
              for (final r in l)
                _KullaniciSatiri(
                  r: r,
                  durum: durum[r['kullanici']],
                  ben: r['kullanici'] == m.ben || r['rol'] == 'yonetici' && l.first == r,
                  secili: _secili == r['kullanici'],
                  onTap: () => setState(() => _secili = _secili == r['kullanici'] ? null : r['kullanici'] as String?),
                ),
              if (sec != null && sec != l.first) ...[
                const Divider(color: MR.cizgi, height: 28),
                _YetkiPaneli(key: ValueKey(sec['kullanici']), r: sec, onSilindi: () => setState(() => _secili = null)),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _ekle(BuildContext context) async {
    final ad = TextEditingController(), k = TextEditingController(), s = TextEditingController();
    const rol = 'danisman';
    final m = AgMotor.ornek;
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, _) => AlertDialog(
                  title: Text(L.t('ag.kullanici_ekle')),
                  content: SizedBox(
                    width: 380,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(controller: ad, decoration: InputDecoration(labelText: L.t('profile.ad_soyad'))),
                        TextField(controller: k, decoration: InputDecoration(labelText: L.t('giris.kullanici'))),
                        TextField(
                          controller: s,
                          obscureText: true,
                          decoration: InputDecoration(labelText: L.t('ag.ilk_sifre')),
                        ),
                        const SizedBox(height: 12),
                        // Ofiste tek yönetici vardır; yeni hesap danışman olur.
                        Text(L.t('kur.tek_yonetici'), style: const TextStyle(color: MR.soluk, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('giris.geri'))),
                    FilledButton(
                      onPressed: () async {
                        if (ad.text.trim().isEmpty || k.text.trim().isEmpty || s.text.length < 4) {
                          snack(ctx, L.t('ag.alanlari_doldur'));
                          return;
                        }
                        final r = await m.kullaniciEkle(k.text, ad.text, s.text, rol);
                        if (!ctx.mounted) return;
                        if (r != null) {
                          snack(ctx, L.t('ag.kullanici_var'));
                        } else {
                          Navigator.pop(ctx);
                        }
                      },
                      child: Text(L.t('ag.ekle')),
                    ),
                  ],
                ),
          ),
    );
    for (final c in [ad, k, s]) {
      c.dispose();
    }
  }
}

class _KullaniciSatiri extends StatelessWidget {
  const _KullaniciSatiri({
    required this.r,
    required this.durum,
    required this.ben,
    required this.secili,
    required this.onTap,
  });
  final Map<String, Object?> r;
  final AgKisi? durum;
  final bool ben, secili;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final k = r['kullanici'] as String? ?? '';
    final ad = (r['ad'] as String?)?.isNotEmpty == true ? r['ad'] as String : k;
    final rol = r['rol'] as String? ?? 'danisman';
    final acik = ben || durum?.cevrimici == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: secili ? const Color(0x1AE9B94E) : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: ben ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Avatar(ad, boyut: 34, anahtar: k),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      Text('@$k', style: const TextStyle(color: MR.soluk, fontSize: 12)),
                    ],
                  ),
                ),
                Rozet(L.t('ag.rol_$rol'), const Color(0x26E9B94E), MR.altinAcik),
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: Text(
                    acik ? '● ${L.t('ag.cevrimici')}' : '○ ${L.t('ag.cevrimdisi')}',
                    style: TextStyle(color: acik ? MR.yesil : MR.etiket, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(ben ? Icons.lock_outline_rounded : Icons.chevron_right_rounded, color: MR.soluk, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _YetkiPaneli extends StatefulWidget {
  const _YetkiPaneli({super.key, required this.r, required this.onSilindi});
  final Map<String, Object?> r;
  final VoidCallback onSilindi;
  @override
  State<_YetkiPaneli> createState() => _YetkiPaneliState();
}

class _YetkiPaneliState extends State<_YetkiPaneli> {
  late String _rol = widget.r['rol'] as String? ?? 'danisman';
  late Map<String, bool> _y = {...Yetki.rol(_rol), ...Yetki.coz(widget.r['yetkiler'] as String?)};

  String get _k => widget.r['kullanici'] as String? ?? '';

  @override
  Widget build(BuildContext context) {
    final m = AgMotor.ornek;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                L.t('ag.yetkiler_baslik', {'ad': m.ad(_k)}),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
            SegmentedButton<String>(
              segments: [for (final r in Yetki.roller) ButtonSegment(value: r, label: Text(L.t('ag.rol_$r')))],
              selected: {_rol},
              onSelectionChanged: (v) async {
                setState(() {
                  _rol = v.first;
                  _y = Yetki.rol(_rol);
                });
                await m.kullaniciGuncelle(_k, rol: _rol, yetkiler: _y);
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final y in Yetki.hepsi)
              SizedBox(
                width: 300,
                child: SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _y[y] == true,
                  activeThumbColor: MR.lacivert,
                  activeTrackColor: MR.altin,
                  title: Text(L.t('ag.yetki_$y'), style: const TextStyle(color: Colors.white, fontSize: 13)),
                  onChanged: (v) async {
                    setState(() => _y[y] = v);
                    await m.kullaniciGuncelle(_k, yetkiler: _y);
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            CizgiDugme(
              L.t('ag.sifre_sifirla'),
              yukseklik: 34,
              onTap: () async {
                final c = TextEditingController();
                final ok = await showDialog<bool>(
                  context: context,
                  builder:
                      (ctx) => AlertDialog(
                        title: Text(L.t('ag.sifre_sifirla')),
                        content: TextField(
                          controller: c,
                          obscureText: true,
                          decoration: InputDecoration(labelText: L.t('ag.yeni_sifre')),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('giris.geri'))),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, c.text.length >= 4),
                            child: Text(L.t('ag.kaydet')),
                          ),
                        ],
                      ),
                );
                if (ok == true) {
                  await m.sifreSifirla(_k, c.text);
                  if (context.mounted) snack(context, L.t('ag.sifre_degisti'));
                }
                c.dispose();
              },
            ),
            CizgiDugme(
              L.t('ag.kullanici_sil'),
              yukseklik: 34,
              onTap: () async {
                if (!await _onay(context, L.t('ag.sil_onay', {'ad': m.ad(_k)}))) return;
                await m.kullaniciSil(_k);
                widget.onSilindi();
              },
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------- Ofis günlüğü ----------------

class _Gunluk extends StatefulWidget {
  const _Gunluk();
  @override
  State<_Gunluk> createState() => _GunlukState();
}

class _GunlukState extends State<_Gunluk> {
  DateTime _gun = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final s = context.watch<AppState>();
    String kayitAdi(AgOlay o) => switch (o.tablo) {
      'mulk' => s.mulkById(o.kayit)?.baslik ?? '',
      'musteri' => s.musteriById(o.kayit)?.ad ?? '',
      _ => '',
    };
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(
            L.t('ag.ofis_gunlugu'),
            sag: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: () => setState(() => _gun = _gun.subtract(const Duration(days: 1))),
                  icon: const Icon(Icons.chevron_left_rounded, color: MR.soluk),
                ),
                Text(DateFormat('d MMM', L.intlYerel).format(_gun), style: const TextStyle(color: Colors.white)),
                IconButton(
                  onPressed: () => setState(() => _gun = _gun.add(const Duration(days: 1))),
                  icon: const Icon(Icons.chevron_right_rounded, color: MR.soluk),
                ),
              ],
            ),
          ),
          FutureBuilder<List<AgOlay>?>(
            future: m.gunluk(_gun),
            builder: (context, snap) {
              final l = snap.data ?? const <AgOlay>[];
              if (l.isEmpty) return SolukYazi(L.t('ag.gunluk_bos'));
              return Column(
                children: [for (final o in l) OlaySatiri(o, kayitAdi: kayitAdi(o).isEmpty ? null : kayitAdi(o))],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _OtoKilit extends StatelessWidget {
  const _OtoKilit();
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final dk = m.otoKilitDk;
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('ofis.oto_kilit')),
          Text(L.t('ofis.oto_kilit_alt'), style: const TextStyle(color: MR.ikincil, fontSize: 13)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final x in const [0, 5, 10, 15, 30])
                Cip(
                  x == 0 ? L.t('ofis.kapali') : L.t('ofis.n_dk', {'n': x}),
                  secili: dk == x,
                  onTap: () => m.otoKilitAyarla(x),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
