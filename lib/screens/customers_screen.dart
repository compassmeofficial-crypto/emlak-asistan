import 'dart:convert';
import 'toplu_mesaj_screen.dart';
import '../form_koruma.dart';
import '../l10n.dart';
import '../filigran.dart';
import '../foto_baslik.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../geri_bildirim.dart';
import '../matching.dart';
import '../models.dart';
import '../musteri_sunum.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import '../kesif.dart';
import '../tutar.dart';
import 'paywall.dart';
import 'portfolio_screen.dart';

Map<String, String> get _aktiviteTurleri => {
  'arama': L.t('customers.arama'),
  'gosterim': L.t('customers.gosterim'),
  'teklif': L.t('customers.teklif'),
  'not': L.t('customers.not'),
};

String _numText(double? v) => (v == null || v == 0)
    ? ''
    : tutarYaz(v);

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _asama = 'hepsi';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = _query.trim();
    final list = s.musteriler.where((m) {
      if (_asama != 'hepsi' && m.asama != _asama) return false;
      if (q.isEmpty) return true;
      return trContains('${m.ad} ${m.telefon}', q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: Text(L.t('customers.musteriler')), actions: [
        IconButton(
          tooltip: L.t('toplu.baslik'),
          icon: const Icon(Icons.forum_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TopluMesajScreen())),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const MusteriFormScreen())),
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(L.t('customers.musteri_ekle')),
      ),
      body: Column(
        children: [
          FotoBaslik(
            foto: 'photo-1741156386380-0236c72eb6f9',
            metin: L.t('customers.her_gorusme_her_randevu_kayit'),
            simge: Icons.groups_rounded,
            renk: Color(0xFF7B5CE0),
            renk2: Color(0xFFA98BFF),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: L.t('customers.ad_veya_telefon_ara'),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                for (final e in {'hepsi': L.t('customers.hepsi'), ...asamalar}.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _asama == e.key,
                      onSelected: (_) => setState(() => _asama = e.key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? BosEkran(L.t(s.musteriler.isEmpty ? 'customers.henuz_musteri_yok_sag_alttaki' : 'arama.sonuc_yok'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final m = list[i];
                      return Kart(
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => MusteriDetailScreen(id: m.id!))),
                        child: Row(
                          children: [
                            Avatar(m.ad),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.ad,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16)),
                                  const SizedBox(height: 2),
                                  Text(
                                      '${musteriTurleri[m.tur]}'
                                      '${m.telefon.isEmpty ? '' : ' · ${L.numara(m.telefon)}'}',
                                      style: TextStyle(
                                          color: Renk.soluk, fontSize: 13)),
                                ],
                              ),
                            ),
                            Hap(asamalar[m.asama] ?? m.asama,
                                ton: m.asama == 'pazarlik'
                                    ? HapTonu.dolu
                                    : HapTonu.lacivert),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class MusteriDetailScreen extends StatefulWidget {
  const MusteriDetailScreen({super.key, required this.id});
  final int id;

  @override
  State<MusteriDetailScreen> createState() => _MusteriDetailScreenState();
}

class _MusteriDetailScreenState extends State<MusteriDetailScreen> {
  late Future<List<Aktivite>> _aktiviteler;

  @override
  void initState() {
    super.initState();
    _aktiviteler = context.read<AppState>().aktiviteOf(widget.id);
  }

  Future<void> _addAktivite(AppState s) async {
    var tur = 'not';
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(L.t('customers.aktivite_ekle')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChipSelect(
                  label: L.t('customers.tur'),
                  options: _aktiviteTurleri,
                  value: tur,
                  onChanged: (v) => setLocal(() => tur = v)),
              TextField(
                controller: text,
                maxLines: 3,
                decoration: InputDecoration(
                    labelText: L.t('customers.not'), border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(L.t('customers.vazgec'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(L.t('customers.ekle'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (!mounted) return;
    await kaydetVeyaUyar(context, () => s.addAktivite(
        Aktivite(musteriId: widget.id, tur: tur, not: text.text.trim())));
    if (mounted) {
      final yeni = context.read<AppState>().aktiviteOf(widget.id);
      setState(() {
        _aktiviteler = yeni;
      });
    }
  }

  Future<void> _addHatirlatici(AppState s) async {
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.t('customers.hatirlatici')),
        content: TextField(
          controller: text,
          decoration: InputDecoration(
              labelText: L.t('customers.ne_yapilacak'), border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(L.t('customers.vazgec'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(L.t('customers.devam'))),
        ],
      ),
    );
    if (ok != true || text.text.trim().isEmpty || !mounted) return;
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
    if (t == null) return;
    if (!mounted) return;
    await kaydetVeyaUyar(
        context,
        () => s.saveHatirlatici(Hatirlatici(
              musteriId: widget.id,
              zaman: DateTime(d.year, d.month, d.day, t.hour, t.minute),
              metin: text.text.trim(),
            )));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = s.musteriById(widget.id);
    final gosterimler = [
      for (final r in s.randevular)
        if (r.musteriId == widget.id && r.tur == 'gosterim') r
    ]..sort((a, b) => b.baslangic.compareTo(a.baslangic));
    if (m == null) {
      return Scaffold(
          appBar: AppBar(), body: Center(child: Text(L.t('customers.kayit_bulunamadi'))));
    }
    final talepler = s.taleplerOf(widget.id);
    final matches = s.eslesmelerMusteri(widget.id);
    final hatirlaticilar = s.hatirlaticilar
        .where((h) => h.musteriId == widget.id && !h.yapildi)
        .toList();
    final hasPhone = m.telefon.trim().isNotEmpty;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
      appBar: AppBar(
        title: Text(m.ad, overflow: TextOverflow.ellipsis),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(icon: const Icon(Icons.person_rounded), child: Text(L.t('tab.genel'))), Tab(icon: const Icon(Icons.join_inner_rounded), child: Text(L.t('tab.eslesen_n', {'n': matches.length}))), Tab(icon: const Icon(Icons.event_note_rounded), child: Text(L.t('tab.takip'))), Tab(icon: const Icon(Icons.history_rounded), child: Text(L.t('customers.gecmis')))],
          ),

        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => MusteriFormScreen(musteri: m))),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirm(
                  context, L.t('customers.musteri_ve_ona_bagli_talep'))) {
                await s.deleteMusteri(widget.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: TabBarView(children: [
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          Builder(
            builder: (c) => IpucuSeridi(
              id: 'musteri_eslesen',
              metin: L.t('ipucu.musteri'),
              eylem: L.t('ipucu.goster'),
              onEylem: () => DefaultTabController.of(c).animateTo(1),
            ),
          ),
          Text('${musteriTurleri[m.tur]}${m.telefon.isEmpty ? '' : ' · ${L.numara(m.telefon)}'}'),
          if (m.kaynak.isNotEmpty) Text(L.t('customers.kaynak_deger', {'kaynak': m.kaynak})),
          if (m.notlar.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(m.notlar),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: hasPhone
                      ? () => openUri(
                          context,
                          Uri(
                              scheme: 'tel',
                              path: m.telefon.replaceAll(RegExp(r'[^\d+]'), '')))
                      : null,
                  icon: const Icon(Icons.call),
                  label: Text(L.t('customers.ara')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: hasPhone
                      ? () => openUri(
                          context, Uri.parse('https://wa.me/${waNumber(m.telefon)}'))
                      : null,
                  icon: const Icon(Icons.chat_outlined),
                  label: Text(L.t('customers.whatsapp')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ChipSelect(
            label: L.t('customers.asama'),
            options: asamalar,
            value: m.asama,
            onChanged: (v) => s.setAsama(m, v),
          ),
          SectionTitle(
            L.t('customers.talepler'),
            trailing: TextButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => TalepFormScreen(musteriId: widget.id))),
              icon: const Icon(Icons.add),
              label: Text(L.t('customers.ekle')),
            ),
          ),
          if (talepler.isEmpty)
            Text(L.t('customers.talep_eklenirse_uygun_mulkler_otom'))
          else
            for (final t in talepler)
              Card(
                child: ListTile(
                  title: Text(
                      '${L.t(t.islem == 'kiralik' ? 'ortak.kiralik' : 'ortak.satilik')} · '
                      '${t.butceMax != null ? L.t('customers.en_cok_butce', {'tutar': tl(t.butceMax!)}) : L.t('customers.butce_belirtilmemis')}'),
                  subtitle: Text([
                    if (t.ilce.isNotEmpty) t.ilce,
                    if (t.odaMin > 0) L.t('customers.en_az_oda_n', {'n': t.odaMin}),
                    if (t.m2Min > 0) L.t('customers.en_az_m2_n', {'n': t.m2Min.toStringAsFixed(0)}),
                  ].join(' · ')),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              TalepFormScreen(musteriId: widget.id, talep: t))),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirm(context, L.t('customers.talep_silinsin_mi'))) await s.deleteTalep(t.id!);
                    },
                  ),
                ),
              ),
        ]),
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          SectionTitle(L.t('customers.eslesen_mulkler_n', {'n': matches.length})),
          if (matches.isEmpty)
            Text(L.t('customers.su_an_uyan_mulk_yok'))
          else
            for (final r in matches)
              Card(
                child: ListTile(
                  title: Text(r.mulk.baslik),
                  subtitle: Text(
                      '${r.exact ? '' : '${L.t('customers.yakin_eslesme')} · '}${tl(r.mulk.fiyat)} · ${r.reasons.join(L.t('ortak.virgul'))}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(L.t('ortak.yuzde', {'n': r.score}),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      IconButton(
                        tooltip: L.t('musteri_sunum.gonder'),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        onPressed: () => musteriyeSunum(context, s, r.mulk, m),
                      ),
                    ],
                  ),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MulkDetailScreen(id: r.mulk.id!))),
                ),
              ),
        ]),
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          if (gosterimler.isNotEmpty) ...[
            SectionTitle(L.t('gb.gosterimler_n', {'n': gosterimler.length})),
            for (final r in gosterimler)
              Card(
                child: ListTile(
                  title: Text(r.gorunenBaslik),
                  subtitle: Text([
                    fmtDateTime(r.baslangic),
                    if (s.mulkById(r.mulkId) != null) s.mulkById(r.mulkId)!.baslik,
                    if (r.geriNot.isNotEmpty) r.geriNot,
                  ].join(' · ')),
                  trailing: r.ilgi.isEmpty
                      ? (r.bitis.isBefore(DateTime.now())
                          ? TextButton(
                              onPressed: () => geriBildirimSor(context, s, r),
                              child: Text(L.t('profile.kaydet')))
                          : null)
                      : IlgiRozeti(r.ilgi),
                  onTap: r.bitis.isBefore(DateTime.now()) ? () => geriBildirimSor(context, s, r) : null,
                ),
              ),
          ],
          SectionTitle(
            L.t('customers.hatirlaticilar'),
            trailing: TextButton.icon(
              onPressed: () => _addHatirlatici(s),
              icon: const Icon(Icons.add_alarm),
              label: Text(L.t('customers.ekle')),
            ),
          ),
          if (hatirlaticilar.isEmpty)
            Text(L.t('customers.bekleyen_hatirlatici_yok'))
          else
            for (final h in hatirlaticilar)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: h.yapildi,
                onChanged: (_) => s.toggleHatirlatici(h),
                title: Text(h.metin),
                subtitle: Text(fmtDateTime(h.zaman)),
              ),
        ]),
        ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          SectionTitle(
            L.t('customers.gecmis'),
            trailing: TextButton.icon(
              onPressed: () => _addAktivite(s),
              icon: const Icon(Icons.add),
              label: Text(L.t('customers.not_ekle')),
            ),
          ),
          FutureBuilder<List<Aktivite>>(
            future: _aktiviteler,
            builder: (context, snap) {
              final list = snap.data ?? const <Aktivite>[];
              if (list.isEmpty) return Text(L.t('customers.henuz_kayit_yok'));
              return Column(
                children: [
                  for (final a in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      // "ilgi" bilgisayardaki haritadan eklenir; burada elle seçilmez ama adıyla görünür.
                      title: Text(_aktiviteTurleri[a.tur] ?? L.t('customers.${a.tur}')),
                      subtitle: Text(a.not.isEmpty ? '-' : a.not),
                      trailing: Text(fmtDate(a.tarih),
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                ],
              );
            },
          ),
        ]),
      ]),
    ),
    );
  }
}

