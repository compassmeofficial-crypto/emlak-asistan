import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pc = {'ad': 'Raina Kara', 'ofis': 'Kara Gayrimenkul', 'telefon': '0532 111 22 33'};

  test('aynı bilgiler eşleşir; harf, boşluk ve numara biçimi önemsiz', () {
    expect(
      TelSunucu.profilFarki(
        telefonda: {'ad': '  RAİNA   kara ', 'ofis': 'KARA GAYRİMENKUL', 'telefon': '+90 (532) 111-22-33'},
        bilgisayarda: pc,
      ),
      isEmpty,
    );
  });

  test('farklı alanlar tek tek bildirilir', () {
    expect(
      TelSunucu.profilFarki(telefonda: {'ad': 'Selma Kara', 'ofis': 'Kara Gayrimenkul', 'telefon': ''}, bilgisayarda: pc),
      ['ad', 'telefon'],
    );
  });

  test('Türkçe I/ı farkı ayrı sayılır', () {
    expect(TelSunucu.profilFarki(telefonda: {'ad': 'IŞIL', 'ofis': '', 'telefon': ''}, bilgisayarda: {'ad': 'ışıl', 'ofis': '', 'telefon': ''}), isEmpty);
    expect(TelSunucu.profilFarki(telefonda: {'ad': 'Işıl', 'ofis': '', 'telefon': ''}, bilgisayarda: {'ad': 'İşil', 'ofis': '', 'telefon': ''}), ['ad']);
  });

  test('profil resmi: daha yeni olan kazanır, zaman yoksa resmi olan geçer', () {
    String? k(String tf, int tz, String pf, int pz) => TelSunucu.profilResmiKazanan(telFoto: tf, telZaman: tz, pcFoto: pf, pcZaman: pz);
    expect(k('a.jpg', 200, 'b.jpg', 100), 'tel');
    expect(k('a.jpg', 100, 'b.jpg', 200), 'pc');
    expect(k('', 300, 'b.jpg', 200), 'tel'); // telefonda resim kaldırıldı
    expect(k('a.jpg', 0, '', 0), 'tel');
    expect(k('', 0, 'b.jpg', 0), 'pc');
    expect(k('a.jpg', 0, 'b.jpg', 0), 'tel'); // ikisi de eski sürümden
    expect(k('a.jpg', 5, 'a.jpg', 9), isNull);
  });
}
