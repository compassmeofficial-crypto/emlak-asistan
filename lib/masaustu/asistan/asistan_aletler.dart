import 'package:llamadart/llamadart.dart';

import '../../app_state.dart';
import '../../arac_kaydi.dart';
import '../../ilan_ayikla.dart';
import '../../models.dart';
import '../yayin_akisi.dart';

/// Asistanın programda yapabildiği işler. Kabuk bunları programın kendi ekranlarına bağlar.
class AsistanBaglam {
  AsistanBaglam({
    required this.durum,
    required this.ekranAc,
    required this.mulkFiltrele,
    required this.mulkSec,
    required this.musteriSec,
    required this.aracAc,
    required this.internetAcik,
    required this.webAc,
    required this.sayfaMetni,
    required this.ilaniPortfoyeEkle,
    this.tarayicida,
    this.linktenEkle,
  });

  final AppState Function() durum;

  /// Menüdeki ekranı açar (`ekranlar` anahtarlarından biri).
  final void Function(String ekran) ekranAc;
  final void Function(AsistanFiltre f) mulkFiltrele;
  final void Function(int id) mulkSec;
  final void Function(int id) musteriSec;

  /// Araç kaydındaki bir işi açar; yetki yoksa false.
  final bool Function(String id) aracAc;
  final bool Function() internetAcik;

  /// Program içi tarayıcıda adresi açar.
  final void Function(Uri adres) webAc;

  /// Açık tarayıcı sayfasının yazısı; açık sayfa yoksa null.
  final Future<String?> Function() sayfaMetni;

  /// Açık sayfadaki ilanı yeni mülk formuna doldurur; doldurulan alan sayısı.
  final Future<int?> Function() ilaniPortfoyeEkle;

  /// Şu an tarayıcı sayfası mı görünüyor ("mülkü ekle" açık ilanı mı kastediyor).
  final bool Function()? tarayicida;

  /// Linkteki ilanı okuyup dolu mülk formunu açar; sonucun kısa özeti, vazgeçilirse null.
  final Future<String?> Function(Uri link)? linktenEkle;
}

/// Asistanın portföye uyguladığı süzgeç; kullanıcı ekranda tek dokunuşla kaldırabilir.
class AsistanFiltre {
  const AsistanFiltre({this.konum = '', this.islem = '', this.tur = ''});
  final String konum, islem, tur;

  bool uyar(Mulk m) {
    if (islem.isNotEmpty && m.islem != islem) return false;
    if (tur.isNotEmpty && m.tur != tur) return false;
    if (konum.isNotEmpty && !asistanIcerir('${m.konum} ${m.baslik}', konum)) return false;
    return true;
  }

  bool get bos => konum.isEmpty && islem.isEmpty && tur.isEmpty;
}

/// Türkçe büyük-küçük harf ve şapka farkı gözetmeden arar.
bool asistanIcerir(String metin, String aranan) {
  String sade(String s) => IlanAyikla.kucuk(s)
      .replaceAll('â', 'a')
      .replaceAll('î', 'i')
      .replaceAll('û', 'u')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final a = sade(aranan);
  return a.isEmpty || sade(metin).contains(a);
}

const ekranlar = [
  'bugun',
  'portfoy',
  'musteriler',
  'ajanda',
  'harita',
  'mesajlar',
  'piyasa',
  'gelir',
  'belgeler',
  'araclar',
  'profil',
];