class MusteriFormScreen extends StatefulWidget {
  const MusteriFormScreen({super.key, this.musteri});
  final Musteri? musteri;

  @override
  State<MusteriFormScreen> createState() => _MusteriFormScreenState();
}

class _MusteriFormScreenState extends State<MusteriFormScreen> with FormKoruma {
  @override
  String formIcerigi() => jsonEncode([_m.toMap(), _ad.text, _tel.text, _kaynak.text, _notlar.text]);

  final _form = GlobalKey<FormState>();
  late final Musteri _m;
  final _ad = TextEditingController();
  final _tel = TextEditingController();
  final _kaynak = TextEditingController();
  final _notlar = TextEditingController();

  @override
  void initState() {
    super.initState();
    _m = widget.musteri == null ? Musteri() : Musteri.fromMap(widget.musteri!.toMap());
    _ad.text = _m.ad;
    _tel.text = _m.telefon;
    _kaynak.text = _m.kaynak;
    _notlar.text = _m.notlar;
  }

  @override
  void dispose() {
    _ad.dispose();
    _tel.dispose();
    _kaynak.dispose();
    _notlar.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    _m
      ..ad = _ad.text.trim()
      ..telefon = _tel.text.trim()
      ..kaynak = _kaynak.text.trim()
      ..notlar = _notlar.text.trim();
    final err = await context.read<AppState>().saveMusteri(_m);
    if (!mounted) return;
    if (err != null) {
      await showPaywall(context, reason: err);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return cikisiKoru(Scaffold(
      appBar: AppBar(
        title: Text(widget.musteri == null ? L.t('customers.yeni_musteri') : L.t('customers.musteriyi_duzenle')),
        actions: [TextButton(onPressed: () => korumaliKaydet(_save), child: Text(L.t('customers.kaydet')))],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            textField(_ad, L.t('customers.ad_soyad'), required: true),
            textField(_tel, L.t('customers.telefon'), keyboard: TextInputType.phone),
            ChipSelect(
                label: L.t('customers.tur'),
                options: musteriTurleri,
                value: _m.tur,
                onChanged: (v) => setState(() => _m.tur = v)),
            ChipSelect(
                label: L.t('customers.asama'),
                options: asamalar,
                value: _m.asama,
                onChanged: (v) => setState(() => _m.asama = v)),
            DropdownButtonFormField<String>(
              key: ValueKey('dil-${_m.dil}'),
              initialValue: sunumDilSecenekleri.containsKey(_m.dil) ? _m.dil : '',
              decoration: InputDecoration(
                  labelText: L.t('musteri_sunum.dil'), border: const OutlineInputBorder()),
              items: [
                for (final e in sunumDilSecenekleri.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _m.dil = v ?? ''),
            ),
            const SizedBox(height: 12),
            ChipSelect(
                label: L.t('musteri_sunum.doviz'),
                options: sunumDovizSecenekleri,
                value: _m.doviz,
                onChanged: (v) => setState(() => _m.doviz = v)),
            textField(_kaynak, L.t('customers.kaynak_ilan_tavsiye_tabela')),
            textField(_notlar, L.t('customers.notlar'), lines: 3),
          ],
        ),
      ),
    ));
  }
}

