// node --test server/test/code_test.js
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { load } = require('./fake_gas');

const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const pem = privateKey.export({ format: 'pem', type: 'pkcs8' });
const DEV = 'AP97-TWM6-NT24'; // = deviceCodeFrom('test-android-id') في Dart
const tiny = 'data:image/jpeg;base64,' + Buffer.from('fake-jpeg').toString('base64');

function lic(env, device = DEV) {
  return JSON.parse(env.ctx.doGet({ parameter: { action: 'license', device } }).text);
}
function verify(l) {
  return crypto.verify('sha256', Buffer.from(l.payload), publicKey, Buffer.from(l.sig, 'base64'));
}
function parts(l) { return l.payload.split('|'); }

test('أول اتصال يبدأ تجربة 7 أيام، ومسح التطبيق مش بيجددها', () => {
  const env = load(pem);
  const a = lic(env);
  assert.equal(a.status, 'ok');
  assert.ok(verify(a));
  const [, dev, plan, exp] = parts(a);
  assert.equal(dev, DEV);
  assert.equal(plan, 'trial');
  assert.ok(Math.abs(Number(exp) - (Date.now() + 7 * 864e5)) < 5000);
  const b = lic(env); // نفس الجهاز بعد إعادة التثبيت
  assert.equal(parts(b)[3], exp, 'نفس نهاية التجربة');
  assert.equal(env.sheets['الأجهزة'].data.length, 2, 'صف واحد للجهاز');
  assert.equal(lic(env, 'bad').status, 'bad_device');
});

test('الطلب يبعت إيميل، والموافقة على السنوي تفتح سنة، والتجديد بـ 75 ويكمل من نهاية الاشتراك', () => {
  const env = load(pem);
  lic(env);
  const r = env.ctx.submitOrder({ name: 'أحمد', phone: '01012345678', platform: 'android', device: DEV, plan: 'annual', ref: '123', receipt: tiny });
  assert.equal(r.amount, 200);
  assert.equal(env.mails.length, 1);
  const link = env.mails[0].htmlBody.match(/href="([^"]*action=approve[^"]*)"/)[1];
  const k = new URL(link.replace(/&amp;/g, '&')).searchParams.get('k');
  assert.throws(() => env.ctx.decide(r.id, 'wrong', 'approve'));
  const d = env.ctx.decide(r.id, k, 'approve');
  assert.match(d.wa, /^https:\/\/wa\.me\/201012345678\?text=/);
  const l = lic(env);
  const [, , plan, exp, upd] = parts(l);
  assert.equal(plan, 'annual');
  assert.ok(Math.abs(Number(exp) - (Date.now() + 365 * 864e5)) < 5000);
  assert.equal(exp, upd);
  assert.equal(env.ctx.decide(r.id, k, 'approve').already, 'approved', 'مفيش موافقة مرتين');

  // التجديد
  assert.equal(l.config.plans.find((p) => p.id === 'annual').price, 75);
  const r2 = env.ctx.submitOrder({ name: 'أحمد', phone: '01012345678', platform: 'android', device: DEV, plan: 'annual', receipt: tiny });
  assert.equal(r2.amount, 75);
  env.ctx.decide_(r2.id, 'approve');
  assert.ok(Math.abs(Number(parts(lic(env))[3]) - (Date.now() + 730 * 864e5)) < 5000);
});

test('الشراء مرة واحدة: من غير انتهاء، والتحديثات لحد يوم الشراء', () => {
  const env = load(pem);
  const r = env.ctx.submitOrder({ name: 'سارة', phone: '01112223334', platform: 'android', device: DEV, plan: 'lifetime', receipt: tiny });
  assert.equal(r.amount, 400);
  env.ctx.decide_(r.id, 'approve');
  const [, , plan, exp, upd] = parts(lic(env));
  assert.equal(plan, 'lifetime');
  assert.equal(exp, '0');
  assert.ok(Math.abs(Number(upd) - Date.now()) < 5000);
  assert.ok(!lic(env).config.plans.some((p) => p.id === 'lifetime'), 'مش بيعرض الشراء مرة تانية');
});

test('رفض الطلبات الغلط والإيقاف ونقل الترخيص', () => {
  const env = load(pem);
  assert.throws(() => env.ctx.submitOrder({ name: 'x', phone: '010', device: DEV, receipt: tiny }), /التليفون/);
  assert.throws(() => env.ctx.submitOrder({ name: 'x', phone: '01012345678', platform: 'ios', device: DEV, receipt: tiny }), /لأندرويد/);
  assert.throws(() => env.ctx.submitOrder({ name: 'x', phone: '01012345678', device: 'XYZ', receipt: tiny }), /كود الجهاز/);
  assert.throws(() => env.ctx.submitOrder({ name: 'x', phone: '01012345678', device: DEV, receipt: 'data:text/plain;base64,AA' }), /صورة/);
  lic(env);
  env.sheets['الأجهزة'].data[1][6] = 'revoked';
  assert.equal(lic(env).status, 'revoked');
});

test('المفتاح بيشتغل حتى لو اتلصق في سطر واحد', () => {
  const env = load(pem.replace(/\n/g, ' '));
  assert.ok(verify(lic(env)));
});

test('تصدير تراخيص موقعة لاختبارات Dart', () => {
  const env = load(pem);
  const trial = lic(env);
  const r = env.ctx.submitOrder({ name: 'أ', phone: '01012345678', platform: 'android', device: DEV, plan: 'lifetime', receipt: tiny });
  env.ctx.decide_(r.id, 'approve');
  const lifetime = lic(env);
  const jwk = publicKey.export({ format: 'jwk' });
  const out = path.join(__dirname, '../../test/fixtures/server_licenses.json');
  fs.writeFileSync(out, JSON.stringify({ n: jwk.n, device: DEV, trial, lifetime }, null, 1));
});
