# Overture yerlerini süzer ve OpenStreetMap yerleriyle birleştirir (okul, sağlık, eczane, market, park, plaj,
# kafe-restoran, banka, ATM).
# Kaynaktaki tür tek başına güvenilmez ("Van Ticaret Merkezi" ilkokul görünür); yer ancak adı da türünü
# doğruluyorsa alınır. Şüpheli olan alınmaz: karne müşteriye gider, eksik sayı yanlış sayıdan iyidir.
import collections, gzip, json, math, re

_CEV = str.maketrans("çğıöşüâîûÇĞİÖŞÜI", "cgiosuaiucgiosui")
# Meta kaynaklı kayıtlar için en düşük güven. İki kaynakta da adı aynı olan yerlerin uzaklığıyla ölçüldü
# (28.12.2026): okulda 0,9 ve üstü %92, altı %60-70 oranında 300 m içinde; eczanede puan fark etmiyor.
# Kafe-restoranda 0,95 altı kayıtların üçte biri bulunduğu yerde değil; plajda 0,9 altının yarısı.
GUVEN = {"okul": 0.9, "saglik": 0.9, "market": 0.85, "eczane": 0.5, "yeme": 0.95, "park": 0.9, "plaj": 0.9, "banka": 0.9, "atm": 0.9}
# Bu türlerde Foursquare ve Microsoft kayıtları da Meta kadar elenir (aynı ölçüm).
_HEPSI = {"yeme", "park", "plaj", "banka"}


def sade(s):
    return " ".join(re.findall(r"[a-z0-9]+", (s or "").translate(_CEV).lower()))


MARKA = {"a101": r"a ?101", "bim": r"bim( market)?", "sok": r"sok( market)?", "migros": r"m?m?m?migros|5m migros", "carrefour": r"carrefour",
         "file": r"file( market)?", "hakmar": r"hakmar", "ekomini": r"ekomini", "macro": r"macro ?center", "tarimkredi": r"tarim kredi",
         "metro": r"metro (grossmarket|toptanci|market)", "onur": r"onur (market|hipermarket)", "mopas": r"mopas", "happy": r"happy center"}
_marka = {k: re.compile(rf"\b({v})\b") for k, v in MARKA.items()}

_okulTur = re.compile(r"school|educat|college|university|day_care|child_care|kindergarten")
_okul = re.compile(r"\b(ilkokul\w*|ortaokul\w*|ilkogretim|lise|lisesi|anaokul\w*|ana ?okulu|okulu|okullari|koleji|kolejleri|kres|kresi|gunduz bakimevi)\b")
_okulDegil = re.compile(r"\b(surucu|kurs\w*|dershane\w*|etut|yurdu|yurt|mezun\w*|ogrencile\w*|birligi|dernegi|servis\w*|kantin\w*|kirtasiye|forma\w*|"
                        r"rehabilitasyon|halk egitim\w*|acik ogretim|muhendislik|yuksekokul\w*|meslek yuksek\w*|universite\w*|fakulte\w*|enstitu\w*|dans|muzik|"
                        r"yuzme|binicilik|dalis|yelken|kayak|futbol|basketbol|tenis|spor|dil|ingilizce|makyaj|guzellik|kuafor\w*|asci\w*|kodlama|robotik|"
                        r"pansiyon\w*|yemekhane\w*|sinif\w*|sinifi|duragi|durak|sokak|caddesi|market|cafe|kafe|velile\w*|taraftar\w*|haber\w*|gazete\w*|"
                        r"kopek|polis|askeri|bale|guvenlik|harp|kuran|kursu|medrese\w*|ilkogretim|temel lisesi|temel lise|satranc|oyun|atolye\w*|eski)\b")
_ana = re.compile(r"\b(anaokul\w*|ana ?okulu|kres|kresi|gunduz bakimevi)\b")
_ilk = re.compile(r"\b(ilkokul\w*|ilkogretim)\b")
_orta = re.compile(r"\b(ortaokul\w*)\b")
_lise = re.compile(r"\b(lise|lisesi)\b")

