# Harita denetimi: yeni üretilen veriyi yayındakiyle karşılaştırır, şüpheliyi durdurur, yalnız değişeni yayına hazırlar.
#   python3 tool/harita_denetle.py yayındaki/tr yeni/tr rapor.md
# Çıkış: 0 değişiklik var ve sağlam, 3 durduruldu (yayın değişmez), 4 değişiklik yok.
# yeni/tr yerinde düzeltilir: tek başına bozuk ya da birden boşalmış karede yayındaki dosya kalır.
import collections, glob, gzip, json, os, shutil, struct, sys

import numpy as np

KATMAN = {"b": "bina", "t": "sokak", "c": "yol, ray, akarsu", "n": "mekân", "yer": "doğal yer ve önemli yapı", "ad": "köy ve mahalle",
          "g": "deniz manzarası"}
TEK = {"ad.json": "il ve ilçe", "ara.json.gz": "arama", "yer.json.gz": "uzaktan görünen ad"}
COK_AZ, KARE_AZ, EN_AZ = 0.05, 0.5, 150  # toplamda, tek karede izin verilen azalma; tek karede bakılacak en az sayı
SERT = {"g"}  # hesapla üretilen katman: kare kare korunmaz


def cizgi_say(b):
    v, i, n = np.frombuffer(b, "<i2"), 0, 0
    while i < len(v):
        adet = int(v[i + 1])
        if adet < 2 or not 1 <= v[i] <= 90 or i + 2 + 2 * adet > len(v):
            raise ValueError("çizgi zinciri bozuk")
        n += adet - 1
        i += 2 + 2 * adet
    return n


def say(katman, yol):
    """Dosyadaki öğe sayısı; bozuksa hata."""
    b = open(yol, "rb").read()
    b = gzip.decompress(b) if yol.endswith("gz") else b
    if katman == "b":
        if len(b) % 14:
            raise ValueError("bina kaydı yarım")
        return len(b) // 14
    if katman in "tc":
        return cizgi_say(b)
    if katman == "g":
        if len(b) != 2 * 240 * 240:
            raise ValueError("boy yanlış")
        return int(np.count_nonzero(np.frombuffer(b, np.uint8)))
    from katman import YASAK
    j = json.loads(b)
    if katman == "ara.json.gz":
        return sum(len(x) - 1 for x in j)
    for x in j:
        if not (isinstance(x[0], str) and x[0].strip() and 35 < x[1] < 43 and 25 < x[2] < 46):
            raise ValueError(f"kayıt bozuk {x[:3]}")
        if YASAK.search(x[0]) and katman == "n":
            raise ValueError("yasak ad")
    return len(j)


def liste(kok, k):
    return {os.path.relpath(f, kok) for f in glob.glob(f"{kok}/p/{k}/**/*", recursive=True) if os.path.isfile(f)} if k not in TEK else (
        {f"p/{k}"} if os.path.exists(f"{kok}/p/{k}") else set())


def ayni(a, b):
    return os.path.getsize(a) == os.path.getsize(b) and open(a, "rb").read() == open(b, "rb").read()


def yeri(yol, k):
    """Karenin güneybatı köşesi (rapor için)."""
    p = yol.split("/")
    try:
        y, x = int(p[-2]), int(p[-1].split(".")[0])
        a = {"b": .05, "t": .05, "n": .05, "yer": 1, "ad": 1}.get(k) or .2 * 2 ** int(p[-3])
        return f"{y * a:.2f}, {x * a:.2f}"
    except (ValueError, IndexError):
        return yol


def denetle(eski, yeni):
    dur, not_, tablo, degisen = [], [], [], []
    for k, ad in {**KATMAN, **TEK}.items():
        E, Y = liste(eski, k), liste(yeni, k)
        if not Y and E:
            dur.append(f"{ad}: yeni veride hiç dosya yok")
            continue
        te = ty = korunan = fark = 0
        for f in sorted(E | Y):
            a, b = f"{eski}/{f}", f"{yeni}/{f}"
            if f in E and f in Y and ayni(a, b):
                n = say(k, a)
                te, ty = te + n, ty + n
                continue
            ne = say(k, a) if f in E else 0
            hata = None
            try:
                ny = say(k, b) if f in Y else 0
            except Exception as h:
                ny, hata = 0, f"bozuk ({h})"
            if hata is None and k not in SERT and ne >= EN_AZ and ny < ne * (1 - KARE_AZ):
                hata = f"{ne} → {ny}"
            te += ne
            if hata and f in E:
                os.makedirs(os.path.dirname(b), exist_ok=True)
                shutil.copyfile(a, b)
                korunan += 1
                ty += ne
                if korunan <= 8:
                    not_.append(f"{ad}, {yeri(f, k)}: {hata}; yayındaki kaldı")
                continue
            if hata:
                os.remove(b)
                not_.append(f"{ad}, {yeri(f, k)}: {hata}; yeni kare alınmadı")
                continue
            ty += ny
            fark += 1
            degisen.append(f)
        tablo.append((ad, te, ty, fark, korunan))
        if te and ty < te * (1 - COK_AZ):
            dur.append(f"{ad}: toplam {te:,} → {ty:,}, %{100 * (te - ty) / te:.1f} azaldı")
        if E and korunan > max(20, len(E) * .01):
            dur.append(f"{ad}: {korunan} kare birden şüpheli")
    return dur, not_, tablo, degisen


def main(eski, yeni, rapor):
    dur, not_, tablo, degisen = denetle(eski, yeni)
    s = ["# Harita denetimi", "", "**Durduruldu, yayındaki harita değişmedi.**" if dur else
         f"**Sağlam, {len(degisen):,} dosya yenilenecek.**" if degisen else "**Değişiklik yok.**", ""]
    s += [f"- ⛔ {x}" for x in dur] + ([""] if dur else [])
    s += ["| Katman | Yayında | Yeni | Değişen kare | Eskisi korunan |", "| --- | ---: | ---: | ---: | ---: |"]
    s += [f"| {a} | {e:,} | {y:,} | {f:,} | {k} |" for a, e, y, f, k in tablo]
    s += ["", "## Tek tek bakılanlar", ""] + [f"- {x}" for x in not_[:60]] if not_ else []
    open(rapor, "w").write("\n".join(s) + "\n")
    print("\n".join(s))
    sys.exit(3 if dur else 0 if degisen else 4)


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    main(*sys.argv[1:4])
