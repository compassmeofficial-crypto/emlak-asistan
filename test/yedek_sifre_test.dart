// Şifreli yedek (.compass): yalnızca aynı anahtarla açılır, zip programıyla okunamaz,
// bozulursa hiçbir şey yazılmadan reddedilir; eski zip yedekler açılmaya devam eder.
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/yedek.dart';
import 'package:emlak_asistan/yedek_sifre.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late Directory kok;
var _sayac = 0;

Future<AppState> yeniDurum() async {
  final s = AppState(await Db.open(path: p.join(kok.path, 'db${_sayac++}.db')));
  await s.load();
  await s.setPro(true);
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('yedek_sifre_');
    final belge = await Directory(p.join(kok.path, 'belge')).create();
    final gecici = await Directory(p.join(kok.path, 'gecici')).create();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => switch (call.method) {
        'getTemporaryDirectory' => gecici.path,
        'getApplicationDocumentsDirectory' => belge.path,
        'getApplicationSupportDirectory' => belge.path,
        _ => null,
      },
    );
  });

  tearDown(() => YedekSifre.testGizli = null);
  tearDownAll(() async {
    if (await kok.exists()) await kok.delete(recursive: true);
  });

  Future<File> yedekAl() async {
    final a = await yeniDurum();
    await a.saveMusteri(Musteri(ad: 'Gizli Müşteri', telefon: '05551112233'));
    return (await Yedek.olustur(a)).dosya!;
  }

  test('anahtar varsa yedek .compass olur, zip olarak açılmaz, uygulamada geri yüklenir', () async {
    YedekSifre.testGizli = 'deneme-anahtari';
    final f = await yedekAl();
    expect(p.extension(f.path), '.compass');
    expect(await YedekSifre.sifreliMi(f), isTrue);
    // Zip olarak açılamaz: çözücü ya hata verir ya da tek dosya bulamaz.
    List<ArchiveFile> zipDosyalari() {
      try {
        return ZipDecoder().decodeBytes(f.readAsBytesSync()).files;
      } catch (_) {
        return const [];
      }
    }

    expect(zipDosyalari(), isEmpty);
    expect(String.fromCharCodes(f.readAsBytesSync()).contains('Gizli Müşteri'), isFalse);

    final b = await yeniDurum();
    final o = await Yedek.ac(f);
    await Yedek.geriYukle(b, o);
    await o.temizle();
    expect(b.musteriler.map((m) => m.ad), contains('Gizli Müşteri'));
  });

  test('başka anahtarla alınmış yedek açılmaz', () async {
    YedekSifre.testGizli = 'birinci';
    final f = await yedekAl();
    YedekSifre.testGizli = 'ikinci';
    await expectLater(Yedek.ac(f), throwsA(isA<FormatException>()));
  });

  test('tek baytı değişen yedek reddedilir', () async {
    YedekSifre.testGizli = 'deneme-anahtari';
    final f = await yedekAl();
    final b = f.readAsBytesSync();
    b[b.length ~/ 2] ^= 0xFF;
    f.writeAsBytesSync(b);
    await expectLater(Yedek.ac(f), throwsA(isA<FormatException>()));
  });

  test('anahtar yoksa yedek eskisi gibi zip kalır ve açılır', () async {
    YedekSifre.testGizli = '';
    final f = await yedekAl();
    expect(p.extension(f.path), '.zip');
    final o = await Yedek.ac(f);
    await o.temizle();
  });

  test('eski zip yedek, anahtarlı sürümde de açılır', () async {
    YedekSifre.testGizli = '';
    final f = await yedekAl();
    final eski = await f.copy(p.join(kok.path, 'eski.zip'));
    YedekSifre.testGizli = 'deneme-anahtari';
    final b = await yeniDurum();
    final o = await Yedek.ac(eski);
    await Yedek.geriYukle(b, o);
    await o.temizle();
    expect(b.musteriler.map((m) => m.ad), contains('Gizli Müşteri'));
  });
}