_sagTur = re.compile(r"hospital|clinic|health|medical|doctor|dialysis|emergency")
_sag = re.compile(r"\b(hastane|hastanesi|aile sagligi merkezi|asm|saglik ocagi|toplum sagligi merkezi|ilce saglik mudurlugu|tip merkezi|poliklinigi|saglik merkezi|semt poliklinigi)\b")
_sagDegil = re.compile(r"\b(veteriner\w*|hayvan|lazer|epilasyon|guzellik|estetik|sac|dis|agiz|tup bebek|kantin\w*|otopark|cafe|kafe|eczane\w*|medikal|ecza|"
                       r"yemekhane|calisan\w*|dernegi|sendika\w*|spa|masaj|diyet\w*|psikolo\w*|fizik|terapi|goz|optik|isitme|servis|servisi|unitesi|laborat\w*|"
                       r"baski|matbaa|duragi|durak|ambulans|eski|sigorta|is sagligi|osgb|askeri|koltuk|kanepe|oyuncak|telefon|bilgisayar|oto|araba|ayakkabi|kitap|kulak|burun|ekg|atm|enfeksiyon|gastro\w*|kadin dogum|kardiyo\w*|noroloji|ortopedi|uroloji|dahiliye|cocuk hastaliklari|gonullu\w*|platform\w*)\b")
_eczDegil = re.compile(r"\b(depo|deposu|teknik\w*|teknisyen\w*|odasi|birligi|kooperatif\w*|dernegi|medikal|veteriner\w*|akademi\w*|kozmetik)\b")
_marTur = {"grocery_store", "convenience_store", "supermarket", "organic_grocery_store", "wholesale_grocer", "discount_store", "warehouse_club_store"}
_mar = re.compile(r"\b(market|marketler\w*|marketi|supermarket|hipermarket|gross|grossmarket|bakkal|bakkali|bakkaliye|minimarket)\b")
_marDegil = re.compile(r"\b(pet|oto|yapi|telefon|gsm|bilgisayar|elektronik|mobilya|hali|tuhafiye|insaat|nalbur\w*|hirdavat|avize|organik|kuruyemis|balik|"
                       r"cicek|dijital|web|online|internet|reklam|tarim|yem|zirai|kozmetik|parfum|su|tup|aktar|baharat|sanal|e ticaret|toptan|ambalaj|"
                       r"camp|kamp|outdoor|fitness|supplement|bahce|havuz|enerji|solar|aksesuar)\b")


def marka(a):
    for k, r in _marka.items():
        if r.search(a):
            return k


_yemeTur = re.compile(r"_restaurant$|^(restaurant|cafe|coffee_shop|tea_room|steakhouse|cafeteria|diner|bistro)$")
_yemeDegil = re.compile(r"\b(internet|playstation|oyun|catering|toptan|ekipman\w*|makina\w*|makine\w*|mobilya|dugun|nikah|otel|hotel|pansiyon|emlak|insaat|"
                        r"kuafor\w*|market|dernegi|yemek fabrikasi|okulu|lisesi|koyu|sirketi)\b")
_kafe = re.compile(r"^(cafe|coffee_shop|tea_room)$")
_park = re.compile(r"\b(park|parki|parklari|mesire|koru|korusu|botanik|millet bahcesi)\b")
_parkDegil = re.compile(r"\b(otopark\w*|oto|sitesi|site|konut\w*|evleri|residence|rezidans|dugun|hali saha|otel|hotel|cafe|kafe|restoran\w*|restaurant|mangal|et|avm|"
                        r"hastane\w*|medical|medikal|poliklini\w*|kumevi|aquapark|aqua|lunapark|transport|tir|karavan|camping|kamp|teknopark|sanayi|outlet|plaza|oyuncak\w*|muze\w*|bufe\w*|cay|bahce)\b")
