// Compass Pro ödeme sunucusu (Cloudflare Worker).
// Telefonun gönderdiği satın alma kodunu Google Play'e sorar, gerekiyorsa satışı onaylar ve sonucu imzalayıp döner.
// Hiçbir şey saklamaz; günlüğe satın alma kodu yazmaz.
//
// Gizli ayarlar (Cloudflare > Settings > Variables and Secrets, tür: Secret). Depoya ASLA yazılmaz:
//   GOOGLE_HESAP    Google servis hesabının JSON anahtarı
//   IMZA_ANAHTARI   Yanıtı imzalayan ECDSA P-256 özel anahtarı (PKCS8, base64)
// Kurulum sırasında geçici ayar (tür: Text), iş bitince silinir:
//   DURUM = acik    /durum adresi Google erişimini kısa bir kodla söyler

const PAKET = 'com.rainakara.compasspro';
const URUNLER = ['pro_monthly', 'pro_yearly'];
const PLAY = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PAKET}/purchases`;
const ACIK_DURUMLAR = ['ACTIVE', 'IN_GRACE_PERIOD', 'CANCELED']; // CANCELED: yenileme iptal, ödenen süre sürüyor

const metin = new TextEncoder();
const b64 = (bayt) => btoa(String.fromCharCode(...new Uint8Array(bayt)));
const b64url = (bayt) => b64(bayt).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const bayt = (b) => Uint8Array.from(atob(b.replace(/\s+/g, '')), (c) => c.charCodeAt(0));
const yanit = (durum, govde) =>
  new Response(JSON.stringify(govde), { status: durum, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } });

let erisim = { hesap: '', kod: '', bitis: 0 }; // Google erişim kodu; yalnızca bellekte, bir saatten kısa

async function erisimKodu(env) {
  const simdi = Date.now();
  const hesap = JSON.parse(env.GOOGLE_HESAP);
  if (erisim.hesap === hesap.client_email && erisim.bitis > simdi + 60000) return erisim.kod;
  const parca = (o) => b64url(metin.encode(JSON.stringify(o)));
  const sn = Math.floor(simdi / 1000);
  const govde = `${parca({ alg: 'RS256', typ: 'JWT' })}.${parca({
    iss: hesap.client_email,
    scope: 'https://www.googleapis.com/auth/androidpublisher',
    aud: 'https://oauth2.googleapis.com/token',
    iat: sn,
    exp: sn + 3600,
  })}`;
  const anahtar = await crypto.subtle.importKey(
    'pkcs8', bayt(hesap.private_key.replace(/-----[^-]+-----/g, '')),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const imza = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', anahtar, metin.encode(govde));
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${govde}.${b64url(imza)}` }),
  });
  if (!r.ok) throw new Error('google giriş');
  const j = await r.json();
  erisim = { hesap: hesap.client_email, kod: j.access_token, bitis: simdi + j.expires_in * 1000 };
  return erisim.kod;
}

async function google(env, yol, yontem = 'GET') {
  const r = await fetch(PLAY + yol, {
    method: yontem,
    headers: { authorization: `Bearer ${await erisimKodu(env)}`, 'content-type': 'application/json' },
    body: yontem === 'POST' ? '{}' : undefined,
  });
  if (r.status === 401) erisim.bitis = 0;
  return r;
}

/// Google'a sorar. Google'a ulaşılamazsa ya da ayar hatalıysa hata fırlatır (telefon sonra yeniden dener).
async function sorgula(env, kod) {
  const r = await google(env, `/subscriptionsv2/tokens/${encodeURIComponent(kod)}`);
  // Google'ın tanımadığı kod: uydurma ya da çok eski.
  if ([400, 404, 410].includes(r.status)) return { acik: false, durum: 'GECERSIZ', urun: '', bitis: 0, onayli: false };
  if (!r.ok) {
    // Yalnızca kısa sebep yazılır; satın alma kodu ve Google'ın metni günlüğe düşmez.
    console.error(`google ${r.status}${r.status === 403 ? ` ${await redSebebi(r)}` : ''}`);
    throw new Error('google sorgu');
  }
  const a = await r.json();
  const durum = String(a.subscriptionState || '').replace('SUBSCRIPTION_STATE_', '');
  const satir = (a.lineItems || [])
    .filter((x) => URUNLER.includes(x.productId))
    .map((x) => ({ urun: x.productId, bitis: Date.parse(x.expiryTime) || 0 }))
    .sort((x, y) => y.bitis - x.bitis)[0];
  if (!satir) return { acik: false, durum: 'BASKA_URUN', urun: '', bitis: 0, onayli: false };
  const acik = ACIK_DURUMLAR.includes(durum) && satir.bitis > Date.now();
  let onayli = a.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED';
  if (acik && !onayli) {
    // Onaylanmayan satışı Google 3 gün sonra iade eder. Olmazsa telefon yeniden dener.
    onayli = (await google(env, `/subscriptions/${satir.urun}/tokens/${encodeURIComponent(kod)}:acknowledge`, 'POST')).ok;
  }
  return { acik, durum, ...satir, onayli };
}

