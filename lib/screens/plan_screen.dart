import '../form_koruma.dart';
import '../l10n.dart';
import '../filigran.dart';
import '../foto_baslik.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../rota.dart';
import '../bildirim.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import '../kesif.dart';

DateTime _gunBasi(DateTime d) => DateTime(d.year, d.month, d.day);

/// Randevuyu Google Takvim'e ekleme bağlantısı (izin gerektirmez; takvim uygulaması ya da tarayıcı açılır).
Uri takvimBaglantisi(Randevu r) {
  // Yerel ayara bağlı biçimlendirici kullanılmaz (Arapça/Farsça rakam ya da eksik yerel veri sorun çıkarmasın).
  String z(DateTime d) {
    final u = d.toUtc();
    String p(int n, [int w = 2]) => n.toString().padLeft(w, '0');
    return '${p(u.year, 4)}${p(u.month)}${p(u.day)}T${p(u.hour)}${p(u.minute)}${p(u.second)}Z';
  }
  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': r.gorunenBaslik,
    'dates': '${z(r.baslangic)}/${z(r.bitis)}',
    if (r.yer.trim().isNotEmpty) 'location': r.yer.trim(),
    if (r.notlar.trim().isNotEmpty) 'details': r.notlar.trim(),
  });
}

/// Ajanda: hafta şeridi + seçili günün zaman çizgisi.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  late DateTime _gun = _gunBasi(DateTime.now());

  DateTime get _haftaBasi => _gun.subtract(Duration(days: _gun.weekday - 1));

  void _git(DateTime d) => setState(() => _gun = _gunBasi(d));

  Future<void> _ekle(BuildContext context, {Randevu? duzenle}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Aşağı çekmek sormadan kapatıyordu; yazılan randevu yanlışlıkla gitmesin.
      enableDrag: false,
      backgroundColor: Renk.zemin,
      builder: (_) => RandevuFormu(mevcut: duzenle, gun: _gun),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final bugun = _gunBasi(now);
    final liste = Randevu.gunIcin(s.randevular, _gun);
    final tamam = liste.where((r) => r.yapildi).length;
    // LLLL: ay adı tek başına yazılır (Rusçada "Декабрь", "Декабря" değil).
    final ay = DateFormat('LLLL y', L.intlYerel).format(_gun);

    return Scaffold(
      appBar: AppBar(title: Text(L.t('plan.ajanda')), actions: [
        IconButton(
          tooltip: L.t('rota.baslik'),
          icon: const Icon(Icons.route_rounded),
          onPressed: () => Rota.goster(context, s, _gun),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ekle(context),
        icon: const Icon(Icons.add),
        label: Text(L.t('plan.randevu')),
      ),
      body: SafeArea(
        // Yatay kaydırma sekme geçişine (kitap çevirme) ayrıldı; gün seçimi hücre ve oklarla yapılır.
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              FotoBaslik(
                foto: 'photo-1623613229313-5e59f698526f',
                metin: L.t('plan.gununu_planla_hicbir_randevuyu_kac'),
                simge: Icons.event_available_rounded,
                renk: Color(0xFF2F7BEA),
                renk2: Color(0xFF5AA7FF),
                yatay: 0,
              ),
              IpucuSeridi(
                id: 'rota',
                metin: L.t('ipucu.rota'),
                eylem: L.t('ipucu.dene'),
                onEylem: () => Rota.goster(context, s, _gun),
              ),
              Row(
                children: [
                  Expanded(
                    child: _AySecici(gun: _gun, baslik: _buyukIlk(ay), onSec: _git),
                  ),
                  if (_gun != bugun)
                    TextButton(onPressed: () => _git(bugun), child: Text(L.t('plan.bugun'))),
                  IconButton(
                    tooltip: L.t('plan.onceki_hafta'),
                    onPressed: () => _git(_gun.subtract(const Duration(days: 7))),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: L.t('plan.sonraki_hafta'),
                    onPressed: () => _git(_gun.add(const Duration(days: 7))),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: _GunHucresi(
                        gun: _haftaBasi.add(Duration(days: i)),
                        secili: _haftaBasi.add(Duration(days: i)) == _gun,
                        bugun: _haftaBasi.add(Duration(days: i)) == bugun,
                        adet: Randevu.gunIcin(s.randevular, _haftaBasi.add(Duration(days: i))).length,
                        onTap: () => _git(_haftaBasi.add(Duration(days: i))),
                      ),
                    ),
                ],
              ),
              Bolum(_gunBasligi(_gun, bugun), sayi: liste.isEmpty ? null : liste.length),
              if (liste.isEmpty)
                BosEkran(L.t('plan.bu_gun_icin_randevu_yok'))
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(L.t('plan.n_tamamlandi', {'a': tamam, 'b': liste.length}),
                      style: TextStyle(color: Renk.soluk, fontSize: 13)),
                ),
                for (final r in liste)
                  _RandevuSatiri(
                    r: r,
                    simdi: now,
                    musteri: s.musteriById(r.musteriId)?.ad,
                    mulk: s.mulkById(r.mulkId)?.baslik,
                    onTap: () => _ekle(context, duzenle: r),
                    onToggle: () => s.toggleRandevu(r),
                  ),
              ],
            ],
          ),
      ),
    );
  }

  static String _buyukIlk(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

  static String _gunBasligi(DateTime g, DateTime bugun) {
    final fark = g.difference(bugun).inDays;
    final ad = DateFormat('d MMMM, EEEE', L.intlYerel).format(g);
    if (fark == 0) return L.t('plan.bugun_ad', {'ad': ad});
    if (fark == 1) return L.t('plan.yarin_ad', {'ad': ad});
    if (fark == -1) return L.t('plan.dun_ad', {'ad': ad});
    return ad;
  }
}