/// Asistanın aletleri. [yapilan] her başarılı işin kısa adını toplar (sohbette rozet olarak görünür).
List<ToolDefinition> asistanAletleri(AsistanBaglam b, List<String> yapilan) {
  String yazi(Mulk m) => [
    m.baslik.isEmpty ? '#${m.id}' : m.baslik,
    if (m.konum.isNotEmpty) m.konum,
    m.islem,
    m.tur,
    if (m.fiyat > 0) '${m.fiyat.round()} TL',
  ].join(' | ');

  return [
    ToolDefinition(
      name: 'open_screen',
      description: 'Open a screen of the program from the left menu.',
      parameters: [ToolParam.enumType('screen', values: ekranlar, description: 'Screen to open', required: true)],
      handler: (p) async {
        final e = p.getRequiredString('screen');
        if (!ekranlar.contains(e)) return {'error': 'unknown screen'};
        b.ekranAc(e);
        yapilan.add('ekran:$e');
        return {'opened': e};
      },
    ),
    ToolDefinition(
      name: 'filter_properties',
      description:
          'Open the portfolio and show only matching properties. Use for requests like "show villas for sale in Yalikavak".',
      parameters: [
        ToolParam.string('location', description: 'Neighbourhood, district or city, empty for any'),
        ToolParam.enumType('deal', values: ['satilik', 'kiralik'], description: 'satilik = for sale, kiralik = for rent'),
        ToolParam.enumType('type', values: mulkTurleri.keys.toList(), description: 'Property type'),
      ],
      handler: (p) async {
        final f = AsistanFiltre(
          konum: p.getString('location') ?? '',
          islem: p.getString('deal') ?? '',
          tur: p.getString('type') ?? '',
        );
        final s = b.durum();
        final liste = s.mulkler.where(f.uyar).toList();
        b.mulkFiltrele(f);
        yapilan.add('filtre');
        return {'count': liste.length, 'first': [for (final m in liste.take(5)) yazi(m)]};
      },
    ),
    ToolDefinition(
      name: 'find_records',
      description: 'Search the user\'s properties or customers by name, phone, place or title.',
      parameters: [
        ToolParam.string('query', description: 'Text to search', required: true),
        ToolParam.enumType('kind', values: ['property', 'customer'], required: true),
      ],
      handler: (p) async {
        final q = p.getRequiredString('query');
        final s = b.durum();
        if (p.getRequiredString('kind') == 'customer') {
          final l = [
            for (final k in s.musteriler)
              if (asistanIcerir('${k.ad} ${k.telefon} ${k.notlar}', q)) k,
          ];
          if (l.length == 1 && l.first.id != null) {
            b.musteriSec(l.first.id!);
            yapilan.add('musteri');
          }
          return {
            'count': l.length,
            'results': [for (final k in l.take(8)) '${k.ad} | ${k.telefon} | ${k.tur}'],
            if (l.length == 1) 'opened': true,
          };
        }
        final l = [
          for (final m in s.mulkler)
            if (asistanIcerir('${m.baslik} ${m.konum} ${m.sokak} ${m.notlar} ${m.ada}/${m.parsel}', q)) m,
        ];
        if (l.length == 1 && l.first.id != null) {
          b.mulkSec(l.first.id!);
          yapilan.add('mulk');
        }
        return {'count': l.length, 'results': [for (final m in l.take(8)) yazi(m)], if (l.length == 1) 'opened': true};
      },
    ),
    ToolDefinition(
      name: 'list_appointments',
      description: 'List the user\'s appointments for a period.',
      parameters: [
        ToolParam.enumType('period', values: ['today', 'tomorrow', 'this_week', 'this_month'], required: true),
      ],
      handler: (p) async {
        final s = b.durum();
        final simdi = DateTime.now();
        final bugun = DateTime(simdi.year, simdi.month, simdi.day);
        final (bas, son) = switch (p.getRequiredString('period')) {
          'tomorrow' => (bugun.add(const Duration(days: 1)), bugun.add(const Duration(days: 2))),
          'this_week' => (
            bugun.subtract(Duration(days: bugun.weekday - 1)),
            bugun.add(Duration(days: 8 - bugun.weekday)),
          ),
          'this_month' => (DateTime(bugun.year, bugun.month), DateTime(bugun.year, bugun.month + 1)),
          _ => (bugun, bugun.add(const Duration(days: 1))),
        };
        final l = [
          for (final r in s.randevular)
            if (!r.baslangic.isBefore(bas) && r.baslangic.isBefore(son)) r,
        ]..sort((a, c) => a.baslangic.compareTo(c.baslangic));
        yapilan.add('randevu');
        return {
          'count': l.length,
          'appointments': [
            for (final r in l.take(12))
              '${r.baslangic.day}.${r.baslangic.month} ${r.baslangic.hour.toString().padLeft(2, '0')}:'
                  '${r.baslangic.minute.toString().padLeft(2, '0')} | ${r.gorunenBaslik}'
                  '${s.musteriById(r.musteriId) == null ? '' : ' | ${s.musteriById(r.musteriId)!.ad}'}'
                  '${r.yer.isEmpty ? '' : ' | ${r.yer}'}',
          ],
        };
      },
    ),
    ToolDefinition(
      name: 'office_summary',
      description: 'Counts of properties, customers, today\'s appointments and open reminders.',
      parameters: const [],
      handler: (p) async {
        final s = b.durum();
        final simdi = DateTime.now();
        bool bugun(DateTime d) => d.year == simdi.year && d.month == simdi.month && d.day == simdi.day;
        return {
          'properties': s.mulkler.length,
          'active_properties': s.mulkler.where((m) => m.durum == 'aktif').length,
          'for_sale': s.mulkler.where((m) => m.durum == 'aktif' && m.islem == 'satilik').length,
          'for_rent': s.mulkler.where((m) => m.durum == 'aktif' && m.islem == 'kiralik').length,
          'customers': s.musteriler.length,
          'appointments_today': s.randevular.where((r) => bugun(r.baslangic)).length,
          'open_reminders': s.hatirlaticilar.where((h) => !h.yapildi).length,
          'pro': s.isPro,
        };
      },
    ),
    ToolDefinition(
      name: 'start_task',
      description:
          'Start a task of the program. yeni_mulk = add property, yeni_musteri = add customer, randevu = add appointment, '
          'degerleme = valuation, kredi = loan, tapu = title deed fee, komisyon = commission, kira_artisi = rent increase, '
          'sozlesme = contracts, sahip_raporu = owner report, tabela = sign QR, rota = route, excel = Excel export, yedek = backup.',
      parameters: [
        ToolParam.enumType('task', values: [for (final a in araclar) a.id], required: true),
      ],
      handler: (p) async {
        final id = p.getRequiredString('task');
        if (aracBul(id) == null) return {'error': 'unknown task'};
        if (!b.aracAc(id)) return {'error': 'not allowed for this user'};
        yapilan.add('arac:$id');
        return {'started': id};
      },
    ),
    ToolDefinition(
      name: 'list_news',
      description:
          'Latest real estate news, regulation (Official Gazette) and ministry announcements from the program\'s news feed. '
          'Use it to answer "what changed in regulation", "any news today" and to summarise them.',
      parameters: [
        ToolParam.enumType('kind', values: ['all', 'mevzuat', 'bakanlik', 'haber', 'piyasa'],
            description: 'mevzuat = regulation, bakanlik = ministry, haber = news, piyasa = market'),
      ],
      handler: (p) async {
        final tur = p.getString('kind') ?? 'all';
        final l = [
          for (final h in YayinAkisi.ornek.haberler)
            if (tur == 'all' || h.tur == tur) h,
        ];
        yapilan.add('akis');
        return {
          'count': l.length,
          'items': [
            for (final h in l.take(12)) '${h.tarih.day}.${h.tarih.month}.${h.tarih.year} | ${h.tur} | ${h.baslik} | ${h.kaynak}',
          ],
        };
      },
    ),
    ToolDefinition(
      name: 'open_web',
      description: 'Open a web address or a web search inside the program\'s browser.',
      parameters: [
        ToolParam.string('url', description: 'Full address starting with https://, if known'),
        ToolParam.string('search', description: 'Words to search on the web, if no address'),
      ],
      handler: (p) async {
        if (!b.internetAcik()) return {'error': 'internet access is turned off in the assistant settings'};
        final url = (p.getString('url') ?? '').trim();
        final ara = (p.getString('search') ?? '').trim();
        final adres = asistanWebAdresi(url, ara);
        if (adres == null) return {'error': 'give url or search'};
        b.webAc(adres);
        yapilan.add('web');
        return {'opened': adres.toString()};
      },
    ),
    ToolDefinition(
      name: 'read_open_page',
      description: 'Read the text of the page open in the program\'s browser, to summarise or answer questions about it.',
      parameters: const [],
      handler: (p) async {
        if (!b.internetAcik()) return {'error': 'internet access is turned off'};
        final t = await b.sayfaMetni();
        if (t == null) return {'error': 'no page is open in the browser'};
        yapilan.add('sayfa');
        return {'text': t.length > 6000 ? t.substring(0, 6000) : t};
      },
    ),
    ToolDefinition(
      name: 'add_listing_from_page',
      description: 'Take the property listing on the open browser page and fill a new property form with it.',
      parameters: const [],
      handler: (p) async {
        final n = await b.ilaniPortfoyeEkle();
        if (n == null) return {'error': 'no page is open in the browser'};
        if (n == 0) return {'error': 'no listing details found on the page'};
        yapilan.add('ilan');
        return {'filled_fields': n, 'note': 'the form is open; the user checks and saves it'};
      },
    ),
  ];
}

