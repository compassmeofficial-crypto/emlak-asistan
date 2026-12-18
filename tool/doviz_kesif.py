# TCMB EVDS: doviz ve altin serilerini kesfet, son gunlerin degerlerini al. Anahtar KEY'den okunur.
import json, os, urllib.request, datetime

B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}


def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=120))


gruplar = get("datagroups/mode=0&type=json")
ilgili = [g for g in gruplar if any(k in json.dumps(g, ensure_ascii=False).lower() for k in ("döviz", "doviz", "altın", "altin", "kur"))]
out = {"grup_sayisi": len(gruplar), "ilgili_gruplar": []}
for g in ilgili:
    print("GRUP", g.get("DATAGROUP_CODE"), "|", g.get("DATAGROUP_NAME"), "|", g.get("FREQUENCY_STR"))
    out["ilgili_gruplar"].append(g)

# Gunluk doviz kuru grubu icin seri listesi ve son degerler
hedef = ["bie_dkdovytl", "bie_dkdovizgn"]
bit = datetime.date.today().strftime("%d-%m-%Y")
bas = (datetime.date.today() - datetime.timedelta(days=10)).strftime("%d-%m-%Y")
out["seriler"] = {}
for kod in hedef:
    try:
        liste = get(f"serieList/type=json&code={kod}")
    except Exception as e:
        print("HATA liste", kod, e); continue
    kodlar = [s["SERIE_CODE"] for s in liste]
    print(kod, len(kodlar), "seri")
    for s in liste:
        print("  ", s["SERIE_CODE"], "|", s["SERIE_NAME"], "|", s["FREQUENCY_STR"], "|", s.get("START_DATE"), "->", s.get("END_DATE"))
    sec = [k for k in kodlar if any(x in k for x in ("USD", "EUR", "GBP", "RUB", "AZN", "SAR", "AED", "CNY"))][:30]
    if not sec:
        continue
    v = get("series=" + "-".join(sec) + f"&startDate={bas}&endDate={bit}&type=json")
    out["seriler"][kod] = {"liste": liste, "son": v["items"][-3:]}
    print("  son 3 gun:", json.dumps(v["items"][-3:], ensure_ascii=False)[:1500])
os.makedirs("assets/data", exist_ok=True)
json.dump(out, open("assets/data/doviz_kesif.json", "w"), ensure_ascii=False, indent=1)
