# TCMB EVDS'den TÜFE genel endeksini (aylık) indirir; kira artışının yasal üst sınırı olan
# "12 aylık ortalamalara göre değişim"i hesaplayıp assets/data/tufe.json'a yazar.
# Anahtar KEY ortam degiskeninden okunur ve basliktan gonderilir; koda yazilmaz.
# TÜİK endeksin baz yılını değiştirdiğinde seri kodu da değişebilir; bu yüzden bilinen kodlar
# denenir, olmazsa TÜFE veri gruplarındaki "Genel" serisi aranır.
import json, os, urllib.request, datetime

B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}
# 2026'dan itibaren TÜİK 2025=100 bazına geçti; eski TP.FG.J0 arşivde kaldı.
KODLAR = ["TP.TUKFIY2025.GENEL", "TP.GENENDEKS.T1", "TP.FG.J0"]
GRUPLAR = ["bie_tukfiy2025", "bie_tukfiy2003"]


def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=120))


bit = datetime.date.today().strftime("%d-%m-%Y")
bas = (datetime.date.today() - datetime.timedelta(days=900)).strftime("%d-%m-%Y")


def veri(kod):
    try:
        v = get(f"series={kod}&startDate={bas}&endDate={bit}&type=json")
    except Exception as e:
        print(kod, "hata:", e)
        return []
    alan = kod.replace(".", "_")
    out = [(it["Tarih"], float(it[alan])) for it in v.get("items", []) if it.get(alan) not in (None, "")]
    print(kod, len(out), out[-1] if out else None)
    return out


seri = []
for kod in KODLAR:
    seri = veri(kod)
    if len(seri) >= 24:
        break
if len(seri) < 24:
    for g in GRUPLAR:
        try:
            liste = get(f"serieList/type=json&code={g}")
        except Exception as e:
            print(g, "grup hata:", e)
            continue
        for s in liste:
            print(g, s.get("SERIE_CODE"), s.get("SERIE_NAME"), s.get("END_DATE"))
        aday = [s for s in liste if "genel" in str(s.get("SERIE_NAME", "")).lower()] or liste[:1]
        for s in aday:
            seri = veri(s["SERIE_CODE"])
            if len(seri) >= 24:
                break
        if len(seri) >= 24:
            break
if len(seri) < 24:
    raise SystemExit("EVDS yeterli veri dondurmedi")

son12 = [x[1] for x in seri[-12:]]
onceki12 = [x[1] for x in seri[-24:-12]]
oran = round((sum(son12) / sum(onceki12) - 1) * 100, 2)
y, a = seri[-1][0].split("-")[:2]
out = {"kaynak": "TÜİK (TCMB EVDS)", "ay": f"{y}-{int(a):02d}", "oran": oran,
       "cekilme": datetime.date.today().isoformat()}
json.dump(out, open("assets/data/tufe.json", "w"), ensure_ascii=False, separators=(",", ":"))
print(out)
