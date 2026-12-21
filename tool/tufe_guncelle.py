# TCMB EVDS'den TÜFE endeksini (TP.FG.J0, aylık) indirir; kira artışının yasal üst sınırı olan
# "12 aylık ortalamalara göre değişim"i hesaplayıp assets/data/tufe.json'a yazar.
# Anahtar KEY ortam degiskeninden okunur ve basliktan gonderilir; koda yazilmaz.
import json, os, urllib.request, datetime

B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}
KOD = "TP.FG.J0"


def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=120))


bit = datetime.date.today().strftime("%d-%m-%Y")
bas = (datetime.date.today() - datetime.timedelta(days=900)).strftime("%d-%m-%Y")
v = get(f"series={KOD}&startDate={bas}&endDate={bit}&type=json&frequency=5")
veri = []
for it in v["items"]:
    d = it.get(KOD.replace(".", "_"))
    if d not in (None, ""):
        veri.append((it["Tarih"], float(d)))
if len(veri) < 24:
    raise SystemExit("EVDS yeterli veri dondurmedi")
son12 = [x[1] for x in veri[-12:]]
onceki12 = [x[1] for x in veri[-24:-12]]
oran = round((sum(son12) / sum(onceki12) - 1) * 100, 2)
y, a = veri[-1][0].split("-")[:2]
out = {"kaynak": "TÜİK (TCMB EVDS)", "ay": f"{y}-{int(a):02d}", "oran": oran,
       "cekilme": datetime.date.today().isoformat()}
json.dump(out, open("assets/data/tufe.json", "w"), ensure_ascii=False, separators=(",", ":"))
print(out)