/// Google'ın 401 ve 403 yanıtının sebebi: API projede kapalı mı, hesabın izni mi eksik? Ham metin dışarı çıkmaz.
async function redSebebi(r) {
  const m = await r.text().catch(() => '');
  return /SERVICE_DISABLED|accessNotConfigured/.test(m) ? 'api_kapali' : 'yetki_eksik';
}

let sonDurum = { hesap: '', kod: '', bitis: 0 };

/// Kurulum denemesi: uydurma bir kod sorulur. Google 400/404/410 diyorsa erişim çalışıyordur.
async function erisimDurumu(env) {
  if (sonDurum.hesap === env.GOOGLE_HESAP && sonDurum.bitis > Date.now()) return sonDurum.kod;
  let kod;
  try {
    const r = await google(env, '/subscriptionsv2/tokens/erisim-denemesi');
    kod = [400, 404, 410].includes(r.status) ? 'calisiyor' : [401, 403].includes(r.status) ? await redSebebi(r) : 'google_hatasi';
  } catch {
    kod = 'giris_hatasi'; // servis hesabı anahtarı yok, bozuk ya da iptal edilmiş
  }
  if (kod === 'calisiyor') {
    try { await imzala(env, {}); } catch { kod = 'imza_anahtari_hatasi'; }
  }
  sonDurum = { hesap: env.GOOGLE_HESAP, kod, bitis: Date.now() + 180000 };
  return kod;
}

async function imzala(env, veri) {
  const anahtar = await crypto.subtle.importKey(
    'pkcs8', bayt(env.IMZA_ANAHTARI), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const govde = metin.encode(JSON.stringify(veri));
  const imza = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, anahtar, govde);
  return `${b64url(govde)}.${b64url(imza)}`;
}

export default {
  async fetch(istek, env) {
    const yol = new URL(istek.url).pathname;
    if (istek.method === 'GET' && yol === '/') return yanit(200, { tamam: true });
    const durumSorusu = istek.method === 'GET' && yol === '/durum' && env.DURUM === 'acik';
    if (!durumSorusu && (istek.method !== 'POST' || yol !== '/dogrula')) return yanit(404, { hata: 'yok' });
    try {
      if (env.SINIR) {
        const { success } = await env.SINIR.limit({ key: istek.headers.get('cf-connecting-ip') || '-' });
        if (!success) return yanit(429, { hata: 'cok_istek' });
      }
      if (durumSorusu) return yanit(200, { durum: await erisimDurumu(env) });
      const ham = await istek.text();
      let g = null;
      if (ham.length <= 4096) {
        try { g = JSON.parse(ham); } catch { /* aşağıda reddedilir */ }
      }
      if (!g || typeof g.kod !== 'string' || !/^[A-Za-z0-9._~-]{10,2000}$/.test(g.kod) ||
          typeof g.soru !== 'string' || !/^[0-9a-f]{32}$/.test(g.soru)) {
        return yanit(400, { hata: 'bozuk_istek' });
      }
      const sonuc = await sorgula(env, g.kod);
      const kodOzeti = [...new Uint8Array(await crypto.subtle.digest('SHA-256', metin.encode(g.kod)))]
        .map((x) => x.toString(16).padStart(2, '0')).join('');
      return yanit(200, { belge: await imzala(env, { v: 1, ...sonuc, kod: kodOzeti, soru: g.soru, zaman: Date.now() }) });
    } catch {
      // Ayrıntı yazılmaz: hata metninde satın alma kodu olabilir.
      return yanit(503, { hata: 'sonra_dene' });
    }
  },
};
