#!/usr/bin/env python3
"""NVI il-ilçe-mahalle JSONL dosyalarından uygulamanın kullandığı küçük adres.json'u üretir.

Kullanım: python3 tool/adres/adres_hazirla.py <veri-klasoru> assets/data/adres.json
<veri-klasoru>: içinde iller.jsonl ve il-*/ilceler.jsonl, il-*/mahalleler.jsonl olan klasör.
Yalnızca il, ilçe ve mahalle adları alınır (sokaklar uygulamaya fazla büyüktür).
"""
import json, os, sys

KUCUK = {'I': 'ı', 'İ': 'i'}
BUYUK = {'i': 'İ', 'ı': 'I'}

def kucult(s):
    return ''.join(KUCUK.get(c, c) for c in s).lower()

def baslik(s):
    """Türkçe kurallarıyla 'ÇANKAYA' -> 'Çankaya', 'YENİ MAHALLE' -> 'Yeni Mahalle'."""
    out = []
    for w in kucult(s.strip()).split(' '):
        if not w:
            continue
        i = 0
        while i < len(w) and not w[i].isalpha():
            i += 1
        if i < len(w):
            c = w[i]
            w = w[:i] + BUYUK.get(c, c.upper()) + w[i + 1:]
        out.append(w)
    return ' '.join(out)

def oku(yol):
    with open(yol, encoding='utf-8') as f:
        for ln in f:
            ln = ln.strip()
            if ln:
                yield json.loads(ln)

def main(kok, cikti):
    iller = {r['kimlikNo']: baslik(r['adi']) for r in oku(os.path.join(kok, 'iller.jsonl'))}
    sonuc = []
    toplam = 0
    for il_id in sorted(iller):
        d = os.path.join(kok, f'il-{il_id}')
        if not os.path.isdir(d):
            continue
        ilceler = {r['kimlikNo']: {'a': baslik(r['adi']), 'm': set()} for r in oku(os.path.join(d, 'ilceler.jsonl'))}
        for r in oku(os.path.join(d, 'mahalleler.jsonl')):
            ic = ilceler.get(r['ilce_id'])
            ad = (r.get('adi') or r.get('koyAdi') or '').strip()  # köylerde adi boştur, köy adı alınır
            if ic is not None and ad:
                ic['m'].add(baslik(ad))
        liste = []
        for ic in sorted(ilceler.values(), key=lambda x: x['a']):
            m = sorted(ic['m'])
            toplam += len(m)
            liste.append({'a': ic['a'], 'm': m})
        sonuc.append({'a': iller[il_id], 'i': liste})
    veri = {
        'kaynak': 'T.C. İçişleri Bakanlığı, Nüfus ve Vatandaşlık İşleri Genel Müdürlüğü adres kayıt sistemi (adres.nvi.gov.tr)',
        'iller': sonuc,
    }
    with open(cikti, 'w', encoding='utf-8') as f:
        json.dump(veri, f, ensure_ascii=False, separators=(',', ':'))
    print(f'{len(sonuc)} il, {sum(len(i["i"]) for i in sonuc)} ilçe, {toplam} mahalle, {os.path.getsize(cikti)/1e6:.2f} MB')

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
