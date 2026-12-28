// Deniz manzarası, binalar hesaba katılarak (tool/manzara.py kullanır).
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define YON 72
#define F 6 // bina ızgarası yükseklik ızgarasından kaç kat ince (1/6 saniye, ~5 m)

// Binaları ızgaraya basar. b: orta x, y; ux, uy, wx, wy yarım kenarlar (ince piksel, y aşağı); boy (0,5 m).
void bas(const float *b, const uint8_t *boy, int64_t adet, uint8_t *g, int h, int w) {
  for (int64_t i = 0; i < adet; i++) {
    const float *p = b + 6 * i;
    double cx = p[0], cy = p[1], ux = p[2], uy = p[3], wx = p[4], wy = p[5], D = ux * wy - uy * wx;
    if (fabs(D) < 1e-9) continue;
    double ex = fabs(ux) + fabs(wx), ey = fabs(uy) + fabs(wy);
    int x0 = (int)floor(cx - ex), x1 = (int)ceil(cx + ex), y0 = (int)floor(cy - ey), y1 = (int)ceil(cy + ey), var = 0;
    for (int y = y0 < 0 ? 0 : y0; y <= y1 && y < h; y++)
      for (int x = x0 < 0 ? 0 : x0; x <= x1 && x < w; x++) {
        double dx = x + .5 - cx, dy = y + .5 - cy, s = (dx * wy - dy * wx) / D, t = (dy * ux - dx * uy) / D;
        if (fabs(s) > 1 || fabs(t) > 1) continue;
        uint8_t *o = g + (size_t)y * w + x;
        if (boy[i] > *o) *o = boy[i];
        var = 1;
      }
    // Piksel ortasına denk gelmeyen küçük bina kaybolmasın.
    int x = (int)floor(cx), y = (int)floor(cy);
    if (!var && x >= 0 && y >= 0 && x < w && y < h && boy[i] > g[(size_t)y * w + x]) g[(size_t)y * w + x] = boy[i];
  }
}

// Bir noktadan iki kat için deniz görünen yön sayısı. z: zemin (1 saniye), g: bina (ince), deniz: 1 saniye.
static void bak(const float *z, const uint8_t *deniz, const uint8_t *g, int h, int w, double r, double c, const double *dr,
                const double *dc, const double *yol, const float *egri, int adim, const double kat[2], int out[2]) {
  double yer = z[(size_t)(int)r * w + (int)c];
  out[0] = out[1] = 0;
  for (int a = 0; a < YON; a++) {
    double u0 = -1e9, u1 = -1e9, su0 = 0, su1 = 0, g0 = yer + kat[0], g1 = yer + kat[1], once = 0;
    int kendi = 1, bitti = 0;
    for (int i = 0; i < adim; i++) {
      double d = yol[i], y = r + dr[a] * d, x = c + dc[a] * d, bo = d - once;
      once = d;
      if (y < 0 || x < 0 || y >= h || x >= w) break;
      size_t o = (size_t)(int)y * w + (int)x;
      double b = g[(size_t)(int)(y * F) * (w * F) + (int)(x * F)] * .5;
      // Bakanın kendi binası (en çok 25 m) önünü kapatmaz.
      if (kendi) {
        if (b > 0 && d < 25) continue;
        kendi = 0;
      }
      double t = z[o] + b - egri[i], s0 = (t - g0) / d, s1 = (t - g1) / d;
      int su = deniz[o] && b == 0;
      if (s0 >= u0) {
        u0 = s0;
        if (su) su0 += bo;
      }
      if (s1 >= u1) {
        u1 = s1;
        if (su) su1 += bo;
      }
      if (u1 > 0) break; // ufuk göz hizasını geçti: deniz artık görünemez
      // En az 150 m genişlikte su görünmeli.
      if (su0 >= 150) {
        bitti = 3;
        break;
      }
      if (su1 >= 150 && u0 > 0) { // alttaki katın önü kapandı, açılması beklenmez
        bitti = 2;
        break;
      }
    }
    if (bitti == 3) out[0]++;
    if (bitti || su1 >= 150) out[1]++;
  }
}

