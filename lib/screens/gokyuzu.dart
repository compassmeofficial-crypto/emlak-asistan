import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Güneşin doğuş ve batış saatini (yerel saat) hesaplar. Konum bilgisi istemez:
/// Türkiye'nin ortası (enlem 39°, boylam 35°) esas alınır, doğu-batı farkı en çok ~30 dk eder;
/// gündüz/gece geçişi bu yüzden ±30 dk'lık yumuşak bir geçiştir. NOAA'nın yaklaşık formülü.
class GunesZamani {
  static const _lat = 39.0, _lon = 35.0;

  /// (doğuş, batış) — verilen günün yerel saatinde.
  static (DateTime, DateTime) hesapla(DateTime gun) {
    final n = DateTime(gun.year, gun.month, gun.day).difference(DateTime(gun.year, 1, 1)).inDays + 1;
    final g = 2 * math.pi / 365 * (n - 1);
    final eq = 229.18 *
        (0.000075 +
            0.001868 * math.cos(g) -
            0.032077 * math.sin(g) -
            0.014615 * math.cos(2 * g) -
            0.040849 * math.sin(2 * g));
    final dec = 0.006918 -
        0.399912 * math.cos(g) +
        0.070257 * math.sin(g) -
        0.006758 * math.cos(2 * g) +
        0.000907 * math.sin(2 * g) -
        0.002697 * math.cos(3 * g) +
        0.00148 * math.sin(3 * g);
    const la = _lat * math.pi / 180;
    final c = math.cos(90.833 * math.pi / 180) / (math.cos(la) * math.cos(dec)) -
        math.tan(la) * math.tan(dec);
    final h = math.acos(c.clamp(-1.0, 1.0)) * 180 / math.pi;
    final dogUtc = 720 - 4 * (_lon + h) - eq; // dakika (UTC)
    final batUtc = 720 - 4 * (_lon - h) - eq;
    final gece = DateTime.utc(gun.year, gun.month, gun.day);
    DateTime yerel(double dk) =>
        gece.add(Duration(seconds: (dk * 60).round())).toLocal();
    return (yerel(dogUtc), yerel(batUtc));
  }

  /// 0 = tam gece, 1 = tam gündüz; doğuş ve batış çevresinde ±30 dk'da yumuşak geçiş.
  static double faz(DateTime simdi) {
    final (dog, bat) = hesapla(simdi);
    double yumusak(double x) {
      final k = x.clamp(0.0, 1.0);
      return k * k * (3 - 2 * k);
    }

    final dk = simdi.difference(dog).inSeconds / 60.0; // doğuştan beri
    final bk = simdi.difference(bat).inSeconds / 60.0; // batıştan beri
    if (dk < -30) return 0;
    if (dk < 30) return yumusak((dk + 30) / 60);
    if (bk < -30) return 1;
    if (bk < 30) return 1 - yumusak((bk + 30) / 60);
    return 0;
  }
}

/// Saat kartının arka planı: gündüz parlak güneş ve bulutlar, gece yıldızlar ve dolunay.
/// Güneş/ayın üzerine ortalanan logo emblemi: kartın sağında, selam ve saatin yanındaki boş alanı doldurur.
/// Sağ kenara uzaklığı içerik sol boşluğuyla aynıdır (20 dp); dikeyde kart üstü ile randevu satırı
/// arasına ortalanır, randevu satırına ve kart kenarına taşmaz.
const double kEmblemGenislik = 112;
const double kEmblemYukseklik = kEmblemGenislik * 387 / 360; // assets/logo/amblem_ikon.png oranı
const double kEmblemSagBosluk = 20 + kEmblemGenislik / 2; // merkezin kartın sağ kenarına uzaklığı
const double kEmblemMerkezY = 82; // merkezin kartın üstünden uzaklığı

Offset gokyuzuMerkez(Size s) => Offset(s.width - kEmblemSagBosluk, kEmblemMerkezY);

class GokyuzuPainter extends CustomPainter {
  GokyuzuPainter({required this.faz, required this.zaman, this.hareketli = true})
      : super(repaint: zaman);

  final double faz; // 0 gece .. 1 gündüz
  final Animation<double> zaman; // 0..1, 120 sn'de bir tur
  final bool hareketli;

