// Çalıştırma: node --test sunucu/odeme/   (Google taklit edilir, gerçek istek gitmez.)
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import sunucu from './sunucu.js';

const { subtle } = crypto;
const b64 = (b) => Buffer.from(b).toString('base64');
const rsa = await subtle.generateKey({ name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, true, ['sign', 'verify']);
const ec = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
const pem = `-----BEGIN PRIVATE KEY-----\n${b64(await subtle.exportKey('pkcs8', rsa.privateKey)).match(/.{1,64}/g).join('\n')}\n-----END PRIVATE KEY-----\n`;
const KOD = 'uydurma-satin-alma-kodu.AO-J1Oz';
const SORU = 'ab'.repeat(16);
let env, istekler, abonelik, onayCevabi, girisCevabi, no = 0;

beforeEach(() => {
  env = { GOOGLE_HESAP: JSON.stringify({ client_email: `test${no++}@ornek`, private_key: pem }), IMZA_ANAHTARI: '' };
  istekler = []; onayCevabi = 200; girisCevabi = 200;
  abonelik = { durum: 200, j: abone('ACTIVE') };
});
env = {};
const imzaAnahtari = b64(await subtle.exportKey('pkcs8', ec.privateKey));

const abone = (durum, { onay = 'ACKNOWLEDGED', gun = 30, urun = 'pro_monthly' } = {}) => ({
  subscriptionState: `SUBSCRIPTION_STATE_${durum}`,
  acknowledgementState: `ACKNOWLEDGEMENT_STATE_${onay}`,
  lineItems: [{ productId: urun, expiryTime: new Date(Date.now() + gun * 864e5).toISOString() }],
});

globalThis.fetch = async (url, o = {}) => {
  istekler.push({ url: String(url), yontem: o.method || 'GET', yetki: o.headers?.authorization });
  if (String(url).includes('oauth2')) {
    const [b, g, i] = o.body.get('assertion').split('.');
    assert.ok(await subtle.verify('RSASSA-PKCS1-v1_5', rsa.publicKey, Buffer.from(i, 'base64url'), Buffer.from(`${b}.${g}`)));
    return Response.json({ access_token: 'erisim', expires_in: 3600 }, { status: girisCevabi });
  }
  if (String(url).endsWith(':acknowledge')) return new Response('', { status: onayCevabi });
  return Response.json(abonelik.j ?? {}, { status: abonelik.durum });
};

const sor = async (govde = { kod: KOD, soru: SORU }, ek = {}) => {
  env.IMZA_ANAHTARI = imzaAnahtari;
  const r = await sunucu.fetch(new Request('https://s/dogrula', { method: 'POST', body: typeof govde === 'string' ? govde : JSON.stringify(govde) }), { ...env, ...ek });
  const j = await r.json();
  if (!j.belge) return { http: r.status, ...j };
  const [v, i] = j.belge.split('.');
  assert.ok(await subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, ec.publicKey, Buffer.from(i, 'base64url'), Buffer.from(v, 'base64url')), 'imza');
  return { http: r.status, ...JSON.parse(Buffer.from(v, 'base64url')) };
};
const onaylar = () => istekler.filter((x) => x.url.endsWith(':acknowledge'));

