# TCMB EVDS: il bazinda konut/dukkan/ofis birim fiyatlari (TL/m2) ve konut birim kiralari.
# Anahtar KEY ortam degiskeninden okunur ve basliktan gonderilir; koda yazilmaz.
import json, os, urllib.request, datetime

B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}
GRUPLAR = ["bie_birimfiyat", "bie_bk", "bie_dbfy", "bie_obfy"]


def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=120))


bit = datetime.date.today().strftime("%d-%m-%Y")
out = {"kaynak": "TCMB EVDS", "cekilme": datetime.date.today().isoformat(), "gruplar": {}}
for g in GRUPLAR:
    liste = get(f"serieList/type=json&code={g}")
    seriler = {s["SERIE_CODE"]: s for s in liste}
    kodlar = list(seriler)
    sonuc = {k: [] for k in kodlar}
    for i in range(0, len(kodlar), 30):
        grup = kodlar[i:i + 30]
        v = get("series=" + "-".join(grup) + f"&startDate=01-01-2015&endDate={bit}&type=json")
        for it in v["items"]:
            for k in grup:
                d = it.get(k.replace(".", "_"))
                if d not in (None, ""):
                    sonuc[k].append([it["Tarih"], float(d)])
    out["gruplar"][g] = [
        {"kod": k, "ad": seriler[k]["SERIE_NAME"], "frekans": seriler[k]["FREQUENCY_STR"], "veri": sonuc[k]}
        for k in kodlar
    ]
    ornek = out["gruplar"][g][0]
    print(g, len(kodlar), "seri;", ornek["kod"], ornek["veri"][-3:])
os.makedirs("assets/data", exist_ok=True)
json.dump(out, open("assets/data/birimfiyat.json", "w"), ensure_ascii=False, separators=(",", ":"))
