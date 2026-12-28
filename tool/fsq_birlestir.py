# Foursquare yerlerinden (tool/fsq_ham.py, Apache-2.0) okul, sağlık ve eczaneleri süzer; eldekilerle birleştirir.
# Kayıtları kullanıcılar açtığı için yalnızca 2023 ve sonrasında yenilenen, işaretlenmemiş olanlar alınır. Haritadaki adaşlarıyla
# ölçüldü (28.12.2026): 2023 öncesi okulların %29'u 1 km'den uzakta, sonrakilerin %8'i.
import collections, glob, re

import overture_birlestir as o

_sinif = re.compile(r"\b(\d{1,2} ?[a-h]|sinifi?|subesi|kantini?|bahcesi|kapisi|yolu|onu|arkasi|mezunlari|servisi|labaratuvari|laboratuvari|spor salonu|kutuphanesi|"
                    r"konferans|ogretmenler|odasi|tuvalet\w*|koridor\w*|teneffus|sahasi|pansiyonu|otoparki|acil|yogun bakim|ameliyathane|bashekimlik|bashekimligi|ek bina|ek hizmet|yeni|mr|kan alma|dogumhane|lojman\w*|kat|blok|servis|poliklinik)\b")
_genelSag = re.compile(r"^(devlet|ozel|yeni|eski)? ?(hastane|hastanesi|saglik merkezi|aile sagligi merkezi|tip merkezi|poliklinigi|saglik ocagi)$")


def oku(kalip, yil="2023"):
    import duckdb
    R = duckdb.sql(f"""SELECT ad, tur, la, lo, adr FROM '{kalip}' WHERE yeni BETWEEN '{yil}' AND '2027' AND isaret IS NULL
      AND regexp_matches(tur, 'School|Education|Preschool|Daycare|Child Care|Kindergarten|Hospital|Medical|Health|Clinic|Physician|Doctor|Pharmacy|Drugstore')""").fetchall()
    out = []
    for n, (ad, tur, la, lo, adr) in enumerate(R):
        t = "pharmacy" if re.search("Pharmacy|Drugstore", tur) else "hospital" if re.search("Hospital|Medical|Health|Clinic|Physician|Doctor", tur) else "school"
        a = o.sade(ad)
        s = o.sinif(ad, t, "", [])
        if not s or _sinif.search(a) or _genelSag.search(a) or len(ad) > 80:
            continue
        # Türü belirsiz ("X Okulları") ya da adında ayırt edici sözcük bulunmayan okul alınmaz.
        if s[0] == "okul" and (not s[2] or not o.ozet(ad)):
            continue
        # Sağlık kurumunda numaralı adres aranır: adressizlerin üçte biri yanlış yerde.
        if s[0] == "saglik" and adr != 2 and not re.search(r"\b(asm|aile sagligi|devlet hastanesi|egitim ve arastirma)\b", a):
            continue
        out.append([f"f{n}", ad.strip(), t, "", 0.95 if adr == 2 else 0.9, None, la, lo, ["fsq"], ""])
    return out


def kaydet(ham, yol):
    """Süzülmüş adaylar; aylık yenilemede kataloğa yeniden bağlanmadan kullanılır."""
    import gzip, json
    with gzip.GzipFile(yol, "wb", 9, mtime=0) as f:
        f.write(json.dumps([[r[1], r[2], r[4], r[6], r[7]] for r in ham], ensure_ascii=False, separators=(",", ":")).encode())


def ac(yol):
    import gzip, json
    return [[f"f{n}", a, t, "", g, None, la, lo, ["fsq"], ""] for n, (a, t, g, la, lo) in enumerate(json.load(gzip.open(yol)))]


def birlestir(yerler, ham, yerlesim):
    """yerler: [(etiketler, ad, enlem, boylam)]. Eklenecekleri aynı biçimde döndürür."""
    ek, say = o.birlestir(yerler, ham, yerlesim)
    # Kullanıcıların aynı okula açtığı ikinci kayıt: 150 m içinde aynı kademeden okul varsa eklenmez.
    iz = collections.defaultdict(list)
    for e, ad, la, lo in yerler:
        if {"amenity=school", "amenity=kindergarten"} & set(e):
            iz[int(la * 100), int(lo * 100)].append((la, lo, o.alt_bul("okul", ad, e)))
    # Aynı hastaneye açılan ikinci kayıtlar: yakınında hastane varsa eklenmez. Sağlık ocağında 80 m yeter.
    sag = collections.defaultdict(list)
    for e, ad, la, lo in yerler:
        if {"amenity=hospital", "amenity=clinic", "amenity=doctors"} & set(e):
            sag[int(la * 50), int(lo * 50)].append((la, lo, "amenity=hospital" in e))
    son = []
    for e, ad, la, lo in ek:
        if e[0] in ("amenity=hospital", "amenity=clinic"):
            h, a, b = e[0] == "amenity=hospital", int(la * 50), int(lo * 50)
            if any(o.metre(la, lo, k[0], k[1]) < (1500 if h and k[2] else 80) for i in (-1, 0, 1) for j in (-1, 0, 1) for k in sag[a + i, b + j]):
                say["yakında sağlık yeri var"] += 1
                continue
            sag[a, b].append((la, lo, h))
        if "amenity=school" in e or "amenity=kindergarten" in e:
            alt, a, b = o.alt_bul("okul", ad, e), int(la * 100), int(lo * 100)
            if any(k[2] in (alt, None) and o.metre(la, lo, k[0], k[1]) < 150 for i in (-1, 0, 1) for j in (-1, 0, 1) for k in iz[a + i, b + j]):
                say["yakın aynı kademe"] += 1
                continue
            iz[a, b].append((la, lo, alt))
        son.append((e, ad, la, lo))
    return son, say