_plaj = re.compile(r"\b(plaj|plaji|plajlari|kumsal|kumsali|sahili|beach|koyu|halk plaji)\b")
_plajDegil = re.compile(r"\b(cafe|kafe|restaurant|restoran|otel|hotel|resort|club|clup|kulup|bar|bistro|lounge|suit\w*|apart|tatil|evleri|residence|villa\w*|camping|kamp|sitesi|mahallesi)\b")
BANKA = {"ziraat katilim": r"ziraat katilim", "ziraat": r"ziraat", "is": r"is ?bank", "garanti": r"garanti", "akbank": r"akbank", "yapi kredi": r"yapi ?(ve )?kredi",
         "vakif katilim": r"vakif katilim", "vakif": r"vakif ?bank|vakiflar bank", "halk": r"halk ?bank", "qnb": r"qnb|finansbank", "deniz": r"deniz ?bank",
         "teb": r"\bteb\b|ekonomi bankasi", "kuveyt": r"kuveyt", "albaraka": r"albaraka", "turkiye finans": r"turkiye finans", "seker": r"seker ?bank",
         "ing": r"\bing\b", "odea": r"odea", "fiba": r"fiba", "hsbc": r"hsbc", "emlak katilim": r"emlak katilim"}
_atm = re.compile(r"\batm\b|bankamatik|paramatik")


def banka(a):
    for k, r in BANKA.items():
        if re.search(r, a):
            return k


def sinif_ek(a, tur, kaynak):
    """Park, plaj, kafe-restoran, banka ve ATM; sinif() ile aynı biçimde."""
    tur = tur or ""
    if tur in ("park", "playground"):
        if not _park.search(a) or _parkDegil.search(a):
            return None
        return "park", "leisure=playground" if "cocuk" in a else "leisure=park", None
    if tur == "beach":
        return ("plaj", "natural=beach", None) if _plaj.search(a) and not _plajDegil.search(a) else None
    if _yemeTur.search(tur):
        return None if _yemeDegil.search(a) else ("yeme", "amenity=cafe" if _kafe.search(tur) else "amenity=restaurant", None)
    if tur in ("atm", "bank", "bank_or_credit_union"):
        b = banka(a)
        if tur == "atm" or _atm.search(a):
            # Bankaların kendi listeleri ATM'yi yerinin adıyla yazar.
            return ("atm", "amenity=atm", b) if "AllThePlaces" in (kaynak or []) or b else None
        return ("banka", "amenity=bank", b) if b else None
    return None


def sinif(ad, tur, basit, kaynak):
    """(grup, OSM etiketi, alt) ya da None."""
    a, t = sade(ad), f"{tur or ''} {basit or ''}"
    if not a:
        return None
    if "pharmacy" in t or "drugstore" in t:
        return ("eczane", "amenity=pharmacy", None) if re.search(r"eczane|pharmacy", a) and not _eczDegil.search(a) else None
    if (_okulTur.search(t) or not tur) and _okul.search(a) and not _okulDegil.search(a):
        alt = "ana" if _ana.search(a) else "lise" if _lise.search(a) else "orta" if _orta.search(a) else "ilk" if _ilk.search(a) else None
        return "okul", "amenity=kindergarten" if alt == "ana" else "amenity=school", alt
    if _sagTur.search(t) and _sag.search(a) and not _sagDegil.search(a):
        h = re.search(r"\bhastane(si)?\b(.*)", a)
        if h and re.search(r"[a-z]{4,}", h[2].replace("bahcesi", "")) and not re.search(r"ek|kampus|binasi", h[2]):
            return None  # hastanenin içindeki bölüm
        return "saglik", "amenity=hospital" if h else "amenity=clinic", None
    if tur in _marTur:
        # BİM şubeleri bu kaynakta yalnızca adresiyle yazılır.
        m = marka(a) or ("bim" if "AllThePlaces" in (kaynak or []) and not _mar.search(a) else None)
        # Bu iki zincirin AllThePlaces konumları haritayla tutmuyor (300 m içinde %37 ve %51).
        if m in ("migros", "macro") and "AllThePlaces" in (kaynak or []):
            return None
        if m or "AllThePlaces" in (kaynak or []) or (_mar.search(a) and not _marDegil.search(a)):
            return "market", "shop=convenience" if m == "ekomini" or tur == "convenience_store" else "shop=supermarket", m
        return None
    return sinif_ek(a, tur, kaynak)


_genel = re.compile(r"\b(ozel|t ?c|meb|sehit|okulu|okullari|okul|ilkokul\w*|ortaokul\w*|ilkogretim|lise|lisesi|anadolu|mesleki|meslek|teknik|cok programli|imam hatip|ve|"
                    r"fen|sosyal bilimler|anaokul\w*|ana|kres|kresi|kolej|koleji|kolejleri|hastane|hastanesi|devlet|egitim|arastirma|aile sagligi merkezi|asm|"
                    r"saglik|ocagi|merkezi|poliklinigi|tip|eczane|eczanesi|pharmacy|market|marketi|supermarket|park|parki|cocuk|plaj|plaji|beach|cafe|kafe|restaurant|restoran|lokanta|lokantasi|the|no|nolu)\b")


