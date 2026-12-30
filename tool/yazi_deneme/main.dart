// Windows'ta yazı çizimi denemesi (programa girmez): aynı harfler çok sayıda boyda çizilir,
// boş kalan harf var mı diye resmin pikselleri sayılır. Sonuç: <motor>.txt ve <motor>.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

const harfler = 'ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZabcçdefgğhıijklmnoöprsştuüvyz0123456789.,₺/²%';
const boylar = [11.0, 12.0, 13.0, 14.0, 16.0, 17.0, 18.0, 20.0, 22.0, 24.0, 28.0, 34.0];
const hucre = 44.0;
final anahtar = GlobalKey();

void main(List<String> a) => runApp(Deneme(a.isEmpty ? 'motor' : a.first.replaceAll('-', '')));

class Deneme extends StatefulWidget {
  const Deneme(this.ad, {super.key});
  final String ad;
  @override
  State<Deneme> createState() => _DenemeState();
}

class _DenemeState extends State<Deneme> {
  int tur = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _calis());
  }

  Future<void> _calis() async {
    final rapor = StringBuffer();
    var toplam = 0;
    for (var i = 0; i < 60; i++) {
      setState(() => tur = i);
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      if (i % 10 != 9) continue;
      final sinir = anahtar.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final resim = await sinir.toImage();
      final b = (await resim.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final eksik = <String>[];
      final h = harfler.split('');
      for (var s = 0; s < boylar.length; s++) {
        for (var k = 0; k < h.length; k++) {
          var dolu = 0;
          for (var y = (s * hucre).toInt(); y < (s + 1) * hucre; y++) {
            for (var x = (k * hucre).toInt(); x < (k + 1) * hucre; x++) {
              if (b.getUint8((y * resim.width + x) * 4) > 128) dolu++;
            }
          }
          if (dolu < 2) eksik.add('${h[k]}@${boylar[s].toInt()}');
        }
      }
      toplam += eksik.length;
      rapor.writeln('tur ${i + 1}: ${eksik.length} boş harf ${eksik.take(60).join(' ')}');
      final png = (await resim.toByteData(format: ui.ImageByteFormat.png))!;
      await File('${widget.ad}-${i + 1}.png').writeAsBytes(png.buffer.asUint8List());
    }
    rapor.writeln('TOPLAM $toplam (${harfler.length * boylar.length} harf x 6 ölçüm)');
    await File('${widget.ad}.txt').writeAsString(rapor.toString());
    exit(0);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Material(
          color: const Color(0xFF0B1220),
          child: Stack(children: [
            // Bellekteki harf resmini doldurup büyüten değişken yazılar (renkli simgeler dahil).
            Positioned.fill(
              child: Wrap(children: [
                for (var n = 0; n < 14; n++)
                  Text('Devlet verisine göre tahmini değer ₺85.869 😀🏠 ',
                      style: TextStyle(
                          fontFamily: n.isEven ? 'DejaVuSerif' : 'DejaVu',
                          fontWeight: n % 3 == 0 ? FontWeight.w700 : FontWeight.w400,
                          color: const Color(0x33FFFFFF),
                          fontSize: 9 + n * 2.3 + tur * 0.37)),
              ]),
            ),
            OverflowBox(
              alignment: Alignment.topLeft,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: RepaintBoundary(
                key: anahtar,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final s in boylar)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      for (final h in harfler.split(''))
                        SizedBox(
                          width: hucre,
                          height: hucre,
                          child: Center(
                            child: Text(h,
                                style: TextStyle(
                                    fontFamily: 'DejaVuSerif',
                                    fontWeight: FontWeight.w700,
                                    fontSize: s,
                                    height: 1.15,
                                    // Her turda yeniden çizilsin.
                                    color: Color.fromARGB(255, 255, 255, 200 + tur % 50))),
                          ),
                        ),
                    ]),
                ]),
              ),
            ),
          ]),
        ),
      );
}
