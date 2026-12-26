// App Store işlemlerinin denetimi. Zincir openssl ile üretilir, gerçek Apple anahtarı kullanılmaz.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash, sign, X509Certificate } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';
import sunucu, { appleCoz, appleSorgula } from './sunucu.js';

const k = mkdtempSync(join(tmpdir(), 'apple-'));
after(() => rmSync(k, { recursive: true, force: true }));
const o = (...a) => execFileSync('openssl', a, { cwd: k, stdio: 'pipe' });
function sertifika(ad, egri, ust, ek) {
  o('ecparam', '-name', egri, '-genkey', '-noout', '-out', `${ad}.key`);
  writeFileSync(join(k, `${ad}.ext`), ek);
  if (!ust) {
    writeFileSync(join(k, `${ad}.cnf`), `[req]\ndistinguished_name=d\nx509_extensions=x\nprompt=no\n[d]\nCN=${ad}\n[x]\n${ek}`);
    o('req', '-x509', '-new', '-key', `${ad}.key`, '-days', '3650', '-sha384', '-config', `${ad}.cnf`, '-out', `${ad}.pem`);
  } else {
    o('req', '-new', '-key', `${ad}.key`, '-subj', `/CN=${ad}`, '-out', `${ad}.csr`);
    o('x509', '-req', '-in', `${ad}.csr`, '-CA', `${ust}.pem`, '-CAkey', `${ust}.key`, '-CAcreateserial', '-days', '3000', '-sha384', '-extfile', `${ad}.ext`, '-out', `${ad}.pem`);
  }
  return new X509Certificate(readFileSync(join(k, `${ad}.pem`))).raw;
}
const CA = 'basicConstraints=critical,CA:TRUE\n', UC = 'basicConstraints=critical,CA:FALSE\n';
const kok = sertifika('kok', 'secp384r1', null, CA);
const ara = sertifika('ara', 'secp384r1', 'kok', `${CA}1.2.840.113635.100.6.2.1=DER:0500\n`);
const uc = sertifika('uc', 'prime256v1', 'ara', `${UC}1.2.840.113635.100.6.11.1=DER:0500\n`);
const isaretsiz = sertifika('isaretsiz', 'prime256v1', 'ara', UC);
const sahteKok = sertifika('sahte', 'secp384r1', null, CA);
const sahteAra = sertifika('sahteara', 'secp384r1', 'sahte', `${CA}1.2.840.113635.100.6.2.1=DER:0500\n`);
const sahteUc = sertifika('sahteuc', 'prime256v1', 'sahteara', `${UC}1.2.840.113635.100.6.11.1=DER:0500\n`);
const IZ = createHash('sha256').update(kok).digest('hex');

const GUN = 864e5;
const islem = (ek = {}) => ({
  bundleId: 'com.rainakara.compasspro', environment: 'Production', productId: 'pro_monthly', type: 'Auto-Renewable Subscription',
  transactionId: '2', originalTransactionId: '1', signedDate: Date.now(), expiresDate: Date.now() + 30 * GUN, ...ek,
});
function jws(v = islem(), { zincir = [uc, ara, kok], anahtar = 'uc', alg = 'ES256' } = {}) {
  const u = (x) => Buffer.from(JSON.stringify(x)).toString('base64url');
  const g = `${u({ alg, x5c: zincir.map((x) => Buffer.from(x).toString('base64')) })}.${u(v)}`;
  const i = sign('sha256', Buffer.from(g), { key: readFileSync(join(k, `${anahtar}.key`)), dsaEncoding: 'ieee-p1363' });
  return `${g}.${i.toString('base64url')}`;
}