test('etkin ve onaylı abonelik açık döner, yeniden onaylanmaz', async () => {
  const s = await sor();
  assert.deepEqual([s.http, s.acik, s.urun, s.onayli, s.soru], [200, true, 'pro_monthly', true, SORU]);
  assert.equal(onaylar().length, 0);
  assert.equal(istekler.at(-1).url, `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.rainakara.compasspro/purchases/subscriptionsv2/tokens/${KOD}`);
  assert.equal(istekler.at(-1).yetki, 'Bearer erisim');
  assert.ok(!JSON.stringify(s).includes(KOD), 'kod yanıtta açık yazılmaz');
});
test('yeni satış onaylanır', async () => {
  abonelik.j = abone('ACTIVE', { onay: 'PENDING', urun: 'pro_yearly' });
  const s = await sor();
  assert.deepEqual([s.acik, s.onayli], [true, true]);
  assert.match(onaylar()[0].url, /\/subscriptions\/pro_yearly\/tokens\/.*:acknowledge$/);
});
test('onay başarısızsa açık döner ama onaylı değildir (telefon yeniden dener)', async () => {
  abonelik.j = abone('ACTIVE', { onay: 'PENDING' }); onayCevabi = 500;
  const s = await sor();
  assert.deepEqual([s.acik, s.onayli], [true, false]);
});
for (const d of ['PENDING', 'ON_HOLD', 'PAUSED', 'EXPIRED', 'PENDING_PURCHASE_CANCELED', 'UNSPECIFIED']) {
  test(`${d}: Pro açılmaz, onaylanmaz`, async () => {
    abonelik.j = abone(d, { onay: 'PENDING' });
    assert.equal((await sor()).acik, false);
    assert.equal(onaylar().length, 0);
  });
}
test('iptal edilmiş ama süresi süren açık, süresi biten kapalı', async () => {
  abonelik.j = abone('CANCELED'); assert.equal((await sor()).acik, true);
  abonelik.j = abone('CANCELED', { gun: -1 }); assert.equal((await sor()).acik, false);
});
test('ödeme gecikmesi (tolerans süresi) açık', async () => {
  abonelik.j = abone('IN_GRACE_PERIOD', { gun: 3 }); assert.equal((await sor()).acik, true);
});
test('başka ürünün kodu ve uydurma kod Pro açmaz', async () => {
  abonelik.j = abone('ACTIVE', { urun: 'baska' }); assert.deepEqual([(await sor()).acik, (await sor()).durum], [false, 'BASKA_URUN']);
  for (const k of [400, 404, 410]) { abonelik = { durum: k }; assert.deepEqual([(await sor()).acik, (await sor()).durum], [false, 'GECERSIZ']); }
});
test('Google arızası ve ayar hatası imzalı "kapalı" değil, 503 döner', async () => {
  for (const k of [401, 403, 429, 500, 503]) { abonelik = { durum: k }; assert.equal((await sor()).http, 503); }
  girisCevabi = 400; env.GOOGLE_HESAP = JSON.stringify({ client_email: 'yeni@x', private_key: pem });
  assert.equal((await sor()).http, 503);
  env.GOOGLE_HESAP = undefined; assert.equal((await sor()).http, 503);
});
test('bozuk istek Google\'a gitmeden reddedilir', async () => {
  for (const g of ['', 'x', 'null', '{}', { kod: KOD }, { kod: 5, soru: SORU }, { kod: '../../x/' + KOD, soru: SORU }, { kod: KOD, soru: 'kısa' }, { kod: 'a'.repeat(5000), soru: SORU }]) {
    assert.equal((await sor(g)).http, 400);
  }
  assert.equal(istekler.length, 0);
});
test('istek sınırı aşılınca 429', async () => {
  assert.equal((await sor(undefined, { SINIR: { limit: async () => ({ success: false }) } })).http, 429);
  assert.equal(istekler.length, 0);
});
test('Google girişi yeniden kullanılır', async () => {
  await sor(); await sor();
  assert.equal(istekler.filter((x) => x.url.includes('oauth2')).length, 1);
});
test('başka yollar 404, ana sayfa bilgi vermez', async () => {
  assert.equal((await sunucu.fetch(new Request('https://s/dogrula'), env)).status, 404);
  assert.deepEqual(await (await sunucu.fetch(new Request('https://s/'), env)).json(), { tamam: true });
});

const durum = async (ek = { DURUM: 'acik' }) => {
  env.IMZA_ANAHTARI = imzaAnahtari;
  const r = await sunucu.fetch(new Request('https://s/durum'), { ...env, ...ek });
  return [r.status, await r.text()];
};
test('durum adresi varsayılan olarak kapalı', async () => {
  assert.equal((await durum({}))[0], 404);
  assert.equal(istekler.length, 0);
});
test('durum yalnızca kısa kod döner: çalışıyor, yetki eksik, API kapalı', async () => {
  const hesap = () => { env.GOOGLE_HESAP = JSON.stringify({ client_email: `durum${no++}@gizli-proje`, private_key: pem }); };
  for (const [http, j, beklenen] of [
    [404, {}, 'calisiyor'], [400, {}, 'calisiyor'],
    [403, { error: { message: 'gizli-proje insufficient permissions', errors: [{ reason: 'permissionDenied' }] } }, 'yetki_eksik'],
    [403, { error: { message: 'project 123456', details: [{ reason: 'SERVICE_DISABLED' }] } }, 'api_kapali'],
    [401, { error: { message: 'insufficient permissions' } }, 'yetki_eksik'],
    [500, {}, 'google_hatasi'],
  ]) {
    hesap(); abonelik = { durum: http, j };
    assert.deepEqual(await durum(), [200, JSON.stringify({ durum: beklenen })]);
  }
  env.GOOGLE_HESAP = 'bozuk'; assert.deepEqual(await durum(), [200, '{"durum":"giris_hatasi"}']);
  hesap(); abonelik = { durum: 404 };
  assert.deepEqual(await durum({ DURUM: 'acik', IMZA_ANAHTARI: 'x' }), [200, '{"durum":"imza_anahtari_hatasi"}']);
});
test('durum sonucu saklanır, istek sınırı onda da geçerli', async () => {
  abonelik = { durum: 404 };
  await durum(); const n = istekler.length; await durum(); assert.equal(istekler.length, n);
  assert.equal((await durum({ DURUM: 'acik', SINIR: { limit: async () => ({ success: false }) } }))[0], 429);
});
test('günlüğe satın alma kodu ve Google metni düşmez', async () => {
  const eski = console.error, l = []; console.error = (...a) => l.push(a.join(' '));
  try { abonelik = { durum: 403, j: { error: { message: `gizli ${KOD}` } } }; assert.equal((await sor()).http, 503); } finally { console.error = eski; }
  assert.deepEqual(l, ['google 403 yetki_eksik']);
});
