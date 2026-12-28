// Arazi hesapları (tool/arazi_veri.py kullanır): 3 saniyelik hücre başına rakım, eğim ve denizin görülme oranı.
#include <math.h>
#include <stdint.h>
#include <stdlib.h>

#define YON 72
#define MENZIL 15000.0

// z: 1 saniyelik yükseklik (m), deniz: 1 = deniz, h x w; satır 0 kuzey. (r0,c0): ilk çıktı hücresinin sol üst pikseli.
// Çıktı: n x n hücre; rakim (m), egim (%), gorus (deniz görünen yön sayısı, 0-72; denizdeki hücre 255).
void hesapla(const float *z, const uint8_t *deniz, int h, int w, double enlem_ust, int r0, int c0, int n,
             int16_t *rakim, uint8_t *egim, uint8_t *gorus) {
  const double ky = 110574.0 / 3600;
  // Yakında deniz olmayan yerde ışın atılmaz.
  const int B = 36;
  int bh = h / B + 1, bw = w / B + 1;
  uint8_t *blok = calloc((size_t)bh * bw, 1);
  for (int r = 0; r < h; r++)
    for (int c = 0; c < w; c++)
      if (deniz[(size_t)r * w + c]) blok[(r / B) * bw + c / B] = 1;
#pragma omp parallel for schedule(dynamic, 8)
  for (int i = 0; i < n; i++) {
    double enlem = enlem_ust - (r0 + i * 3 + 1.5) / 3600;
    double kx = 111320.0 / 3600 * cos(enlem * M_PI / 180);
    double dr[YON], dc[YON];
    for (int a = 0; a < YON; a++) {
      dr[a] = -cos(a * 2 * M_PI / YON) / ky;
      dc[a] = sin(a * 2 * M_PI / YON) / kx;
    }
    for (int j = 0; j < n; j++) {
      int r = r0 + i * 3, c = c0 + j * 3, su = 0;
      double top = 0, eg = 0;
      for (int y = r; y < r + 3; y++)
        for (int x = c; x < c + 3; x++) {
          size_t o = (size_t)y * w + x;
          top += z[o];
          su += deniz[o];
          double gx = ((z[o - w + 1] + 2 * z[o + 1] + z[o + w + 1]) - (z[o - w - 1] + 2 * z[o - 1] + z[o + w - 1])) / (8 * kx);
          double gy = ((z[o + w - 1] + 2 * z[o + w] + z[o + w + 1]) - (z[o - w - 1] + 2 * z[o - w] + z[o - w + 1])) / (8 * ky);
          eg += sqrt(gx * gx + gy * gy);
        }
      size_t k = (size_t)i * n + j;
      double e = eg / 9 * 100;
      rakim[k] = (int16_t)lround(top / 9);
      egim[k] = e > 250 ? 250 : (uint8_t)lround(e);
      if (su >= 5) {
        gorus[k] = 255;
        continue;
      }
      int yakin = 0, g = (int)(MENZIL / (B * kx)) + 1;
      for (int y = r / B - g; y <= r / B + g && !yakin; y++)
        for (int x = c / B - g; x <= c / B + g; x++)
          if (y >= 0 && x >= 0 && y < bh && x < bw && blok[y * bw + x]) {
            yakin = 1;
            break;
          }
      int gor = 0;
      if (yakin) {
        // Göz 6 m yukarıda (ikinci kat). Yükseklik modeli bina ve ağaçları da içerir.
        double goz = top / 9 + 6;
        for (int a = 0; a < YON; a++) {
          double ufuk = -1e9;
          int acik = 0;
          for (double d = 50; d < MENZIL; d += d < 1500 ? 30 : d < 5000 ? 60 : 120) {
            int y = (int)(r + 1.5 + dr[a] * d), x = (int)(c + 1.5 + dc[a] * d);
            if (y < 0 || x < 0 || y >= h || x >= w) break;
            size_t o = (size_t)y * w + x;
            // Dünyanın eğriliği ve havanın kırması.
            double s = (z[o] - d * d * 0.87 / (2 * 6371000.0) - goz) / d;
            if (s >= ufuk) {
              ufuk = s;
              if (deniz[o] && ++acik == 3) {
                gor++;
                break;
              }
            }
          }
        }
      }
      gorus[k] = (uint8_t)gor;
    }
  }
  free(blok);
}
