import 'package:emlak_asistan/yedek.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('yedekKlasorAdi', () {
    test('numara başa gelir, özel karakterler atılır, Türkçe harf kalır', () {
      expect(yedekKlasorAdi(12, 'Şişli 3+1 / Daire'), '0012 - Şişli 31 Daire');
    });

    test('boş ya da yalnızca noktadan oluşan başlık yedek adına düşer', () {
      expect(yedekKlasorAdi(3, '   ', yedek: 'Mülk'), '0003 - Mülk');
      expect(yedekKlasorAdi(4, '...', yedek: 'Müşteri'), '0004 - Müşteri');
    });

    test('uzun başlık kısalır, aynı başlıklı kayıtlar numarayla ayrılır', () {
      final a = yedekKlasorAdi(1, 'a' * 100);
      expect(a.length, lessThanOrEqualTo(7 + 40));
      expect(yedekKlasorAdi(1, 'Daire'), isNot(yedekKlasorAdi(2, 'Daire')));
    });
  });

  group('yedekGuvenliYol', () {
    test('normal yollar kabul edilir', () {
      expect(yedekGuvenliYol('a/b.jpg'), 'a/b.jpg');
      expect(yedekGuvenliYol('./a/b.jpg'), 'a/b.jpg');
      expect(yedekGuvenliYol('a\\b.jpg'), 'a/b.jpg');
    });

    test('dışarı taşan ve mutlak yollar reddedilir', () {
      expect(yedekGuvenliYol('../x'), isNull);
      expect(yedekGuvenliYol('a/../../x'), isNull);
      expect(yedekGuvenliYol('/etc/passwd'), isNull);
      expect(yedekGuvenliYol('C:\\Windows\\x'), isNull);
      expect(yedekGuvenliYol(''), isNull);
    });
  });

  group('yedekMedyaCoz', () {
    test('ad ve tür okunur, bilinmeyen tür genel olur', () {
      final l = yedekMedyaCoz('[{"ad":"a.jpg","tur":"ic"},{"ad":"b.jpg","tur":"zzz"},{"ad":"c.jpg","tur":"dis"}]');
      expect(l.map((e) => e.ad), ['a.jpg', 'b.jpg', 'c.jpg']);
      expect(l.map((e) => e.tur), ['ic', 'genel', 'dis']);
    });

    test('eski biçim (yalnızca ad) genel sayılır', () {
      final l = yedekMedyaCoz('["x.jpg","y.jpg"]');
      expect(l.map((e) => e.tur), ['genel', 'genel']);
    });

    test('bozuk ya da boş veri boş liste verir', () {
      expect(yedekMedyaCoz('xx'), isEmpty);
      expect(yedekMedyaCoz(''), isEmpty);
      expect(yedekMedyaCoz(null), isEmpty);
      expect(yedekMedyaCoz('{"a":1}'), isEmpty);
    });
  });

  test('medyaKlasoru', () {
    expect(medyaKlasoru('ic'), 'ic-mekan');
    expect(medyaKlasoru('dis'), 'dis-mekan');
    expect(medyaKlasoru('genel'), 'genel');
    expect(medyaKlasoru('baska'), 'genel');
  });

  group('yedek durumu ve hatırlatma', () {
    final simdi = DateTime(2026, 12, 19, 12);

    test('durum metni', () {
      expect(yedekDurumMetni(null, simdi), 'Hiç yedek alınmadı');
      expect(yedekDurumMetni(simdi.subtract(const Duration(days: 3)), simdi), 'Son yedek: 3 gün önce');
      expect(yedekDurumMetni(simdi.subtract(const Duration(hours: 5)), simdi), 'Son yedek: 5 saat önce');
    });

    test('veri yoksa hatırlatma çıkmaz', () {
      expect(yedekHatirlatmaGerekli(null, simdi, 0), isFalse);
    });

    test('hiç yedek yoksa ya da 14 gün geçtiyse çıkar', () {
      expect(yedekHatirlatmaGerekli(null, simdi, 1), isTrue);
      expect(yedekHatirlatmaGerekli(simdi.subtract(const Duration(days: 13)), simdi, 5), isFalse);
      expect(yedekHatirlatmaGerekli(simdi.subtract(const Duration(days: 14)), simdi, 5), isTrue);
      // "Hayır" denince 3 gün sorulmaz.
      expect(yedekHatirlatmaGerekli(null, simdi, 5, soruldu: simdi.subtract(const Duration(days: 2))), isFalse);
      expect(yedekHatirlatmaGerekli(null, simdi, 5, soruldu: simdi.subtract(const Duration(days: 3))), isTrue);
    });
  });

  test('yedekBoyutMetni', () {
    expect(yedekBoyutMetni(500), '500 B');
    expect(yedekBoyutMetni(1536), '1,5 KB');
    expect(yedekBoyutMetni(5 * 1024 * 1024), '5,0 MB');
    expect(yedekBoyutMetni(3 * 1024 * 1024 * 1024), '3,0 GB');
  });
}