def ozet(ad):
    return frozenset(x for x in _genel.sub(" ", sade(ad)).split() if len(x) > 1 or x.isdigit())


def benzer(a, b):
    if not a or not b:
        return False
    o = len(a & b)
    return o and o / min(len(a), len(b)) >= 0.99 or o / len(a | b) >= 0.6


def metre(a, b, c, d):
    return math.hypot((a - c) * 110574, (b - d) * 111320 * math.cos(math.radians(a)))


ETIKET = {"amenity=school": "okul", "amenity=kindergarten": "okul", "amenity=pharmacy": "eczane", "amenity=hospital": "saglik",
          "amenity=clinic": "saglik", "amenity=doctors": "saglik", "shop=supermarket": "market", "shop=convenience": "market",
          "leisure=park": "park", "leisure=playground": "park", "natural=beach": "plaj", "leisure=beach_resort": "plaj",
          "amenity=cafe": "yeme", "amenity=restaurant": "yeme", "amenity=fast_food": "yeme", "amenity=bank": "banka", "amenity=atm": "atm"}


def alt_bul(g, ad, e):
    a = sade(ad)
    if g == "market":
        return marka(a)
    if g in ("banka", "atm"):
        return banka(a)
    if g == "okul":
        s = sinif(ad, "school", "", [])
        return s[2] if s else ("ana" if "amenity=kindergarten" in e else None)


def ayni(g, y, k):
    """y: yeni yer, k: eldeki (la, lo, ad, alt, özet)."""
    d = metre(y[0], y[1], k[0], k[1])
    if g == "eczane":
        return d < 50 or (d < 500 and benzer(y[4], k[4]))
    if g == "market":
        if y[3] and k[3]:
            # BİM konumları 200 m kadar kayabiliyor. Yoğun yerde komşu şube yutulmasın diye haritadaki
            # her şube tek kayıtla eşleşir (birlestir içinde).
            return y[3] == k[3] and d < (350 if k[3] == "bim" else 150) and k[5] == "osm"
        return d < 40 or (d < 300 and benzer(y[4], k[4]))
    if g == "yeme":
        return d < 15 or (d < 400 and benzer(y[4], k[4]))
    if g == "banka":
        return d < 25 or (d < 250 and y[3] == k[3])
    if g == "atm":
        return d < 40
    if g == "park":
        return d < 60 or (d < 500 and benzer(y[4], k[4]))
    if g == "plaj":
        return d < 250 or (d < 1200 and benzer(y[4], k[4]))
    if g == "okul" and y[3] and k[3] and y[3] != k[3]:
        return False
    if not k[2]:
        return d < 150
    return d < 800 and benzer(y[4], k[4])


class KonumSuzgeci:
    """Meta, yerini bilmediği kurumu ilçe merkezine, birkaç metre dağıtarak koyar. Okul ve sağlıkta böyle
    kayıtlar elenir. Haritada da bulunan 2447 okulla ölçüldü (28.12.2026): adres yazıp numara yazmayanların
    %26'sı, yığın noktasının 100 m yakınındakilerin %32'si yanlış yerde; kalanlarda %5-7."""

    def __init__(self, ham, yigin, yerlesim):
        self.yigin = collections.defaultdict(list)
        for (la, lo), n in yigin.items():
            if n >= 15:
                self.yigin[int(la * 50), int(lo * 50)].append((la, lo))
        ad = collections.defaultdict(list)
        for a, _, la, lo in yerlesim:
            k = re.sub(r" (mahallesi|mah|koyu|mh)$", "", sade(a))
            if len(k) >= 5:
                ad[k].append((la, lo))
        # Her ilde bulunan adlar (Cumhuriyet, Bahçelievler) yer göstermez.
        self.yer = {k: v for k, v in ad.items() if len(v) <= 25}
        self.adres = collections.defaultdict(set)
        for r in ham:
            s = sinif(r[1], r[2], r[3], r[8])
            if s and s[0] in ("okul", "saglik") and self._acik(r)[0]:
                self.adres[self._acik(r)].add(ozet(r[1]))

    @staticmethod
    def _acik(r):
        p = ((r[9] if len(r) > 9 else "") or "").split(" | ") + [""]
        return sade(p[0]), sade(p[1])

    def neden(self, r):
        la, lo, a = r[6], r[7], self._acik(r)
        if a[0] and not re.search(r"\d", a[0]):
            return "numarasız adres"
        if len(self.adres.get(a, ())) > 1:
            return "başkasıyla aynı adres"
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                if any(metre(la, lo, *p) < 100 for p in self.yigin.get((int(la * 50) + i, int(lo * 50) + j), ())):
                    return "yığın yakını"
        w = sade(r[1]).split() + a[0].split()
        for n in (3, 2, 1):
            for i in range(len(w) - n + 1):
                d = [x for x in (metre(la, lo, *p) for p in self.yer.get(" ".join(w[i:i + n]), ())) if x < 40000]
                if d and min(d) > 3000:
                    return "adında uzak yer"
        return None


