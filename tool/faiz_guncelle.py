# TCMB EVDS: yeni acilan konut kredilerinin agirlikli ortalama faizi (TP.KTF12, haftalik, yillik %).
# Anahtar KEY ortam degiskeninden okunur ve basliktan gonderilir; koda yazilmaz.
import json, os, urllib.request, datetime

B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}
KOD = "TP.KTF12"


def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=120))


bit = datetime.date.today().strftime("%d-%m-%Y")
bas = (datetime.date.today() - datetime.timedelta(days=400)).strftime("%d-%m-%Y")
v = get(f"series={KOD}&startDate={bas}&endDate={bit}&type=json")
veri = []
for it in v["items"]:
    d = it.get(KOD.replace(".", "_"))
    if d not in (None, ""):
        veri.append([it["Tarih"], float(d)])
if not veri:
    raise SystemExit("EVDS bos veri dondurdu")
out = {"kaynak": "TCMB EVDS", "kod": KOD, "ad": "Konut Kredisi (TL, Akım, %)",
       "aciklama": "Yeni açılan konut kredilerinin ağırlıklı ortalama yıllık faizi (haftalık)",
       "cekilme": datetime.date.today().isoformat(), "veri": veri}
os.makedirs("assets/data", exist_ok=True)
json.dump(out, open("assets/data/faiz.json", "w"), ensure_ascii=False, separators=(",", ":"))
print(len(veri), "hafta; son:", veri[-3:])
