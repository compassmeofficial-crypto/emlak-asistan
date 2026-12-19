import '../filigran.dart';
import '../foto_baslik.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../matching.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'paywall.dart';
import 'portfolio_screen.dart';

const _aktiviteTurleri = {
  'arama': 'Arama',
  'gosterim': 'Gösterim',
  'teklif': 'Teklif',
  'not': 'Not',
};

String _numText(double? v) => (v == null || v == 0)
    ? ''
    : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());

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
      appBar: AppBar(title: const Text('Müşteriler')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const MusteriFormScreen())),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Müşteri ekle'),
      ),
      body: Column(
        children: [
          const FotoBaslik(
            foto: 'photo-1741156386380-0236c72eb6f9',
            metin: 'Her görüşme, her randevu kayıt altında',
            simge: Icons.groups_rounded,
            renk: Color(0xFF7B5CE0),
            renk2: Color(0xFFA98BFF),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Ad veya telefon ara',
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
                for (final e in {'hepsi': 'Hepsi', ...asamalar}.entries)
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
                ? const BosEkran('Henüz müşteri yok.\nSağ alttaki düğmeyle ilk müşterini ekle.')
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
                                      '${m.telefon.isEmpty ? '' : ' · ${m.telefon}'}',
                                      style: const TextStyle(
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
          title: const Text('Aktivite ekle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChipSelect(
                  label: 'Tür',
                  options: _aktiviteTurleri,
                  value: tur,
                  onChanged: (v) => setLocal(() => tur = v)),
              TextField(
                controller: text,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'Not', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Ekle')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await s.addAktivite(
        Aktivite(musteriId: widget.id, tur: tur, not: text.text.trim()));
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
        title: const Text('Hatırlatıcı'),
        content: TextField(
          controller: text,
          decoration: const InputDecoration(
              labelText: 'Ne yapılacak?', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Devam')),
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
    await s.saveHatirlatici(Hatirlatici(
      musteriId: widget.id,
      zaman: DateTime(d.year, d.month, d.day, t.hour, t.minute),
      metin: text.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = s.musteriById(widget.id);
    if (m == null) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Kayıt bulunamadı.')));
    }
    final talepler = s.taleplerOf(widget.id);
    final matches = s.eslesmelerMusteri(widget.id);
    final hatirlaticilar = s.hatirlaticilar
        .where((h) => h.musteriId == widget.id && !h.yapildi)
        .toList();
    final hasPhone = m.telefon.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(m.ad, overflow: TextOverflow.ellipsis),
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
                  context, 'Müşteri ve ona bağlı talep, not ve hatırlatıcılar silinsin mi?')) {
                await s.deleteMusteri(widget.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${musteriTurleri[m.tur]}${m.telefon.isEmpty ? '' : ' · ${m.telefon}'}'),
          if (m.kaynak.isNotEmpty) Text('Kaynak: ${m.kaynak}'),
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
                  label: const Text('Ara'),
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
                  label: const Text('WhatsApp'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ChipSelect(
            label: 'Aşama',
            options: asamalar,
            value: m.asama,
            onChanged: (v) => s.setAsama(m, v),
          ),
          SectionTitle(
            'Talepler',
            trailing: TextButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => TalepFormScreen(musteriId: widget.id))),
              icon: const Icon(Icons.add),
              label: const Text('Ekle'),
            ),
          ),
          if (talepler.isEmpty)
            const Text('Talep eklenirse uygun mülkler otomatik eşleşir.')
          else
            for (final t in talepler)
              Card(
                child: ListTile(
                  title: Text(
                      '${t.islem == 'kiralik' ? 'Kiralık' : 'Satılık'} · '
                      '${t.butceMax != null ? 'en çok ${tl(t.butceMax!)}' : 'bütçe belirtilmemiş'}'),
                  subtitle: Text([
                    if (t.ilce.isNotEmpty) t.ilce,
                    if (t.odaMin > 0) 'en az ${t.odaMin} oda',
                    if (t.m2Min > 0) 'en az ${t.m2Min.toStringAsFixed(0)} m²',
                  ].join(' · ')),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              TalepFormScreen(musteriId: widget.id, talep: t))),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => s.deleteTalep(t.id!),
                  ),
                ),
              ),
          SectionTitle('Eşleşen mülkler (${matches.length})'),
          if (matches.isEmpty)
            const Text('Şu an uyan mülk yok.')
          else
            for (final r in matches)
              Card(
                child: ListTile(
                  title: Text(r.mulk.baslik),
                  subtitle: Text(
                      '${r.exact ? '' : 'Yakın eşleşme · '}${tl(r.mulk.fiyat)} · ${r.reasons.join(', ')}'),
                  trailing: Text('%${r.score}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MulkDetailScreen(id: r.mulk.id!))),
                ),
              ),
          SectionTitle(
            'Hatırlatıcılar',
            trailing: TextButton.icon(
              onPressed: () => _addHatirlatici(s),
              icon: const Icon(Icons.add_alarm),
              label: const Text('Ekle'),
            ),
          ),
          if (hatirlaticilar.isEmpty)
            const Text('Bekleyen hatırlatıcı yok.')
          else
            for (final h in hatirlaticilar)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: h.yapildi,
                onChanged: (_) => s.toggleHatirlatici(h),
                title: Text(h.metin),
                subtitle: Text(fmtDateTime(h.zaman)),
              ),
          SectionTitle(
            'Geçmiş',
            trailing: TextButton.icon(
              onPressed: () => _addAktivite(s),
              icon: const Icon(Icons.add),
              label: const Text('Not ekle'),
            ),
          ),
          FutureBuilder<List<Aktivite>>(
            future: _aktiviteler,
            builder: (context, snap) {
              final list = snap.data ?? const <Aktivite>[];
              if (list.isEmpty) return const Text('Henüz kayıt yok.');
              return Column(
                children: [
                  for (final a in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_aktiviteTurleri[a.tur] ?? a.tur),
                      subtitle: Text(a.not.isEmpty ? '-' : a.not),
                      trailing: Text(fmtDate(a.tarih),
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                ],
              );
            },
          ),
        ],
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

class _MusteriFormScreenState extends State<MusteriFormScreen> {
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.musteri == null ? 'Yeni müşteri' : 'Müşteriyi düzenle'),
        actions: [TextButton(onPressed: _save, child: const Text('Kaydet'))],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            textField(_ad, 'Ad soyad', required: true),
            textField(_tel, 'Telefon', keyboard: TextInputType.phone),
            ChipSelect(
                label: 'Tür',
                options: musteriTurleri,
                value: _m.tur,
                onChanged: (v) => setState(() => _m.tur = v)),
            ChipSelect(
                label: 'Aşama',
                options: asamalar,
                value: _m.asama,
                onChanged: (v) => setState(() => _m.asama = v)),
            textField(_kaynak, 'Kaynak (ilan, tavsiye, tabela...)'),
            textField(_notlar, 'Notlar', lines: 3),
          ],
        ),
      ),
    );
  }
}