def birlestir(osm, ham, yerlesim=()):
    """osm: [(etiketler, ad, enlem, boylam)], ham: Overture satırları, yerlesim: [(ad, tür, enlem, boylam)].
    Eklenecek yerleri osm biçiminde döndürür."""
    # Aynı noktaya yığılan kayıtların konumu ilçe merkezine atılmıştır; adresleri bilinmez.
    yigin = collections.Counter((r[6], r[7]) for r in ham)
    suzgec = KonumSuzgeci(ham, yigin, yerlesim)
    izgara = collections.defaultdict(list)

    def yer(la, lo):
        return int(la * 100), int(lo * 100)

    for e, ad, la, lo in osm:
        for g in {ETIKET[t] for t in e if t in ETIKET}:
            izgara[(g, *yer(la, lo))].append([la, lo, ad, alt_bul(g, ad, e), ozet(ad), "osm"])
    ekle, say = [], collections.Counter()
    sira = []
    for r in ham:
        s = sinif(r[1], r[2], r[3], r[8])
        if not s:
            continue
        say["aday " + s[0]] += 1
        meta = "meta" in (r[8] or []) and not {"AllThePlaces", "Foursquare", "Microsoft"} & set(r[8])
        if r[5] == "permanently_closed" or (r[4] or 0) < (GUVEN[s[0]] if meta or s[0] in _HEPSI and "AllThePlaces" not in r[8] else 0.6):
            say["güven düşük"] += 1
        elif yigin[(r[6], r[7])] >= 5:
            say["yığın nokta"] += 1
        elif s[0] in ("okul", "saglik") and (n := suzgec.neden(r)):
            say[n] += 1
        else:
            sira.append((r, s))
    # Güveni yüksek olan önce girer; sonraki benzerleri ona katılır.
    for r, (g, t, alt) in sorted(sira, key=lambda x: (-x[0][4], x[0][0])):
        y = [r[6], r[7], r[1].strip(), alt, ozet(r[1]), "ov"]
        a, b = yer(y[0], y[1])
        es = [k for i in (-1, 0, 1) for j in (-1, 0, 1) for k in izgara.get((g, a + i, b + j), ()) if ayni(g, y, k)]
        if g == "market" and alt and not es:
            # Aynı şubenin iki kaynaktaki kaydı.
            es = [k for i in (-1, 0, 1) for j in (-1, 0, 1) for k in izgara.get((g, a + i, b + j), ())
                  if k[3] == alt and metre(y[0], y[1], k[0], k[1]) < 40]
        if es:
            if g == "market" and alt:
                min(es, key=lambda k: metre(y[0], y[1], k[0], k[1]))[5] = "eşleşti"
            say["zaten var " + g] += 1
            continue
        izgara[(g, a, b)].append(y)
        ekle.append(([t], y[2][:90], y[0], y[1]))
        say["eklendi " + g] += 1
    return ekle, say


def oku(yol):
    with gzip.open(yol, "rt", encoding="utf-8") as f:
        bas = json.loads(f.readline())
        return bas["surum"], [json.loads(l) for l in f]
