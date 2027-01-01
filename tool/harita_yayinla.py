# Paketleri harita.compasspro.com.tr'ye koyar (Cloudflare Workers statik dosya; yalnız değişen paket gider).
#   CLOUDFLARE_API_TOKEN=... CLOUDFLARE_ACCOUNT_ID=... python3 tool/harita_yayinla.py paket        (izin: Workers Scripts, düzenleme)
#   python3 tool/harita_yayinla.py paket --liste liste.json    yayınlamadan listeyi yazar
import base64, hashlib, json, os, random, sys, time, urllib.error, urllib.request, uuid
from concurrent.futures import ThreadPoolExecutor

API = "https://api.cloudflare.com/client/v4"
AD, YER = os.environ.get("AD", "compass-harita"), os.environ.get("YER", "https://harita.compasspro.com.tr")
EN_AZ, EN_COK = int(os.environ.get("EN_AZ", 10000)), 19500  # ücretsiz planda sınır 20.000


def istek(yol, govde=None, tur="application/json", metot="GET", anahtar=None, sure=300):
    for d in range(5):
        r = urllib.request.Request(API + yol, govde, {"Authorization": f"Bearer {anahtar}", "Content-Type": tur}, method=metot)
        try:
            return json.load(urllib.request.urlopen(r, timeout=sure))
        except urllib.error.HTTPError as h:
            if h.code < 500 and h.code != 429 or d == 4:
                raise SystemExit(f"{metot} {yol.split('?')[0]}: {h.code} {h.read()[:300]!r}")
        except OSError:
            if d == 4:
                raise
        time.sleep(3 * 2 ** d)


def cok_parca(parcalar):
    s = uuid.uuid4().hex
    b = b"".join(f'--{s}\r\nContent-Disposition: form-data; name="{a}"{f}\r\nContent-Type: {t}\r\n\r\n'.encode() + v + b"\r\n" for a, f, t, v in parcalar)
    return b + f"--{s}--\r\n".encode(), f"multipart/form-data; boundary={s}"


def listele(kok):
    L = {}
    for d, _, f in os.walk(kok):
        for x in f:
            p = os.path.join(d, x)
            y = "/" + os.path.relpath(p, kok)
            b = open(p, "rb").read()
            L[y] = [hashlib.sha256(b + y.encode()).hexdigest()[:32], len(b)]
    return dict(sorted(L.items()))


def main(kok, *ek):
    L = listele(kok)
    print("paket", len(L), "MB", round(sum(n for _, n in L.values()) / 1e6))
    assert EN_AZ < len(L) <= EN_COK, "paket sayısı beklenmedik"
    if ek:
        return json.dump(L, open(ek[1], "w"), separators=(",", ":"))
    T, H = os.environ["CLOUDFLARE_API_TOKEN"], os.environ["CLOUDFLARE_ACCOUNT_ID"]
    W = f"/accounts/{H}/workers/scripts/{AD}"
    o = istek(f"{W}/assets-upload-session", json.dumps({"manifest": {p: {"hash": h, "size": n} for p, (h, n) in L.items()}}).encode(), metot="POST", anahtar=T)["result"]
    eksik = {h for k in o.get("buckets") or [] for h in k}
    yol = [(p, h, n) for p, (h, n) in L.items() if h in eksik]
    print("gidecek", len(yol), "paket", round(sum(n for *_, n in yol) / 1e6, 1), "MB", flush=True)
    G, g, b = [], [], 0
    for p, h, n in yol:
        if g and (b + n > 14e6 or len(g) >= 250):
            G.append(g)
            g, b = [], 0
        g.append((p, h))
        b += n
    G += [g] if g else []

    def yolla(g):
        v, t = cok_parca([(h, f'; filename="{h}"', "application/json" if p.endswith(".json") else "application/octet-stream",
                           base64.b64encode(open(kok + p, "rb").read())) for p, h in g])
        return (istek(f"/accounts/{H}/workers/assets/upload?base64=true", v, t, "POST", o["jwt"]).get("result") or {}).get("jwt")
    with ThreadPoolExecutor(5) as e:
        son = [j for j in e.map(yolla, G) if j]
    jwt = son[-1] if son else o["jwt"]
    meta = {"compatibility_date": "2026-12-01", "assets": {"jwt": jwt, "config": {"html_handling": "none", "not_found_handling": "none"}}}
    v, t = cok_parca([("metadata", "", "application/json", json.dumps(meta).encode())])
    assert istek(W, v, t, "PUT", T)["success"]
    # Yayılması birkaç dakika sürebilir; değişenlerden ve ötekilerden örnek birebir tutmalı.
    ornek = random.sample([p for p, *_ in yol], min(300, len(yol))) + random.sample(list(L), 300)

    def bak(p):
        try:
            return urllib.request.urlopen(urllib.request.Request(YER + p, headers={"User-Agent": "compass-denetim"}), timeout=40).read() == open(kok + p, "rb").read()
        except OSError:
            return False
    for d in range(10):
        time.sleep(60)
        with ThreadPoolExecutor(10) as e:
            ornek = [p for p, i in zip(ornek, e.map(bak, ornek)) if not i]
        print("tutmayan", len(ornek), flush=True)
        if not ornek:
            return
    raise SystemExit(f"Yayındaki paketler tutmuyor: {ornek[:5]}")


if __name__ == "__main__":
    main(*sys.argv[1:])