class TalepFormScreen extends StatefulWidget {
  const TalepFormScreen({super.key, required this.musteriId, this.talep});
  final int musteriId;
  final Talep? talep;

  @override
  State<TalepFormScreen> createState() => _TalepFormScreenState();
}

class _TalepFormScreenState extends State<TalepFormScreen> with FormKoruma {
  @override
  String formIcerigi() => jsonEncode([_t.toMap(), for (final c in [_min, _max, _ilce, _oda, _m2, _notlar]) c.text]);

  late final Talep _t;
  final _min = TextEditingController();
  final _max = TextEditingController();
  final _ilce = TextEditingController();
  final _oda = TextEditingController();
  final _m2 = TextEditingController();
  final _notlar = TextEditingController();

  @override
  void initState() {
    super.initState();
    _t = widget.talep == null
        ? Talep(musteriId: widget.musteriId)
        : Talep.fromMap(widget.talep!.toMap());
    _min.text = _numText(_t.butceMin);
    _max.text = _numText(_t.butceMax);
    _ilce.text = _t.ilce;
    _oda.text = _t.odaMin == 0 ? '' : '${_t.odaMin}';
    _m2.text = _numText(_t.m2Min);
    _notlar.text = _t.notlar;
  }

  @override
  void dispose() {
    for (final c in [_min, _max, _ilce, _oda, _m2, _notlar]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final bmin = tutarOku(_min.text);
    final bmax = tutarOku(_max.text);
    if (bmin != null && bmax != null && bmax > 0 && bmin > bmax) {
      snack(context, L.t('customers.en_dusuk_butce_en_yuksek'));
      return;
    }
    _t
      ..butceMin = tutarOku(_min.text)
      ..butceMax = tutarOku(_max.text)
      ..ilce = _ilce.text.trim()
      ..odaMin = int.tryParse(latinRakam(_oda.text.trim())) ?? 0
      ..m2Min = tutarOku(_m2.text) ?? 0
      ..notlar = _notlar.text.trim();
    await context.read<AppState>().saveTalep(_t);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return cikisiKoru(Scaffold(
      appBar: AppBar(
        title: Text(widget.talep == null ? L.t('customers.yeni_talep') : L.t('customers.talebi_duzenle')),
        actions: [TextButton(onPressed: () => korumaliKaydet(_save), child: Text(L.t('customers.kaydet')))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChipSelect(
            label: L.t('customers.islem'),
            options: {'satilik': L.t('customers.satilik'), 'kiralik': L.t('customers.kiralik')},
            value: _t.islem,
            onChanged: (v) => setState(() => _t.islem = v),
          ),
          textField(_min, L.t('customers.en_dusuk_butce'), suffix: '₺', para: true),
          textField(_max, L.t('customers.en_yuksek_butce'), suffix: '₺', para: true),
          textField(_ilce, L.t('customers.ilce_bossa_fark_etmez')),
          Row(children: [
            Expanded(child: textField(_oda, L.t('customers.en_az_oda'), keyboard: TextInputType.number)),
            const SizedBox(width: 12),
            Expanded(child: textField(_m2, L.t('customers.en_az_m2'), para: true)),
          ]),
          textField(_notlar, L.t('customers.notlar'), lines: 3),
        ],
      ),
    ));
  }
}