class TalepFormScreen extends StatefulWidget {
  const TalepFormScreen({super.key, required this.musteriId, this.talep});
  final int musteriId;
  final Talep? talep;

  @override
  State<TalepFormScreen> createState() => _TalepFormScreenState();
}

class _TalepFormScreenState extends State<TalepFormScreen> {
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
    final bmin = parseNum(_min.text);
    final bmax = parseNum(_max.text);
    if (bmin != null && bmax != null && bmax > 0 && bmin > bmax) {
      snack(context, 'En düşük bütçe, en yüksek bütçeden büyük olamaz.');
      return;
    }
    _t
      ..butceMin = parseNum(_min.text)
      ..butceMax = parseNum(_max.text)
      ..ilce = _ilce.text.trim()
      ..odaMin = int.tryParse(_oda.text.trim()) ?? 0
      ..m2Min = parseNum(_m2.text) ?? 0
      ..notlar = _notlar.text.trim();
    await context.read<AppState>().saveTalep(_t);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.talep == null ? 'Yeni talep' : 'Talebi düzenle'),
        actions: [TextButton(onPressed: _save, child: const Text('Kaydet'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChipSelect(
            label: 'İşlem',
            options: const {'satilik': 'Satılık', 'kiralik': 'Kiralık'},
            value: _t.islem,
            onChanged: (v) => setState(() => _t.islem = v),
          ),
          textField(_min, 'En düşük bütçe', suffix: '₺', number: true),
          textField(_max, 'En yüksek bütçe', suffix: '₺', number: true),
          textField(_ilce, 'İlçe (boşsa fark etmez)'),
          Row(children: [
            Expanded(child: textField(_oda, 'En az oda', keyboard: TextInputType.number)),
            const SizedBox(width: 12),
            Expanded(child: textField(_m2, 'En az m²', number: true)),
          ]),
          textField(_notlar, 'Notlar', lines: 3),
        ],
      ),
    );
  }
}