/// Sık istenen işler modele sorulmadan tanınır (küçük model "nasıl eklerim" sorusunda yalnızca
/// anlatabiliyor). Tarayıcı açıkken "mülkü ekle" sayfadaki ilanı ekler ('sayfadan'). Türkçe ve
/// İngilizce kalıplar; bulunamazsa null döner ve soru modele gider.
String? asistanKisayol(String metin, {bool tarayicida = false}) {
  final k = ' ${IlanAyikla.kucuk(metin)} ';
  bool var_(List<String> l) => l.any(k.contains);
  final ekle = var_(['ekle', 'eklen', 'yeni ', 'oluştur', ' add', ' new ', ' create']);
  if (ekle && var_(['randevu', 'gösterim', 'appointment', 'meeting'])) return 'randevu';
  if (ekle && var_(['mülk', 'portföy', 'portfoy', 'ilan', 'daire', 'villa', 'arsa', 'property', 'listing'])) {
    return tarayicida && !k.contains('yeni ') && !k.contains(' new ') ? 'sayfadan' : 'yeni_mulk';
  }
  if (ekle && var_(['müşteri', 'musteri', 'alıcı', 'kiracı', 'customer', 'client'])) return 'yeni_musteri';
  // Tarayıcıda bir ilan açıkken "bunu ekle", "programa aktar".
  if (tarayicida && (ekle || k.contains('aktar')) && var_([' bunu ', ' şunu ', 'programa', 'listeye', ' this '])) return 'sayfadan';
  if (var_(['yedek al', 'yedekle', 'yedek nasıl', 'backup', 'back up'])) return 'yedek';
  return null;
}

