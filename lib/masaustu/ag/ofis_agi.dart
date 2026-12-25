import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../l10n.dart';
import '../../widgets.dart';
import '../ortak.dart';
import 'ag_kapi.dart';
import 'ag_motor.dart';
import 'ag_ortak.dart';
import 'ag_ui.dart';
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
          Expanded(flex: 3, child: ListView(children: const [_AnaDurum(), SizedBox(height: 14), _Kullanicilar()])),
          const SizedBox(width: 14),
          Expanded(
            flex: 2,
            child: ListView(
              children: const [_OtoYedek(), SizedBox(height: 14), _OtoKilit(), SizedBox(height: 14), _Gunluk()],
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
            if (m.bagliMod) const _BagliDurum() else const _TekDurum(),
            if (!m.bagliMod) ...[const SizedBox(height: 14), const _OtoYedek()],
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
    var rol = 'danisman';
    final m = AgMotor.ornek;
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, yenile) => AlertDialog(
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
                        SegmentedButton<String>(
                          segments: [
                            for (final r in Yetki.roller) ButtonSegment(value: r, label: Text(L.t('ag.rol_$r'))),
                          ],
                          selected: {rol},
                          onSelectionChanged: (v) => yenile(() => rol = v.first),
                        ),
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

// ---------------- Otomatik yedek ----------------

class _OtoYedek extends StatelessWidget {
  const _OtoYedek();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = context.watch<AgMotor>();
    final acik = m.otoYedekAcik;
    final saat = m.otoYedekSaat;
    final klasor = s.ayar['oto_yedek_klasor'] ?? '';
    final son = (s.ayar['oto_yedek_son'] ?? '').split('|');
    final sonZaman = DateTime.tryParse(son.first);
    final gunler = [for (var i = 1; i <= 7; i++) DateFormat('EEE', L.intlYerel).format(DateTime(2026, 1, 4 + i))];
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(
            L.t('ag.oto_yedek'),
            sag: Switch(
              value: acik,
              activeThumbColor: MR.lacivert,
              activeTrackColor: MR.altin,
              onChanged: (v) => s.setAyar('oto_yedek', v ? '1' : '0'),
            ),
          ),
          Text(L.t('ag.oto_yedek_hafta_alt'), style: const TextStyle(color: MR.ikincil, fontSize: 13)),
          const SizedBox(height: 12),
          Opacity(
            opacity: acik ? 1 : 0.5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 1; i <= 7; i++)
                      Cip(gunler[i - 1], secili: m.otoYedekGun == i, onTap: () => s.setAyar('oto_yedek_gun', '$i')),
                  ],
                ),
                const SizedBox(height: 6),
                _Satir(L.t('ag.yedek_saati'), saat, () async {
                  final p = saat.split(':');
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 23, minute: int.tryParse(p.last) ?? 0),
                  );
                  if (t != null) {
                    await s.setAyar(
                      'oto_yedek_saat',
                      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
                    );
                  }
                }),
                _Satir(L.t('ag.klasor'), klasor.isEmpty ? L.t('ag.varsayilan_klasor') : klasor, () async {
                  final d = await FilePicker.platform.getDirectoryPath();
                  if (d != null) await s.setAyar('oto_yedek_klasor', d);
                }),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SolukYazi(
            sonZaman == null
                ? L.t('masaustu.yedek_yok')
                : L.t('ag.son_oto_yedek', {
                  't': DateFormat('dd.MM.yyyy HH:mm', L.intlYerel).format(sonZaman),
                  'b': boyutMetni(int.tryParse(son.length > 1 ? son[1] : '') ?? 0),
                }),
            boyut: 12,
          ),
          if (m.yedekHata != null) ...[const SizedBox(height: 8), YedekUyarisi(motor: m, kisa: true)],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: CizgiDugme(
              L.t('ag.simdi_yedek_al'),
              yukseklik: 34,
              onTap: () async {
                final ok = await m.otoYedekKontrol(zorla: true);
                if (context.mounted) snack(context, ok ? L.t('ag.yedek_alindi') : L.t('ag.yedek_alinamadi'));
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Satir extends StatelessWidget {
  const _Satir(this.etiket, this.deger, this.onTap);
  final String etiket, deger;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        children: [
          Expanded(child: Text(etiket, style: const TextStyle(color: MR.soluk, fontSize: 13))),
          Flexible(
            child: Text(
              deger,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.edit_outlined, size: 16, color: MR.altin),
        ],
      ),
    ),
  );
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
