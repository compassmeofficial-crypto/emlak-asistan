# TCMB EVDS: konut kredisi faiz oranlari serilerini kesfet. Anahtar KEY'den okunur.
import json, os, urllib.request, datetime

B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}


def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=120))


gruplar = get("datagroups/mode=0&type=json")
anahtar = ("kredi", "faiz")
ilgili = [g for g in gruplar if any(k in json.dumps(g, ensure_ascii=False).lower() for k in anahtar)]
print("toplam grup", len(gruplar), "ilgili", len(ilgili))
out = {"ilgili_gruplar": [], "konut_serileri": []}
bit = datetime.date.today().strftime("%d-%m-%Y")
bas = (datetime.date.today() - datetime.timedelta(days=120)).strftime("%d-%m-%Y")
for g in ilgili:
    kod = g.get("DATAGROUP_CODE")
    print("GRUP", kod, "|", g.get("DATAGROUP_NAME"), "|", g.get("FREQUENCY_STR"))
    out["ilgili_gruplar"].append(g)
    try:
        liste = get(f"serieList/type=json&code={kod}")
    except Exception as e:
        print("  HATA liste", e); continue
    for s in liste:
        ad = (s.get("SERIE_NAME") or "").lower()
        if "konut" in ad:
            print("   KONUT", s["SERIE_CODE"], "|", s["SERIE_NAME"], "|", s["FREQUENCY_STR"], "|", s.get("START_DATE"), "->", s.get("END_DATE"))
            try:
                v = get("series=" + s["SERIE_CODE"] + f"&startDate={bas}&endDate={bit}&type=json")
                son = v["items"][-4:]
            except Exception as e:
                son = str(e)
            out["konut_serileri"].append({"grup": kod, "kod": s["SERIE_CODE"], "ad": s["SERIE_NAME"],
                                          "frekans": s["FREQUENCY_STR"], "baslangic": s.get("START_DATE"),
                                          "bitis": s.get("END_DATE"), "son": son})
            print("     son:", json.dumps(son, ensure_ascii=False)[:400])
os.makedirs("assets/data", exist_ok=True)
json.dump(out, open("assets/data/faiz_kesif.json", "w"), ensure_ascii=False, indent=1)
