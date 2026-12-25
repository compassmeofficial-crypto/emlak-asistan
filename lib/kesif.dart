import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'arac_kaydi.dart';
import 'l10n.dart';
import 'ui.dart';

/// Başlangıç görevleri: kullanıcı uygulamanın gücünü adım adım dener. Görev, kullanıcı o işi
/// yapınca kendiliğinden işaretlenir; hepsi bitince ya da gizlenince kart kalkar.
/// En güçlü araçlar: ilk mülkten sonra her biri "bunu nasıl yapmışlar" dedirtecek işler.
const kesifGorevleri = [
  'yeni_mulk', 'degerleme', 'tabela', 'sozlesme', 'sahip_raporu',
  'rota', 'harita', 'piyasa', 'kfe', 'donusum',
];

bool kesifYapildi(AppState s, String id) => switch (id) {
      'yeni_mulk' => s.mulkler.isNotEmpty,
      _ => s.ayar['kesif_$id'] == '1',
    };

/// Bir özellik kullanıldığında görevi işaretler (bir kez yazılır).
Future<void> kesifIsaretle(AppState s, String id) async {
  if (s.ayar['kesif_$id'] != '1') await s.setAyar('kesif_$id', '1');
}

/// Bir araç ekranı açılınca görevi işaretler (testte durum nesnesi yoksa sessizce geçer).
void kesifAcildi(BuildContext context, String id) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    try {
      kesifIsaretle(context.read<AppState>(), id);
    } catch (_) {}
  });
}

/// Keşif kartı ana ekranda duruyor mu (gizlenmedi ve bitmemiş görev var).
bool kesifGorunur(AppState s) =>
    s.ayar['kesif_gizli'] != '1' && kesifGorevleri.any((id) => !kesifYapildi(s, id));

class KesifKarti extends StatefulWidget {
  const KesifKarti({super.key});

  @override
  State<KesifKarti> createState() => _KesifKartiState();
}

class _KesifKartiState extends State<KesifKarti> {
  bool _acik = false;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!kesifGorunur(s)) return const SizedBox.shrink();
    final kalan = [for (final id in kesifGorevleri) if (!kesifYapildi(s, id)) id];
    final biten = kesifGorevleri.length - kalan.length;
    final gosterilen = _acik ? kesifGorevleri : kalan.take(3).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          // Ana kartla aynı koyu lacivert: gece temasında açık maviye dönmesin.
          colors: [Color(0xFF0B1F3A), Color(0xFF13305E)],
        ),
        border: Border.all(color: kAltin.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.explore_rounded, color: kAltin),
          const SizedBox(width: 8),
          Expanded(
            child: Text(L.t('kesif.baslik'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          IconButton(
            tooltip: L.t('kesif.gizle'),
            icon: const Icon(Icons.close_rounded, color: Color(0xFFB9C6DD), size: 20),
            onPressed: () => s.setAyar('kesif_gizli', '1'),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: biten / kesifGorevleri.length,
                  minHeight: 6,
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  color: kAltin,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('$biten/${kesifGorevleri.length}',
                style: const TextStyle(color: kAltin, fontWeight: FontWeight.w800)),
          ]),
        ),
        const SizedBox(height: 4),
        for (final id in gosterilen) _satir(context, s, id),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => setState(() => _acik = !_acik),
            child: Text(_acik ? L.t('kesif.daha_az') : L.t('kesif.tumu', {'n': kesifGorevleri.length}),
                style: const TextStyle(color: kAltinAcik)),
          ),
        ),
      ]),
    );
  }

  Widget _satir(BuildContext context, AppState s, String id) {
    final a = aracBul(id)!;
    final tamam = kesifYapildi(s, id);
    return Padding(
      padding: const EdgeInsets.only(top: 8, right: 8),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tamam ? const Color(0xFF16A34A) : a.renk.withValues(alpha: 0.9),
          ),
          child: Icon(tamam ? Icons.check_rounded : a.ikon, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.ad,
                style: TextStyle(
                    color: tamam ? const Color(0xFF8FA0BC) : Colors.white,
                    fontWeight: FontWeight.w700,
                    decoration: tamam ? TextDecoration.lineThrough : null)),
            Text(L.t('kesif.$id'),
                style: const TextStyle(color: Color(0xFFB9C6DD), fontSize: 12, height: 1.25)),
          ]),
        ),
        if (!tamam)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kAltin,
              foregroundColor: const Color(0xFF0B1F3A),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () => a.ac(context, s),
            child: Text(L.t('kesif.dene')),
          ),
      ]),
    );
  }
}

/// Bir kez gösterilen ipucu şeridi: işi yaparken ilgili özelliği hatırlatır. Kapatılınca ya da
/// düğmesine basılınca bir daha çıkmaz.
class IpucuSeridi extends StatelessWidget {
  const IpucuSeridi({super.key, required this.id, required this.metin, required this.eylem, required this.onEylem});
  final String id, metin, eylem;
  final VoidCallback onEylem;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final anahtar = 'ipucu_$id';
    if (s.ayar[anahtar] == '1') return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: kAltin.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kAltin.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        const Icon(Icons.lightbulb_rounded, color: Color(0xFFB98A2C)),
        const SizedBox(width: 10),
        Expanded(child: Text(metin, style: const TextStyle(fontSize: 13, height: 1.3))),
        TextButton(
          onPressed: () {
            s.setAyar(anahtar, '1');
            onEylem();
          },
          child: Text(eylem),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close_rounded, size: 18),
          onPressed: () => s.setAyar(anahtar, '1'),
        ),
      ]),
    );
  }
}