test('geçerli abonelik açılır; deneme ortamı (TestFlight, inceleme) da kabul edilir', async () => {
  for (const environment of ['Production', 'Sandbox']) {
    const s = await appleSorgula(jws(islem({ environment })), IZ);
    assert.deepEqual([s.acik, s.durum, s.urun, s.onayli], [true, 'ACTIVE', 'pro_monthly', true]);
  }
});
test('süresi dolan, iade edilen ve yükseltilen işlem Pro açmaz', async () => {
  assert.equal((await appleSorgula(jws(islem({ expiresDate: Date.now() - 1 })), IZ)).durum, 'EXPIRED');
  assert.equal((await appleSorgula(jws(islem({ revocationDate: Date.now() })), IZ)).durum, 'REVOKED');
  assert.equal((await appleSorgula(jws(islem({ isUpgraded: true })), IZ)).durum, 'UPGRADED');
  for (const e of [{ expiresDate: 0 }, { revocationDate: 1 }, { isUpgraded: true }]) assert.equal((await appleSorgula(jws(islem(e)), IZ)).acik, false);
});
test('başka uygulama, başka ürün ve Xcode ortamı reddedilir', async () => {
  assert.equal((await appleSorgula(jws(islem({ bundleId: 'com.baska' })), IZ)).acik, false);
  assert.equal((await appleSorgula(jws(islem({ environment: 'Xcode' })), IZ)).acik, false);
  assert.equal((await appleSorgula(jws(islem({ productId: 'baska' })), IZ)).durum, 'BASKA_URUN');
});
test('sahte imza ve sahte zincir reddedilir', async () => {
  const j = jws(), [b, g, i] = j.split('.');
  assert.ok(await appleCoz(j, IZ));
  const degisik = Buffer.from(JSON.stringify(islem({ expiresDate: Date.now() + 999 * GUN }))).toString('base64url');
  for (const kotu of [
    `${b}.${degisik}.${i}`, `${b}.${g}`, `${j}.x`, 'a.b.c', '',
    jws(islem(), { anahtar: 'ara' }),
    jws(islem(), { alg: 'none' }),
    jws(islem(), { zincir: [sahteUc, sahteAra, sahteKok], anahtar: 'sahteuc' }), // kendi kökü
    jws(islem(), { zincir: [sahteUc, sahteAra, kok], anahtar: 'sahteuc' }), // gerçek kök, sahte ara
    jws(islem(), { zincir: [sahteUc, ara, kok], anahtar: 'sahteuc' }), // gerçek ara, sahte uç
    jws(islem(), { zincir: [isaretsiz, ara, kok], anahtar: 'isaretsiz' }), // App Store işareti yok
    jws(islem(), { zincir: [uc, ara] }),
    jws(islem({ signedDate: Date.now() - 9999 * GUN })), jws(islem({ signedDate: undefined })),
  ]) assert.equal(await appleCoz(kotu, IZ), null);
  // Varsayılan kök Apple'ın gerçek köküdür: bizim ürettiğimiz zincir geçmez.
  assert.equal(await appleCoz(j), null);
});
test('sunucu iPhone isteğini kabul eder, uydurma işleme imzalı "kapalı" döner, Google\'a gitmez', async () => {
  const eski = globalThis.fetch;
  globalThis.fetch = async () => assert.fail('dışarı istek gitmemeli');
  try {
    const { subtle } = crypto;
    const ec = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
    const env = { IMZA_ANAHTARI: Buffer.from(await subtle.exportKey('pkcs8', ec.privateKey)).toString('base64') };
    const sor = async (kod, magaza) => {
      const r = await sunucu.fetch(new Request('https://s/dogrula', { method: 'POST', body: JSON.stringify({ kod, magaza, soru: 'ab'.repeat(16) }) }), env);
      const j = await r.json();
      return [r.status, j.belge && JSON.parse(Buffer.from(j.belge.split('.')[0], 'base64url'))];
    };
    const kod = jws();
    assert.ok(kod.length > 2000, 'sertifikalı işlem uzun');
    const [http, b] = await sor(kod, 'apple');
    assert.deepEqual([http, b.acik, b.durum, b.kod], [200, false, 'GECERSIZ', createHash('sha256').update(kod).digest('hex')]);
    assert.equal((await sor(kod))[0], 400); // Android isteğinde uzunluk sınırı sürer
    assert.equal((await sor('tek-parca-kod', 'apple'))[0], 400);
  } finally {
    globalThis.fetch = eski;
  }
});
