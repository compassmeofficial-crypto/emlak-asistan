# Karne, deniz manzarası ve endeks verisi -> veri.compasspro.com.tr paketleri (lib/harita_onbellek.dart okur).
#   HARITA=<harita-veri> CEVRE=<cevre-veri> ARAZI=<arazi-veri> PAKET=veri python3 tool/veri_paket.py     (değerler: git adı; depo: bu klasör)
#   AD=compass-veri YER=https://veri.compasspro.com.tr EN_AZ=10000 python3 tool/harita_yayinla.py veri
# h/: okul, market, durak (harita-veri), 2 x 2 kare; v/: mahalle, yol, sanayi (cevre-veri), 4 x 4 kare bir pakette; içerikler gz. Paket biçimi tool/harita_paket.py ile aynı.
# g/: deniz manzarası, olduğu gibi. bilgi.json: yayında hangi bölümden kaç dosya var; uygulama "yok" cevabına ancak bölüm burada yazıyorsa inanır.
import collections, gzip, json, os, shutil, struct, subprocess, sys

D, C = os.environ.get("DEPO", "."), os.environ.get("PAKET", "veri")


def liste(dal, yol):
    for x in subprocess.run(["git", "-C", D, "ls-tree", "-r", dal, yol], capture_output=True, text=True, check=True).stdout.splitlines():
        m, y = x.split("\t")
        yield y.split("/"), m.split()[2]


def main():
    dal = {a: os.environ.get(a.upper(), f"origin/{a}-veri") for a in ("harita", "cevre", "arazi")}
    pk, tek = collections.defaultdict(list), {}
    for bas, d, n in (("h", dal["harita"], 2), ("v", dal["cevre"], 4)):
        for p, sha in liste(d, "tr/k/"):
            r, x = int(p[2]), int(p[3].split(".")[0])
            pk[f"{bas}/{r // n}/{x // n}.p"].append((f"{r}/{x}", sha))
    for p, sha in liste(dal["arazi"], "tr/p/g/"):
        tek["/".join(p[2:])] = sha
    shutil.rmtree(C, ignore_errors=True)
    c = subprocess.Popen(["git", "-C", D, "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    def al(s):
        c.stdin.write((s + "\n").encode())
        c.stdin.flush()
        b = c.stdout.read(int(c.stdout.readline().split()[2]))
        c.stdout.read(1)
        return b

    top = 0

    def yaz(y, b):
        nonlocal top
        f = f"{C}/{y}"
        os.makedirs(os.path.dirname(f), exist_ok=True)
        open(f, "wb").write(b)
        top += len(b)

    for y, s in tek.items():
        yaz(y, al(s))
    for y, v in pk.items():
        v.sort()
        ic = [gzip.compress(al(s), 9, mtime=0) for _, s in v]
        h = b"CP1" + struct.pack("<H", len(v))
        for (a, _), i in zip(v, ic):
            h += struct.pack("B", len(a)) + a.encode() + struct.pack("<I", len(i))
        yaz(y, h + b"".join(ic))
    for a in ("kfe", "tufe"):
        b = open(f"assets/data/{a}.json", "rb").read()
        json.loads(b)
        yaz(f"{a}.json", b)
    bolum = collections.Counter(y.split("/")[0] for y in (*tek, *pk))
    # Yarım veri yayına gitmesin.
    assert bolum["h"] > 2000 and bolum["v"] > 2000 and bolum["g"] > 700, bolum
    yaz("bilgi.json", json.dumps({"bolum": dict(sorted(bolum.items())), "kare": {b: sum(len(v) for y, v in pk.items() if y[0] == b) for b in "hv"}}).encode())
    print("dosya", len(tek) + len(pk) + 3, "MB", round(top / 1e6, 1), dict(bolum))


if __name__ == "__main__":
    main()
