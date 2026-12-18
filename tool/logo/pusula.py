"""Compass Pro logosu (vektor). Uc cikti uretir: tam ikon, adaptif on plan, serbest (seffaf) logo."""
NAVY = '#0B1F3A'; CREAM = '#F3EEDD'; GOLD = '#E3B04B'; GOLD2 = '#B98A2E'

def spike(rot):
    return f'''<g transform="rotate({rot} 256 256)">
      <polygon points="256,28 226,238 256,262" fill="url(#g1)"/>
      <polygon points="256,28 286,238 256,262" fill="{GOLD2}"/>
    </g>'''

def govde(olcek=1.0, halka=True):
    h = f'''
    <g transform="translate(256 256) scale({olcek}) translate(-256 -256)">
      {'<circle cx="256" cy="256" r="176" fill="none" stroke="'+CREAM+'" stroke-width="24"/>' if halka else ''}
      <circle cx="256" cy="256" r="146" fill="none" stroke="{GOLD}" stroke-width="7"/>
      {spike(0)}{spike(90)}{spike(180)}{spike(270)}
      <path d="M256 158 L354 246 L330 246 L330 338 L182 338 L182 246 L158 246 Z" fill="{CREAM}" stroke="{NAVY}" stroke-width="18" stroke-linejoin="round" paint-order="stroke"/>
      <rect x="298" y="170" width="24" height="46" fill="{CREAM}" stroke="{NAVY}" stroke-width="10" paint-order="stroke"/>
      <path d="M204 254 L256 208 L308 254" fill="none" stroke="{GOLD}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
      <rect x="238" y="282" width="36" height="56" rx="3" fill="{NAVY}"/>
    </g>'''
    return h

defs = f'''<defs>
 <linearGradient id="g1" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F6D27A"/><stop offset="1" stop-color="{GOLD}"/></linearGradient>
 <radialGradient id="bg" cx="0.5" cy="0.35" r="0.85"><stop offset="0" stop-color="#17335C"/><stop offset="1" stop-color="{NAVY}"/></radialGradient>
</defs>'''

def svg(ic, bg=None, rx=0):
    arka = '' if bg is None else f'<rect width="512" height="512" rx="{rx}" fill="{bg}"/>'
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">{defs}{arka}{ic}</svg>'

open('ikon_tam.svg','w').write(svg(govde(0.86), 'url(#bg)', 112))   # eski surum launcher + Play Store
open('ikon_onplan.svg','w').write(svg(govde(0.66)))                  # adaptif ikon on plani (guvenli alan)
open('ikon_serbest.svg','w').write(svg(govde(1.0)))                  # seffaf logo
open('ikon_play.svg','w').write(svg(govde(0.86), 'url(#bg)', 0))     # Play Store 512 (kose yuvarlatmasiz; Play kendisi yuvarlar)