/// Ay ve yıl başlığı; dokununca yıl ve 12 ayın olduğu menü açılır.
class _AySecici extends StatefulWidget {
  const _AySecici({required this.gun, required this.baslik, required this.onSec});
  final DateTime gun;
  final String baslik;

  /// Seçilen ayın ilk günü; içinde bulunulan ay seçilirse bugün.
  final ValueChanged<DateTime> onSec;

  @override
  State<_AySecici> createState() => _AySeciciState();
}

class _AySeciciState extends State<_AySecici> {
  final _menu = MenuController();
  late int _yil = widget.gun.year;

  void _sec(int ay) {
    _menu.close();
    final b = DateTime.now();
    widget.onSec(_yil == b.year && ay == b.month ? b : DateTime(_yil, ay));
  }

  @override
  Widget build(BuildContext context) {
    final b = DateTime.now();
    final m = MaterialLocalizations.of(context);
    return MenuAnchor(
      controller: _menu,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Renk.yuzey),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      ),
      onOpen: () => setState(() => _yil = widget.gun.year),
      menuChildren: [
        SizedBox(
          width: 288,
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: m.previousPageTooltip,
                    onPressed: _yil > 2020 ? () => setState(() => _yil--) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      DateFormat('y', L.intlYerel).format(DateTime(_yil)),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: m.nextPageTooltip,
                    onPressed: _yil < 2100 ? () => setState(() => _yil++) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              for (var s = 0; s < 4; s++)
                Row(
                  children: [
                    for (var ay = s * 3 + 1; ay <= s * 3 + 3; ay++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: TextButton(
                            onPressed: () => _sec(ay),
                            style: TextButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              backgroundColor:
                                  _yil == widget.gun.year && ay == widget.gun.month ? Renk.lacivertDolgu : null,
                              foregroundColor:
                                  _yil == widget.gun.year && ay == widget.gun.month ? Colors.white : Renk.lacivert,
                              side: _yil == b.year && ay == b.month ? BorderSide(color: Renk.lacivertOrta) : null,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _PlanScreenState._buyukIlk(DateFormat('LLLL', L.intlYerel).format(DateTime(_yil, ay))),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _menu.isOpen ? _menu.close() : _menu.open(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(widget.baslik, style: Yazi.baslik.copyWith(fontSize: 26))),
            const Icon(Icons.arrow_drop_down_rounded, size: 30),
          ],
        ),
      ),
    );
  }
}

class _GunHucresi extends StatelessWidget {
  const _GunHucresi({
    required this.gun,
    required this.secili,
    required this.bugun,
    required this.adet,
    required this.onTap,
  });
  final DateTime gun;
  final bool secili, bugun;
  final int adet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gunAdi = DateFormat('E', L.intlYerel).format(gun);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: secili ? Renk.lacivertDolgu : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: bugun && !secili ? Renk.kirmizi : Colors.transparent, width: 1.5),
        ),
        child: Column(
          children: [
            Text(gunAdi,
                style: TextStyle(
                    fontSize: 11.5, color: secili ? const Color(0xFFB9C6DD) : Renk.soluk)),
            const SizedBox(height: 4),
            Text('${gun.day}',
                style: TextStyle(
                    fontFamily: Yazi.serif,
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: secili ? Colors.white : Renk.lacivert)),
            const SizedBox(height: 4),
            SizedBox(
              height: 6,
              child: adet == 0
                  ? null
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < adet.clamp(1, 3); i++)
                          Container(
                            width: 5,
                            height: 5,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: secili ? const Color(0xFFE9C672) : Renk.kirmizi),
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

class _RandevuSatiri extends StatelessWidget {
  const _RandevuSatiri({
    required this.r,
    required this.simdi,
    required this.musteri,
    required this.mulk,
    required this.onTap,
    required this.onToggle,
  });
  final Randevu r;
  final DateTime simdi;
  final String? musteri, mulk;
  final VoidCallback onTap, onToggle;

  @override
  Widget build(BuildContext context) {
    final t = r.turBilgi;
    final saat = DateFormat('HH:mm');
    final gecikti = !r.yapildi && r.bitis.isBefore(simdi);
    final altSatir = [
      if (musteri != null) musteri!,
      if (mulk != null) mulk!,
      if (r.yer.trim().isNotEmpty) r.yer.trim(),
    ].join(' · ');
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 54,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(saat.format(r.baslangic),
                      style: TextStyle(
                          fontFamily: Yazi.serif,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: Renk.lacivert)),
                  Text(saat.format(r.bitis),
                      style: TextStyle(color: Renk.soluk, fontSize: 12)),
                ],
              ),
            ),
          ),
          Expanded(
            child: Opacity(
              opacity: r.yapildi ? 0.55 : 1,
              child: Kart(
                onTap: onTap,
                padding: const EdgeInsets.fromLTRB(0, 0, 8, 0),
                child: Row(
                  children: [
                    Container(width: 5, height: 72, color: t.renk),
                    const SizedBox(width: 12),
                    Icon(t.simge, color: t.renk, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.gorunenBaslik,
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    decoration:
                                        r.yapildi ? TextDecoration.lineThrough : null)),
                            if (altSatir.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(altSatir,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Renk.soluk, fontSize: 13)),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Wrap(spacing: 6, children: [
                                Hap(t.ad, ton: HapTonu.lacivert),
                                if (gecikti) Hap(L.t('plan.suresi_gecti'), ton: HapTonu.kirmizi),
                              ]),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: r.yapildi ? L.t('plan.geri_al') : L.t('plan.tamamlandi'),
                      onPressed: onToggle,
                      icon: Icon(
                          r.yapildi ? Icons.check_circle : Icons.radio_button_unchecked,
                          color: r.yapildi ? Renk.lacivert : Renk.soluk),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Randevu ekleme / düzenleme formu (alttan açılan sayfa).
class RandevuFormu extends StatefulWidget {
  const RandevuFormu({super.key, this.mevcut, required this.gun});
  final Randevu? mevcut;
  final DateTime gun;

  @override
  State<RandevuFormu> createState() => _RandevuFormuState();
}

class _RandevuFormuState extends State<RandevuFormu> with FormKoruma {
  @override
  String formIcerigi() =>
      [_tur, _baslik.text, _yer.text, _not.text, _tarih, _saat, _sure, _musteri, _mulk, _hatirla].join('\u0000');

  // Kopya üzerinde çalışılır: kaydedilemezse listedeki randevu değişmez, yeniden denenince ikinci kayıt açılmaz.
  late final Randevu _r =
      widget.mevcut == null ? Randevu(baslangic: widget.gun) : Randevu.fromMap(widget.mevcut!.toMap());

  late String _tur = widget.mevcut?.tur ?? 'gosterim';
  late final _baslik = TextEditingController(text: widget.mevcut?.baslik ?? '');
  late final _yer = TextEditingController(text: widget.mevcut?.yer ?? '');
  late final _not = TextEditingController(text: widget.mevcut?.notlar ?? '');
  late DateTime _tarih = _gunBasi(widget.mevcut?.baslangic ?? widget.gun);
  late TimeOfDay _saat = widget.mevcut == null
      ? const TimeOfDay(hour: 10, minute: 0)
      : TimeOfDay.fromDateTime(widget.mevcut!.baslangic);
  late int _sure = widget.mevcut?.sureDk ?? 60;
  late int? _musteri = widget.mevcut?.musteriId;
  late int? _mulk = widget.mevcut?.mulkId;
  // Yeni randevuda Profil'deki varsayılan seçili gelir; kaydedilen değer randevuya özeldir.
  late int _hatirla = widget.mevcut?.hatirlatDk ?? context.read<AppState>().hatirlatmaDk;

  static const _sureler = [15, 30, 45, 60, 90, 120, 180];

  @override
  void dispose() {
    _baslik.dispose();
    _yer.dispose();
    _not.dispose();
    super.dispose();
  }

  Future<void> _tarihSec() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _tarih,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _tarih = _gunBasi(d));
  }

  Future<void> _saatSec() async {
    final t = await showTimePicker(context: context, initialTime: _saat);
    if (t != null) setState(() => _saat = t);
  }

  Future<void> _kaydet(AppState s) async {
    _r
      ..tur = _tur
      ..baslik = _baslik.text.trim()
      ..baslangic = DateTime(_tarih.year, _tarih.month, _tarih.day, _saat.hour, _saat.minute)
      ..sureDk = _sure
      ..hatirlatDk = _hatirla
      ..musteriId = _musteri
      ..mulkId = _mulk
      ..yer = _yer.text.trim()
      ..notlar = _not.text.trim();
    await s.saveRandevu(_r);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _sil(AppState s) async {
    if (!await confirm(context, L.t('plan.bu_randevu_silinsin_mi'))) return;
    await s.deleteRandevu(widget.mevcut!.id!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final yeni = widget.mevcut == null;
    return cikisiKoru(Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(yeni ? L.t('plan.yeni_randevu') : L.t('plan.randevuyu_duzenle'),
                style: Yazi.baslik.copyWith(fontSize: 22)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in RandevuTuru.liste)
                  ChoiceChip(
                    avatar: Icon(t.simge, size: 18, color: _tur == t.kod ? Colors.white : t.renk),
                    label: Text(t.ad),
                    selected: _tur == t.kod,
                    selectedColor: t.renk,
                    labelStyle: TextStyle(color: _tur == t.kod ? Colors.white : Renk.lacivert),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _tur = t.kod),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            textField(_baslik, L.t('plan.baslik_bossa_tur_adi_kullanilir')),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _tarihSec,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(DateFormat('d MMM y', L.intlYerel).format(_tarih)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saatSec,
                    icon: const Icon(Icons.schedule, size: 18),
                    label: Text(_saat.format(context)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _sure,
              decoration: InputDecoration(labelText: L.t('plan.sure'), border: OutlineInputBorder()),
              items: [
                for (final d in {..._sureler, _sure}.toList()..sort())
                  DropdownMenuItem(
                      value: d,
                      child: Text(d < 60 ? L.t('plan.n_dk', {'n': d}) : (d % 60 == 0 ? L.t('plan.n_saat', {'n': d ~/ 60}) : L.t('plan.n_saat_dk', {'s': d ~/ 60, 'd': d % 60})))),
              ],
              onChanged: (v) => setState(() => _sure = v ?? 60),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: Bildirimler.secenekler.contains(_hatirla) ? _hatirla : Bildirimler.varsayilanDk,
              decoration: InputDecoration(
                  labelText: L.t('plan.hatirla'),
                  prefixIcon: const Icon(Icons.notifications_active_outlined),
                  border: const OutlineInputBorder()),
              items: [
                for (final dk in Bildirimler.secenekler)
                  DropdownMenuItem(value: dk, child: Text(Bildirimler.etiket(dk))),
              ],
              onChanged: (v) => setState(() => _hatirla = v ?? Bildirimler.varsayilanDk),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              value: _musteri,
              isExpanded: true,
              decoration: InputDecoration(labelText: L.t('plan.musteri'), border: OutlineInputBorder()),
              items: [
                DropdownMenuItem<int?>(value: null, child: Text(L.t('plan.secilmedi'))),
                for (final m in s.musteriler)
                  DropdownMenuItem<int?>(value: m.id, child: Text(m.ad, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _musteri = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              value: _mulk,
              isExpanded: true,
              decoration: InputDecoration(labelText: L.t('plan.mulk'), border: OutlineInputBorder()),
              items: [
                DropdownMenuItem<int?>(value: null, child: Text(L.t('plan.secilmedi'))),
                // Satılmış mülke bağlı randevu (ör. tapu) düzenlenirken mülk seçili kalsın.
                for (final m in s.mulkler.where((m) => !m.kapandi || m.id == _mulk))
                  DropdownMenuItem<int?>(value: m.id, child: Text(m.baslik, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _mulk = v),
            ),
            const SizedBox(height: 12),
            textField(_yer, L.t('plan.yer_adres_ofis_tapu_mudurlugu')),
            textField(_not, L.t('plan.not'), lines: 2),
            if (!yeni)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => openUri(context, takvimBaglantisi(widget.mevcut!)),
                  icon: const Icon(Icons.event_available_outlined),
                  label: Text(L.t('plan.takvime_ekle')),
                ),
              ),
            Row(
              children: [
                if (!yeni)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: OutlinedButton(
                      onPressed: () => _sil(s),
                      style: OutlinedButton.styleFrom(foregroundColor: Renk.kirmizi),
                      child: Text(L.t('plan.sil')),
                    ),
                  ),
                Expanded(
                  child: FilledButton(onPressed: () => korumaliKaydet(() => _kaydet(s)), child: Text(L.t('plan.kaydet'))),
                ),
              ],
            ),
          ],
        ),
      ),
    ));
  }
}
