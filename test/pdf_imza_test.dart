import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/services/pdf_imza.dart';
import 'package:emlak_asistan/services/pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PdfImza.sirketSatirlari', () {
    test('önce ofis, sonra ad ve telefon', () {
      expect(PdfImza.sirketSatirlari('Ayşe Kaya', 'Kaya Emlak', '0532 111 22 33'),
          ['Kaya Emlak', 'Ayşe Kaya · 0532 111 22 33']);
    });

    test('boş alanlar atlanır, boşluklar kırpılır', () {
      expect(PdfImza.sirketSatirlari('  Ayşe  ', '', ''), ['Ayşe']);
      expect(PdfImza.sirketSatirlari('', ' Kaya Emlak ', ''), ['Kaya Emlak']);
      expect(PdfImza.sirketSatirlari('', '', '0532'), ['0532']);
    });

    test('hiçbiri yoksa satır yoktur', () {
      expect(PdfImza.sirketSatirlari('', '  ', ''), isEmpty);
    });
  });

  group('PdfImza.blok', () {
    const n = pw.TextStyle(fontSize: 9);
    const k = pw.TextStyle(fontSize: 9);

    test('ücretsizde logo bloğu gelir (bilgi girilmemiş olsa bile)', () async {
      final w = await PdfImza.blok(
          ucretsiz: true, danisman: '', ofis: '', telefon: '', normal: n, kalin: k);
      expect(w, isA<pw.Padding>());
    });

    test('Pro\'da bilgi girilmişse şirket bloğu gelir', () async {
      final w = await PdfImza.blok(
          ucretsiz: false, danisman: 'Ayşe', ofis: 'Kaya Emlak', telefon: '0532', normal: n, kalin: k);
      expect(w, isA<pw.Padding>());
    });

    test('Pro\'da hiçbir bilgi yoksa boş kutu gelir, logo basılmaz', () async {
      final w = await PdfImza.blok(
          ucretsiz: false, danisman: '', ofis: '', telefon: '', normal: n, kalin: k);
      expect(w, isA<pw.SizedBox>());
    });
  });

  group('Sunum PDF imzası', () {
    final m = Mulk(
        baslik: 'Çankaya 3+1', tur: 'daire', il: 'Ankara', ilce: 'Çankaya',
        m2: 135, oda: 3, kat: 4, toplamKat: 8, binaYasi: 6, fiyat: 7100000);

    Future<List<int>> uret(bool ucretsiz) => PdfService.propertyPdfBytes(
        mulk: m, danisman: 'Ayşe Kaya', ofis: 'Kaya Emlak', telefon: '0532 111 22 33', imza: ucretsiz);

    test('ücretsiz ve Pro çıktısı birbirinden farklıdır ve ikisi de geçerli PDF\'tir', () async {
      final u = await uret(true);
      final p = await uret(false);
      expect(String.fromCharCodes(u.take(5)), '%PDF-');
      expect(String.fromCharCodes(p.take(5)), '%PDF-');
      expect(u, isNot(equals(p)));
    });
  });
}