static int kucuk(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }

// Hücre 3 saniye; n x n hücre, sol üstü (pay, pay). ev: binaların ortası (1 saniyelik piksel, satır ve sütun), hücreye göre sıralı;
// ilk[k]..ilk[k+1] hücrenin binaları. cikti: 2 x n x n; 255 deniz.
void hesapla(const float *z, const uint8_t *deniz, const uint8_t *g, int h, int w, double enlem_ust, int pay, int n, const float *ev,
             const int64_t *ilk, const double *kat, uint8_t *cikti) {
  double yol[600];
  float egri[600];
  int adim = 0;
  for (double d = 6; d < 15000; d += d < 200 ? 5 : d < 700 ? 10 : d < 2000 ? 20 : d < 5000 ? 50 : 100) {
    yol[adim] = d;
    egri[adim++] = d * d * 0.87 / (2 * 6371000.0);
  }
  const int B = 36;
  int bh = h / B + 1, bw = w / B + 1;
  uint8_t *blok = calloc((size_t)bh * bw, 1);
  for (int r = 0; r < h; r++)
    for (int c = 0; c < w; c++)
      if (deniz[(size_t)r * w + c]) blok[(r / B) * bw + c / B] = 1;
  const double ky = 110574.0 / 3600;
#pragma omp parallel for schedule(dynamic, 4)
  for (int i = 0; i < n; i++) {
    double kx = 111320.0 / 3600 * cos((enlem_ust - (pay + i * 3 + 1.5) / 3600) * M_PI / 180), dr[YON], dc[YON];
    for (int a = 0; a < YON; a++) {
      dr[a] = -cos((a + .5) * 2 * M_PI / YON) / ky;
      dc[a] = sin((a + .5) * 2 * M_PI / YON) / kx;
    }
    int R = (int)(15000 / (B * kx)) + 1;
    for (int j = 0; j < n; j++) {
      int r = pay + i * 3, c = pay + j * 3, su = 0;
      size_t k = (size_t)i * n + j;
      for (int y = r; y < r + 3; y++)
        for (int x = c; x < c + 3; x++) su += deniz[(size_t)y * w + x];
      if (su >= 5) {
        cikti[k] = cikti[(size_t)n * n + k] = 255;
        continue;
      }
      int yakin = 0;
      for (int y = r / B - R; y <= r / B + R && !yakin; y++)
        for (int x = c / B - R; x <= c / B + R; x++)
          if (y >= 0 && x >= 0 && y < bh && x < bw && blok[y * bw + x]) {
            yakin = 1;
            break;
          }
      cikti[k] = cikti[(size_t)n * n + k] = 0;
      if (!yakin) continue;
      int s[2][7], m = 0;
      int64_t e0 = ilk[k], e = ilk[k + 1] - e0;
      if (e) { // hücredeki evlerden en çok yedisi
        for (int q = 0; q < 7 && q < e; q++, m++) {
          const float *p = ev + 2 * (e0 + (e <= 7 ? q : q * e / 7));
          int o[2];
          bak(z, deniz, g, h, w, p[0], p[1], dr, dc, yol, egri, adim, kat, o);
          s[0][m] = o[0], s[1][m] = o[1];
        }
      } else {
        int o[2];
        bak(z, deniz, g, h, w, r + 1.5, c + 1.5, dr, dc, yol, egri, adim, kat, o);
        s[0][0] = o[0], s[1][0] = o[1], m = 1;
      }
      for (int q = 0; q < 2; q++) {
        qsort(s[q], m, sizeof(int), kucuk);
        cikti[q * (size_t)n * n + k] = (uint8_t)s[q][(m - 1) / 2]; // ortanca ev
      }
    }
  }
  free(blok);
}