  static const _geceUst = Color(0xFF0A1633);
  static const _geceAlt = Color(0xFF040A1A);
  static const _gunUst = Color(0xFF2C78CC);
  static const _gunAlt = Color(0xFF74B9EE);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final t = hareketli ? zaman.value * 120 : 0.0;
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(_geceUst, _gunUst, faz)!, Color.lerp(_geceAlt, _gunAlt, faz)!],
        ).createShader(rect),
    );

    final merkez = gokyuzuMerkez(size);
    final cx = merkez.dx, cy = merkez.dy;

    if (faz < 1) {
      final a = 1 - faz;
      // Yıldızlar
      final r = math.Random(7);
      for (var i = 0; i < 46; i++) {
        final x = r.nextDouble() * w;
        final y = r.nextDouble() * h * 0.85;
        final boy = 0.6 + r.nextDouble() * 1.3;
        final parilti = hareketli ? 0.55 + 0.45 * math.sin(t * 2 * math.pi / (4 + i % 5) + i) : 0.8;
        canvas.drawCircle(Offset(x, y), boy,
            Paint()..color = Colors.white.withValues(alpha: (0.85 * parilti * a).clamp(0.0, 1.0)));
      }
      // Ay ışığı: soğuk hale (disk, üstüne ortalanan logo emblemiyle birlikte durur)
      canvas.drawCircle(
        Offset(cx, cy),
        78,
        Paint()
          ..shader = RadialGradient(colors: [
            const Color(0xFFDDE6FF).withValues(alpha: 0.38 * a),
            const Color(0x00DDE6FF),
          ]).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 78)),
      );
      // Halkanın içi gökyüzünü göstersin diye sert disk yok: yumuşak, kenarsız ay ışığı.
      canvas.drawCircle(
        Offset(cx, cy),
        34,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFFCEB).withValues(alpha: 0.50 * a),
              const Color(0x00FFFCEB),
            ],
            stops: const [0.2, 1],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 34)),
      );
    }

    if (faz > 0) {
      final a = faz;
      // Güneş: geniş hale ve dönen ışınlar (disk, üstüne ortalanan logo emblemiyle birlikte durur)
      canvas.drawCircle(
        Offset(cx, cy),
        96,
        Paint()
          ..shader = RadialGradient(colors: [
            const Color(0xFFFFF4C2).withValues(alpha: 0.55 * a),
            const Color(0x00FFF4C2),
          ]).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 96)),
      );
      final isin = Paint()
        ..color = const Color(0xFFFFE08A).withValues(alpha: 0.75 * a)
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      final don = t * 0.06;
      for (var i = 0; i < 16; i++) {
        final ac = don + i * math.pi / 8;
        const ic = 46.0;
        final dis = i.isEven ? 58.0 : 52.0;
        canvas.drawLine(Offset(cx + math.cos(ac) * ic, cy + math.sin(ac) * ic),
            Offset(cx + math.cos(ac) * dis, cy + math.sin(ac) * dis), isin);
      }
      // Sert disk yok: halkanın içinde sıcak, kenarsız güneş ışığı.
      canvas.drawCircle(
        Offset(cx, cy),
        34,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF4C2).withValues(alpha: 0.55 * a),
              const Color(0x00FFE08A),
            ],
            stops: const [0.2, 1],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 34)),
      );

      // Bulut: amblemin olduğu sağ uçta belirip sağa süzülür; selam ve ad yazısının üstüne gelmez.
      void bulut(double taban, double hiz, double y, double olcek) {
        const alan = kEmblemSagBosluk * 2;
        final yol = (taban + t * hiz) % alan;
        final x = w - alan + 28 + yol;
        final belir = (yol / 24).clamp(0.0, 1.0);
        final p = Paint()..color = Colors.white.withValues(alpha: 0.5 * a * belir);
        final gol = Paint()..color = const Color(0xFFB5D6F5).withValues(alpha: 0.35 * a * belir);
        for (final (dx, dy, r) in [(0.0, 0.0, 15.0), (16.0, -9.0, 19.0), (36.0, -2.0, 16.0), (22.0, 6.0, 15.0), (-4.0, 6.0, 11.0)]) {
          canvas.drawCircle(Offset(x + dx * olcek, y + dy * olcek + 3), r * olcek, gol);
        }
        for (final (dx, dy, r) in [(0.0, 0.0, 15.0), (16.0, -9.0, 19.0), (36.0, -2.0, 16.0), (22.0, 6.0, 15.0), (-4.0, 6.0, 11.0)]) {
          canvas.drawCircle(Offset(x + dx * olcek, y + dy * olcek), r * olcek, p);
        }
      }

      bulut(30, 2.2, h * 0.13, 0.9);
    }
  }

  @override
  bool shouldRepaint(GokyuzuPainter old) => old.faz != faz || old.hareketli != hareketli;
}