/// Mesajdaki ilan linki. [bekleniyor]: asistan az önce link istedi, "www." ile başlayan da alınır.
/// Beklenmiyorken yalnızca tek başına yapıştırılan ya da "ekle" denen link sayılır (ör. "şu haberi
/// özetle https://…" modele gider).
Uri? asistanIlanLinki(String metin, {required bool bekleniyor}) {
  final t = metin.trim();
  final s = RegExp(bekleniyor ? r'(?:https?://|www\.)\S+' : r'https?://\S+', caseSensitive: false).stringMatch(t);
  if (s == null) return null;
  if (!bekleniyor && s != t && !RegExp(r'\b(ekle|add)').hasMatch(IlanAyikla.kucuk(t))) return null;
  return asistanWebAdresi(s, '');
}

/// Adres ya da arama sözcüklerinden tarayıcı adresi. Yalnızca http(s) kabul edilir.
Uri? asistanWebAdresi(String url, String ara) {
  if (url.isNotEmpty) {
    final u = Uri.tryParse(url.contains('://') ? url : 'https://$url');
    if (u != null && (u.scheme == 'https' || u.scheme == 'http') && u.host.contains('.')) return u;
  }
  if (ara.isNotEmpty) return Uri.https('duckduckgo.com', '/', {'q': ara});
  return null;
}
