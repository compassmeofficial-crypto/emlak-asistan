# python3 tool/harita_denetle_test.py: denetimin kendi testi (küçük uydurma harita).
import gzip, json, os, shutil, subprocess, sys, tempfile

import numpy as np

B = os.path.dirname(os.path.abspath(__file__))


def yaz(k, f, b):
    os.makedirs(os.path.dirname(f"{k}/p/{f}"), exist_ok=True)
    open(f"{k}/p/{f}", "wb").write(gzip.compress(b, mtime=0) if f.endswith("gz") else b)


bina = lambda n: np.arange(n * 7, dtype="<i2").tobytes()
cizgi = lambda n: np.array([20, 3, 0, 0, 5, 5, 6, 6] * n, "<i2").tobytes()
yer = lambda n, ad="Örnek": json.dumps([[f"{ad} {i}", 37.1, 27.2, "market"] for i in range(n)]).encode()


def kur(k):
    for x in range(40):
        yaz(k, f"b/741/{x}.gz", bina(400))
        yaz(k, f"t/741/{x}.gz", cizgi(200))
    yaz(k, "c/0/185/137.gz", cizgi(300))
    yaz(k, "n/741/548.json.gz", yer(30))
    yaz(k, "yer/37/27.json.gz", yer(9))
    yaz(k, "ad/37/27.json", yer(9))
    yaz(k, "ad.json", yer(9))
    yaz(k, "yer.json.gz", yer(9))
    yaz(k, "ara.json.gz", json.dumps([["Bodrum, Muğla", ["Örnek", 37, 27]]]).encode())
    yaz(k, "g/0/185/137.gz", bytes(2 * 240 * 240 - 5) + b"\x09" * 5)


def dene(ad, boz, beklenen, icer=()):
    with tempfile.TemporaryDirectory() as t:
        kur(f"{t}/e")
        shutil.copytree(f"{t}/e", f"{t}/y")
        boz(f"{t}/y")
        r = subprocess.run([sys.executable, f"{B}/harita_denetle.py", f"{t}/e", f"{t}/y", f"{t}/r.md"], capture_output=True, text=True)
        assert r.returncode == beklenen, (ad, r.returncode, r.stdout, r.stderr[-800:])
        for x in icer:
            assert x in r.stdout, (ad, x, r.stdout)
        if ad == "tek kare boşaldı":
            assert open(f"{t}/e/p/b/741/3.gz", "rb").read() == open(f"{t}/y/p/b/741/3.gz", "rb").read()
        print("tamam:", ad)


dene("değişiklik yok", lambda y: None, 4)
dene("yeni binalar", lambda y: yaz(y, "b/741/3.gz", bina(450)), 0, ["1 dosya"])
dene("yeni kare", lambda y: yaz(y, "b/742/3.gz", bina(5)), 0)
dene("tek kare boşaldı", lambda y: yaz(y, "b/741/3.gz", bina(20)), 4, ["400 → 20"])
dene("tek kare silindi", lambda y: os.remove(f"{y}/p/b/741/3.gz"), 4, ["400 → 0"])
dene("bozuk kare", lambda y: open(f"{y}/p/t/741/3.gz", "wb").write(b"xx"), 4, ["bozuk"])
dene("katman kayboldu", lambda y: shutil.rmtree(f"{y}/p/t"), 3, ["hiç dosya yok"])
dene("genel azalma", lambda y: [yaz(y, f"b/741/{x}.gz", bina(360)) for x in range(40)], 3, ["%10.0 azaldı"])
dene("çok kare şüpheli", lambda y: [yaz(y, f"b/741/{x}.gz", bina(9)) for x in range(25)], 3, ["birden şüpheli"])
dene("yasak ad", lambda y: yaz(y, "n/741/548.json.gz", yer(30, "Jandarma Komutanlığı")), 4, ["yasak ad"])
