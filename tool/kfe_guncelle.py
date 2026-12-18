# TCMB EVDS'den Konut Fiyat Endeksi (KFE) serilerini indirir, assets/data/kfe.json yazar.
# Anahtar KEY ortam degiskeninden okunur (workflow EVDS_API_KEY gizli degiskeninden verir) ve basliktan gonderilir; koda yazilmaz.
import json, os, urllib.request, datetime
B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}
def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=60))
liste = get("serieList/type=json&code=bie_kfe")
bit = datetime.date.today().strftime("%d-%m-%Y")
out = {"kaynak": "TCMB EVDS", "cekilme": datetime.date.today().isoformat(), "seriler": []}
for s in liste:
    kod = s["SERIE_CODE"]
    v = get(f"series={kod}&startDate=01-01-2010&endDate={bit}&type=json")
    alan = kod.replace(".", "_")
    nok = []
    for it in v["items"]:
        d = it.get(alan)
        if d in (None, ""):
            continue
        nok.append([it["Tarih"], float(d)])
    out["seriler"].append({"kod": kod, "ad": s["SERIE_NAME"], "veri": nok})
    print(kod, len(nok), nok[-1] if nok else None)
json.dump(out, open("assets/data/kfe.json", "w"), ensure_ascii=False, separators=(",", ":"))
