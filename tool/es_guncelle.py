# İspanya: kira güncelleme oranı (INE, IRAV, tablo 72975) ve ortalama konut kredisi faizi
# (Banco de España, cuadro 19.1, IRPH) indirilip assets/data/es/ altına yazılır. Anahtar gerekmez.
# Beklenmeyen biçim, aralık dışı değer ya da eldekinden eski ay gelirse dosyaya dokunulmaz ve iş hata verir.
import csv, datetime, io, json, os, sys, urllib.request

INE = "https://servicios.ine.es/wstempus/js/es/DATOS_TABLA/72975?nult=1&tip=AM"
BDE = "https://www.bde.es/webbe/es/estadisticas/compartido/datos/csv/be1901.csv"
SERI = "D_1T9H0000"
AYLAR = ["ENE", "FEB", "MAR", "ABR", "MAY", "JUN", "JUL", "AGO", "SEP", "OCT", "NOV", "DIC"]
KLASOR = "assets/data/es/"


def indir(adres):
    r = urllib.request.Request(adres, headers={"User-Agent": "CompassPro/1.0 (+https://compasspro.com.tr)"})
    return urllib.request.urlopen(r, timeout=120).read()


def irav(ham):
    s = json.loads(ham)
    d = [x for x in s if x.get("COD") == "IRAV1"][0]["Data"][0]
    ay = "%d-%02d" % (d["Anyo"], int(d["T3_Periodo"][1:]))
    return ay, float(d["Valor"])


def irph(ham):
    try:
        metin = ham.decode("utf-8-sig")
    except UnicodeDecodeError:
        metin = ham.decode("latin-1")
    satirlar = list(csv.reader(io.StringIO(metin)))
    kol = satirlar[0].index(SERI)
    out = []
    for s in satirlar[1:]:
        p = s[0].split() if s else []
        if len(p) != 2 or p[0] not in AYLAR or len(s) <= kol:
            continue
        try:
            v = float(s[kol])
        except ValueError:
            continue
        a, y = AYLAR.index(p[0]) + 1, int(p[1])
        son = (datetime.date(y + a // 12, a % 12 + 1, 1) - datetime.timedelta(days=1))
        out.append([son.strftime("%d-%m-%Y"), v])
    return out[-13:]


def ay_no(t):
    g, a, y = t.split("-")
    return y + "-" + a


def yaz(ad, j):
    json.dump(j, open(KLASOR + ad, "w"), ensure_ascii=False, separators=(",", ":"))


def main():
    bugun = datetime.date.today().isoformat()
    hata = False
    try:
        ay, oran = irav(indir(INE))
        eski = json.load(open(KLASOR + "tufe.json"))
        if not (0 < oran < 10) or ay < eski["ay"]:
            raise ValueError(f"şüpheli değer: {ay} {oran}")
        if (ay, oran) != (eski["ay"], eski["oran"]):
            yaz("tufe.json", {"kaynak": "INE, IRAV (tabla 72975)", "ay": ay, "oran": oran, "cekilme": bugun})
        print("IRAV", ay, oran)
    except Exception as e:
        hata = True
        print("IRAV hata:", e)
    try:
        veri = irph(indir(BDE))
        eski = json.load(open(KLASOR + "faiz.json"))
        if len(veri) < 13 or not all(0 < v < 20 for _, v in veri) or ay_no(veri[-1][0]) < ay_no(eski["veri"][-1][0]):
            raise ValueError(f"şüpheli değer: {veri[-1:]}")
        if veri != eski["veri"]:
            yaz("faiz.json", {**eski, "kaynak": "Banco de España, cuadro 19.1", "kod": SERI, "cekilme": bugun, "veri": veri})
        print("IRPH", veri[-1])
    except Exception as e:
        hata = True
        print("IRPH hata:", e)
    sys.exit(1 if hata else 0)


if __name__ == "__main__":
    main()
