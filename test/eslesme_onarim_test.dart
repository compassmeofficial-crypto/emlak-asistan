// Karekodla eşleşmenin aksadığı durumlar: ağ sonradan bağlanınca, bilgisayar telefonu unutunca, bilgi tutmayınca.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'telefon_1_0_20/tel_istemci.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final asilAg = TelSunucu.agOku;
  tearDown(() => TelSunucu.agOku = asilAg);

  test('karekoddaki adresler: gerçek ağ önce, sanal bağdaştırıcı sonra, otomatik adres hiç', () {
    expect(
      TelSunucu.adresSec([
        ('VirtualBox Host-Only Network', '192.168.56.1'),
        ('vEthernet (WSL)', '172.20.0.1'),
        ('Ethernet 2', '169.254.10.10'),
        ('Ethernet', '10.0.0.8'),
        ('Wi-Fi', '192.168.1.20'),
      ]),
      ['192.168.1.20', '10.0.0.8', '192.168.56.1'],
    );
    expect(TelSunucu.adresSec(const []), isEmpty);
  });

  group('telefon ve program', () {
    late Directory kok;
    late AppState pc, tel;
    final sun = TelSunucu.ornek, ist = TelIstemci.ornek;

    setUp(() async {
      HttpOverrides.global = null;
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      kok = await Directory.systemTemp.createTemp('onarim_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => kok.path,
      );
      FotoDeposu.klasoruUnut();
      Future<AppState> ac(String ad) async {
        final s = AppState(await Db.open(path: p.join(kok.path, ad)));
        await s.load();
        for (final e in {'ad': 'Örnek Yönetici', 'ofis': 'Örnek Emlak', 'telefon': '0555 000 00 00', 'yetki_no': '3400001'}.entries) {
          await s.setAyar(e.key, e.value);
        }
        return s;
      }

      pc = await ac('pc.db');
      tel = await ac('tel.db');
    });

    tearDown(() async {
      ist.dinlemeyiBirak();
      await sun.durdur();
      await pc.db.db.close();
      await tel.db.db.close();
      await kok.delete(recursive: true);
    });

    Future<String?> esles() async {
      final (h, _) = await ist.tanis(sun.karekod);
      if (h != null) return h;
      final onay = ist.onayla();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      sun.talep.value!.bilgisayarKarari(true);
      return onay;
    }

    test('program açılınca ağ yoksa, ağ gelince karekod adresi taşır ve eşleşir', () async {
      final gercek = await asilAg();
      TelSunucu.agOku = () async => const [];
      await sun.baslat(pc);
      await ist.baslat(tel);
      expect(TelSabit.coz(sun.karekod)!['a'], isEmpty);
      TelSunucu.agOku = () async => gercek;
      var haber = 0;
      void say() => haber++;
      sun.addListener(say);
      await sun.agiYenile();
      await sun.agiYenile(); // değişmediyse ekran yeniden çizilmez
      sun.removeListener(say);
      expect(haber, 1);
      expect(TelSabit.coz(sun.karekod)!['a'], isNotEmpty);
      // Ağ bir anlığına koparsa son adres karekodda kalır.
      TelSunucu.agOku = () async => const [];
      await sun.agiYenile();
      expect(TelSabit.coz(sun.karekod)!['a'], isNotEmpty);
      expect(await esles(), isNull);
      expect(sun.eslesen, greaterThan(0));
    });

    test('bilgisayar telefonu unutunca "kapalı" denmez, yeniden taratılması istenir; taratınca kayıtlar geçer', () async {
      await sun.baslat(pc);
      await ist.baslat(tel);
      expect(await esles(), isNull);
      await ist.esitle();
      expect(ist.durum, 'bagli');
      // Ofise katılma ve yedekten geri yükleme bu anahtarı değiştirir.
      await pc.setAyar('tel_anahtar', TelEsitleyici.yeniUuid());
      await ist.esitle();
      expect(ist.durum, 'taninmiyor');
      expect(await esles(), isNull);
      await pc.saveMusteri(Musteri(ad: 'Yeniden eşleşince geldi'));
      await ist.esitle();
      expect(ist.durum, 'bagli');
      await tel.load();
      expect(tel.musteriler.map((m) => m.ad), contains('Yeniden eşleşince geldi'));
      // Program gerçekten kapalıysa yine "bilgisayar kapalı" denir.
      await sun.durdur();
      await ist.esitle();
      expect(ist.durum, 'cevrimdisi');
    });

    test('bilgisi tutmayan deneme sayfada kalıcı uyarı bırakmaz; düzeltince eşleşir', () async {
      await sun.baslat(pc);
      await ist.baslat(tel);
      await tel.setAyar('ad', 'Başka Ad');
      expect(await esles(), 'yetkisiz');
      expect(ist.farkliAlanlar, ['ad']);
      expect(ist.durum, isNot('yetkisiz'));
      await tel.setAyar('ad', 'Örnek Yönetici');
      expect(await esles(), isNull);
    });
  });
}
