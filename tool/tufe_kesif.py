import json, os, urllib.request
B = "https://evds3.tcmb.gov.tr/igmevdsms-dis"
H = {"key": os.environ["KEY"]}
def get(p):
    r = urllib.request.Request(B + "/" + p, headers=H)
    return json.load(urllib.request.urlopen(r, timeout=120))
g = get("datagroups/mode=0&type=json")
print("grup sayisi", len(g))
for d in g:
    ad = str(d.get("DATAGROUP_NAME", "")) + " " + str(d.get("DATAGROUP_NAME_ENG", ""))
    if any(k in ad.lower() for k in ["tüketici", "tufe", "tüfe", "consumer price"]):
        print("GRUP", d.get("DATAGROUP_CODE"), "|", d.get("DATAGROUP_NAME"), "|", d.get("END_DATE"))
        try:
            for s in get(f"serieList/type=json&code={d.get('DATAGROUP_CODE')}")[:6]:
                print("   ", s.get("SERIE_CODE"), "|", s.get("SERIE_NAME"), "|", s.get("START_DATE"), "-", s.get("END_DATE"))
        except Exception as e:
            print("   hata", e)
