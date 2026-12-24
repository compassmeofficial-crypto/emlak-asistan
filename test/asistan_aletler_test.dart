import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/asistan/asistan_motor.dart';
// Windows yardım asistanının aletleri: model olmadan, aletlerin programda doğru işi yapıp yapmadığı.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/asistan/asistan_aletler.dart';
import 'package:emlak_asistan/masaustu/asistan/ilan_cek.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppState s;
  late List<String> olay;
  late bool internet;
  late AsistanBaglam b;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    final kok = await Directory.systemTemp.createTemp('asistan');
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    final simdi = DateTime.now();
    s.mulkler = [
      Mulk(id: 1, baslik: 'Deniz manzaralı', tur: 'villa', islem: 'satilik', ilce: 'Bodrum', mahalle: 'Yalıkavak'),
      Mulk(id: 2, baslik: 'Havuzlu', tur: 'villa', islem: 'kiralik', ilce: 'Bodrum', mahalle: 'Yalıkavak'),
      Mulk(id: 3, baslik: '2+1', tur: 'daire', islem: 'satilik', ilce: 'Bodrum', mahalle: 'Gümbet'),
    ];
    s.musteriler = [Musteri(id: 7, ad: 'Ahmet Yılmaz', telefon: '05321112233'), Musteri(id: 8, ad: 'Ayşe Demir')];
    s.randevular = [
      Randevu(id: 1, baslik: 'Gösterim', baslangic: DateTime(simdi.year, simdi.month, simdi.day, 23, 0), musteriId: 7),
      Randevu(id: 2, baslik: 'Eski', baslangic: simdi.subtract(const Duration(days: 40))),
    ];
    olay = [];
    internet = true;
    b = AsistanBaglam(
      durum: () => s,
      ekranAc: (e) => olay.add('ekran $e'),
      mulkFiltrele: (f) => olay.add('filtre ${f.konum}/${f.islem}/${f.tur}'),
      mulkSec: (i) => olay.add('mulk $i'),
      musteriSec: (i) => olay.add('musteri $i'),
      aracAc: (i) {
        olay.add('arac $i');
        return i != 'yedek';
      },
      internetAcik: () => internet,
      webAc: (u) => olay.add('web $u'),
      sayfaMetni: () async => null,
      ilaniPortfoyeEkle: () async => null,
    );
  });

  Future<Object?> calistir(String ad, Map<String, dynamic> girdi, [List<String>? yapilan]) {
    final alet = asistanAletleri(b, yapilan ?? []).firstWhere((t) => t.name == ad);
    return alet.handler!(ToolParams(girdi));
  }

  test('Türkçe harf ve şapka farkı aramayı bozmaz', () {
    expect(asistanIcerir('Yalıkavak, Bodrum', 'YALIKAVAK'), isTrue);
    expect(asistanIcerir('İstanbul', 'istanbul'), isTrue);
    expect(asistanIcerir('Kâğıthane', 'kağıthane'), isTrue);
    expect(asistanIcerir('Gümbet', 'yalıkavak'), isFalse);
  });

  test('portföy süzgeci konum, işlem ve türe göre çalışır, ekranı açar', () async {
    final yapilan = <String>[];
    final r = await calistir('filter_properties', {'location': 'yalıkavak', 'deal': 'satilik', 'type': 'villa'}, yapilan)
        as Map<String, Object?>;
    expect(r['count'], 1);
    expect(olay, ['filtre yalıkavak/satilik/villa']);
    expect(yapilan, ['filtre']);
  });

  test('tek müşteri bulununca kaydı açar, birden çoksa yalnızca listeler', () async {
    var r = await calistir('find_records', {'query': 'ahmet', 'kind': 'customer'}) as Map<String, Object?>;
    expect(r['count'], 1);
    expect(olay, ['musteri 7']);
    olay.clear();
    r = await calistir('find_records', {'query': 'yalıkavak', 'kind': 'property'}) as Map<String, Object?>;
    expect(r['count'], 2);
    expect(olay, isEmpty);
  });

  test('bugünün randevuları yalnızca bugünü verir', () async {
    final r = await calistir('list_appointments', {'period': 'today'}) as Map<String, Object?>;
    expect(r['count'], 1);
    expect((r['appointments'] as List).single, contains('Ahmet Yılmaz'));
  });

  test('bilinmeyen ekran ya da iş reddedilir, yetkisiz iş başlamaz', () async {
    expect(await calistir('open_screen', {'screen': 'yok'}), {'error': 'unknown screen'});
    expect(await calistir('start_task', {'task': 'olmayan'}), {'error': 'unknown task'});
    expect(await calistir('start_task', {'task': 'yedek'}), {'error': 'not allowed for this user'});
    expect(await calistir('start_task', {'task': 'yeni_musteri'}), {'started': 'yeni_musteri'});
  });

  test('internet kapalıyken web aletleri çalışmaz', () async {
    internet = false;
    final r = await calistir('open_web', {'search': 'bodrum kira'}) as Map<String, Object?>;
    expect(r.containsKey('error'), isTrue);
    expect(olay, isEmpty);
  });

  test('web adresi: yalnızca http(s); arama sözcükleri arama sayfasına gider', () {
    expect(asistanWebAdresi('tkgm.gov.tr', '')?.toString(), 'https://tkgm.gov.tr');
    expect(asistanWebAdresi('javascript:alert(1)', ''), isNull);
    expect(asistanWebAdresi('file:///C:/gizli.txt', ''), isNull);
    expect(asistanWebAdresi('', 'kira artışı')?.host, 'duckduckgo.com');
  });

  test('sayfadaki ilan yazısı yeni mülk formuna dönüşür', () {
    final m = ilanAktarimi({'metin': 'Satılık Villa\n4+1\n250 m²\nFiyat: 12.500.000 TL\nBodrum / Yalıkavak'})?.mulk;
    expect(m, isNotNull);
    expect(m!.id, isNull);
    expect(m.fiyat, 12500000);
    expect(ilanAktarimi({'metin': 'Merhaba dünya'}), isNull);
  });

  test('sık işler modele sorulmadan tanınır', () {
    expect(asistanKisayol('PORTFÖY NASIL EKLERİM'), 'yeni_mulk');
    expect(asistanKisayol('yeni ilan girmek istiyorum, ekle'), 'yeni_mulk');
    expect(asistanKisayol('müşteri nasıl eklenir'), 'yeni_musteri');
    expect(asistanKisayol('randevu ekle'), 'randevu');
    expect(asistanKisayol('Yalıkavak villa için randevu ekle'), 'randevu');
    expect(asistanKisayol('Yedek nasıl alınır?'), 'yedek');
    expect(asistanKisayol('add a new customer'), 'yeni_musteri');
    expect(asistanKisayol('Bu hafta neler var?'), isNull);
    expect(asistanKisayol('müşterilerimi göster'), isNull);
  });

  test('linkten ekleme: "mülk ekle" link ister, yapıştırılınca ekler', () async {
    final m = AsistanMotor.ornek;
    final linkler = <Uri>[];
    String? sonuc = '9 alan alındı';
    final bl = AsistanBaglam(
      durum: () => s,
      ekranAc: (_) {},
      mulkFiltrele: (_) {},
      mulkSec: (_) {},
      musteriSec: (_) {},
      aracAc: (i) {
        olay.add('arac $i');
        return true;
      },
      internetAcik: () => true,
      webAc: (_) {},
      sayfaMetni: () async => null,
      ilaniPortfoyeEkle: () async => null,
      linktenEkle: (u) async {
        linkler.add(u);
        return sonuc;
      },
    );
    expect(await m.hizliYol('mülk ekle', bl), isTrue);
    expect(m.mesajlar.last.metin, L.t('asistan.link_iste'));
    expect(olay, isEmpty, reason: 'boş form açılmaz');
    expect(await m.hizliYol('al bakalım www.sahibinden.com/ilan/1234567890/detay', bl), isTrue);
    expect(linkler.single.host, 'www.sahibinden.com');
    expect(m.mesajlar.last.metin, sonuc);

    // Elle girmek isterse boş form.
    await m.hizliYol('mülk ekle', bl);
    expect(await m.hizliYol('elle gireceğim', bl), isTrue);
    expect(olay, ['arac yeni_mulk']);

    // İstemeden de: tek başına link ya da "şunu ekle <link>". Vazgeçilirse söyler.
    sonuc = null;
    expect(await m.hizliYol('https://www.hepsiemlak.com/x/123', bl), isTrue);
    expect(m.mesajlar.last.metin, L.t('asistan.link_vazgecildi'));
    expect(await m.hizliYol('şunu ekle https://a.com/1', bl), isTrue);
    expect(linkler, hasLength(3));

    // Link istemişken konu değişirse ve özet isteyen linkler modele gider.
    await m.hizliYol('mülk ekle', bl);
    expect(await m.hizliYol('bu hafta neler var?', bl), isFalse);
    expect(await m.hizliYol('özetle https://a.com/haber', bl), isFalse);
    expect(linkler, hasLength(3));
    m.mesajlar.clear();
  });
}
