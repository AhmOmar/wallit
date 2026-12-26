/**
 * Walletak - سيرفر البيع المباشر على Google Sheet.
 *
 * - صفحة الشراء: الاسم، التليفون، كود الجهاز، رقم التحويل، وصورة إيصال InstaPay.
 * - إشعار بالإيميل لكل طلب، وفيه رابط موافقة آمن.
 * - التطبيق يسأل عن ترخيصه بكود الجهاز، والسكريبت يرد بترخيص موقّع بمفتاح RSA سري.
 * - التجربة المجانية بتبدأ أول مرة الجهاز يتصل، ومرة واحدة بس لكل جهاز.
 *
 * التركيب: انظر docs/دليل_البيع_المباشر.md
 */

const SHEET_DEVICES = 'الأجهزة';
const SHEET_ORDERS = 'الطلبات';
const SHEET_SETTINGS = 'الإعدادات';
const DAY = 24 * 60 * 60 * 1000;
const DEVICE_RE = /^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$/;

const DEVICE_HEADERS = ['كود الجهاز', 'أول تشغيل', 'نهاية التجربة', 'مدفوع لحد', 'شراء مرة واحدة في', 'اشترك سنوي قبل كده', 'الحالة', 'الاسم', 'التليفون', 'آخر اتصال'];
const D = { device: 0, firstSeen: 1, trialEnds: 2, paidUntil: 3, lifetimeAt: 4, hadAnnual: 5, status: 6, name: 7, phone: 8, lastCheck: 9 };

const ORDER_HEADERS = ['رقم الطلب', 'التاريخ', 'الاسم', 'التليفون', 'نوع الموبايل', 'كود الجهاز', 'الباقة', 'المبلغ', 'رقم التحويل', 'الإيصال', 'الحالة', 'تاريخ القرار'];
const O = { id: 0, created: 1, name: 2, phone: 3, platform: 4, device: 5, plan: 6, amount: 7, ref: 8, receipt: 9, status: 10, decidedAt: 11 };

const DEFAULT_SETTINGS = [
  ['price_lifetime', 400, 'سعر الشراء مرة واحدة (من غير تحديثات)'],
  ['price_annual', 200, 'سعر أول سنة (مع التحديثات)'],
  ['price_renewal', 75, 'سعر التجديد السنوي'],
  ['trial_days', 7, 'أيام التجربة المجانية'],
  ['instapay', '', 'عنوان InstaPay أو رقم المحفظة اللي العميل يحوّل عليه'],
  ['apk_url', '', 'رابط تحميل التطبيق (APK)'],
  ['admin_email', '', 'إيميلك لإشعارات الطلبات (لو فاضي يستخدم إيميل صاحب الشيت)'],
  ['support_whatsapp', '', 'رقم واتساب الدعم (مثال 201000000000)'],
];

// ───────────── الويب ─────────────

function doGet(e) {
  const p = (e && e.parameter) || {};
  if (p.action === 'license') return json_(licenseFor_(String(p.device || '').toUpperCase()));
  if (p.action === 'approve') return approvePage_(p.id, p.k);
  return buyPage_(p.device, p.plan);
}

function json_(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}

function buyPage_(device, plan) {
  const t = HtmlService.createTemplateFromFile('Buy');
  const s = settings_();
  t.device = DEVICE_RE.test(String(device || '').toUpperCase()) ? String(device).toUpperCase() : '';
  t.plan = ['lifetime', 'annual'].indexOf(plan) >= 0 ? plan : (plan === 'renewal' ? 'annual' : 'lifetime');
  t.s = s;
  return t.evaluate()
    .setTitle('Walletak - إدارة فلوسك')
    .addMetaTag('viewport', 'width=device-width, initial-scale=1');
}

// ───────────── الترخيص ─────────────

/** يرجع ترخيص الجهاز، ويسجله ويبدأ تجربته لو أول مرة يتصل. */
function licenseFor_(device) {
  if (!DEVICE_RE.test(device)) return { status: 'bad_device' };
  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    const s = settings_();
    const sh = sheet_(SHEET_DEVICES, DEVICE_HEADERS);
    const now = Date.now();
    let r = findRow_(sh, D.device, device);
    let row;
    if (r < 0) {
      row = [device, new Date(now), new Date(now + Number(s.trial_days) * DAY), '', '', false, 'active', '', '', new Date(now)];
      sh.appendRow(row);
    } else {
      row = sh.getRange(r, 1, 1, DEVICE_HEADERS.length).getValues()[0];
      sh.getRange(r, D.lastCheck + 1).setValue(new Date(now));
    }
    const lic = buildLicense_(row, now, s);
    if (lic.status === 'revoked') return { status: 'revoked', now: now, config: lic.config };
    lic.sig = sign_(lic.payload);
    return lic;
  } finally {
    lock.releaseLock();
  }
}

/** منطق الترخيص (دالة نقية عشان تتختبر). */
function buildLicense_(row, now, s) {
  const ms = function (v) { return v ? new Date(v).getTime() : 0; };
  const trialEnds = ms(row[D.trialEnds]);
  const paidUntil = ms(row[D.paidUntil]);
  const lifetimeAt = ms(row[D.lifetimeAt]);
  const hadAnnual = row[D.hadAnnual] === true || row[D.hadAnnual] === 'TRUE';

  const plans = [];
  if (!lifetimeAt) plans.push({ id: 'lifetime', title: 'شراء مرة واحدة', price: Number(s.price_lifetime), note: 'النسخة الحالية للأبد، من غير تحديثات أو دعم' });
  if (hadAnnual) plans.push({ id: 'annual', title: 'تجديد سنوي', price: Number(s.price_renewal), note: 'سنة كمان مع كل التحديثات' });
  else plans.push({ id: 'annual', title: 'اشتراك سنوي', price: Number(s.price_annual), note: 'سنة مع كل التحديثات، والتجديد بعدها ' + s.price_renewal + ' جنيه' });
  const config = { instapay: String(s.instapay || ''), plans: plans };

  if (String(row[D.status]) === 'revoked') return { status: 'revoked', config: config };

  let plan, exp, upd;
  if (lifetimeAt) {
    plan = 'lifetime'; exp = 0; upd = Math.max(lifetimeAt, paidUntil);
  } else if (paidUntil) {
    plan = 'annual'; exp = paidUntil; upd = paidUntil;
  } else {
    plan = 'trial'; exp = trialEnds; upd = trialEnds;
  }
  const payload = ['WL1', row[D.device], plan, exp, upd, now].join('|');
  return { status: 'ok', payload: payload, now: now, config: config };
}

function sign_(payload) {
  const key = PropertiesService.getScriptProperties().getProperty('PRIVATE_KEY');
  if (!key) throw new Error('PRIVATE_KEY غير موجود. شغّل من القائمة: Walletak > تعيين المفتاح السري');
  return Utilities.base64Encode(Utilities.computeRsaSha256Signature(payload, normalizePem_(key)));
}

/** يصلّح المفتاح لو اتلصق في سطر واحد أو بمسافات. */
function normalizePem_(k) {
  const body = String(k).replace(/\\n/g, '\n')
    .replace(/-----BEGIN PRIVATE KEY-----/, '').replace(/-----END PRIVATE KEY-----/, '')
    .replace(/\s+/g, '');
  const lines = body.match(/.{1,64}/g) || [];
  return '-----BEGIN PRIVATE KEY-----\n' + lines.join('\n') + '\n-----END PRIVATE KEY-----\n';
}

// ───────────── الطلبات ─────────────

/** يتنادى من صفحة الشراء. */
function submitOrder(o) {
  const name = String(o.name || '').trim().slice(0, 80);
  const phone = String(o.phone || '').replace(/[^\d+]/g, '').slice(0, 20);
  const device = String(o.device || '').trim().toUpperCase();
  const platform = o.platform === 'ios' ? 'ios' : 'android';
  const plan = o.plan === 'lifetime' ? 'lifetime' : 'annual';
  const ref = String(o.ref || '').trim().slice(0, 60);
  if (!name || phone.length < 8) throw new Error('اكتب الاسم ورقم التليفون صح');
  if (platform === 'ios') throw new Error('التطبيق متاح لأندرويد بس حالياً');
  if (!DEVICE_RE.test(device)) throw new Error('كود الجهاز مش صحيح. هتلاقيه في التطبيق في شاشة الاشتراك');
  if (!o.receipt || String(o.receipt).length > 7000000) throw new Error('ارفع صورة الإيصال (أقل من 5 ميجا)');

  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    const s = settings_();
    const orders = sheet_(SHEET_ORDERS, ORDER_HEADERS);
    const pending = orders.getDataRange().getValues().filter(function (r) { return r[O.device] === device && r[O.status] === 'pending'; });
    if (pending.length >= 3) throw new Error('عندك طلبات لسه بنراجعها. هنرد عليك قريب');

    const devices = sheet_(SHEET_DEVICES, DEVICE_HEADERS);
    const r = findRow_(devices, D.device, device);
    const devRow = r > 0 ? devices.getRange(r, 1, 1, DEVICE_HEADERS.length).getValues()[0] : null;
    const hadAnnual = devRow && (devRow[D.hadAnnual] === true || devRow[D.hadAnnual] === 'TRUE');
    const amount = plan === 'lifetime' ? Number(s.price_lifetime) : (hadAnnual ? Number(s.price_renewal) : Number(s.price_annual));

    // رقم فريد: التاريخ + 6 حروف عشوائية من UUID (مستحيل عملياً يتكرر حتى لو طلبين في نفس الثانية)
    const id = 'W' + Utilities.formatDate(new Date(), 'Africa/Cairo', 'yyMMdd') + '-' + Utilities.getUuid().replace(/-/g, '').slice(0, 6).toUpperCase();
    const m = String(o.receipt).match(/^data:(image\/[a-z]+);base64,(.+)$/);
    if (!m) throw new Error('الإيصال لازم يكون صورة');
    const blob = Utilities.newBlob(Utilities.base64Decode(m[2]), m[1], id + '_' + device + '.jpg');
    const file = receiptsFolder_().createFile(blob);

    orders.appendRow([id, new Date(), name, "'" + phone, platform, device, plan === 'lifetime' ? 'lifetime' : (hadAnnual ? 'renewal' : 'annual'), amount, "'" + ref, file.getUrl(), 'pending', '']);
    if (devRow && r > 0) {
      devices.getRange(r, D.name + 1, 1, 2).setValues([[name, "'" + phone]]);
    }
    notifyAdmin_(id, name, phone, device, plan, amount, ref, file.getUrl());
    return { ok: true, id: id, amount: amount };
  } finally {
    lock.releaseLock();
  }
}

function notifyAdmin_(id, name, phone, device, plan, amount, ref, receiptUrl) {
  const s = settings_();
  const to = s.admin_email || Session.getEffectiveUser().getEmail();
  const link = ScriptApp.getService().getUrl() + '?action=approve&id=' + id + '&k=' + adminKey_(id);
  MailApp.sendEmail({
    to: to,
    subject: 'طلب Walletak جديد: ' + name + ' - ' + amount + ' ج.م',
    htmlBody:
      '<div dir="rtl" style="font-family:sans-serif">' +
      '<h3>طلب جديد ' + id + '</h3>' +
      '<p>الاسم: ' + esc_(name) + '<br>التليفون: ' + esc_(phone) + '<br>كود الجهاز: <b>' + device + '</b>' +
      '<br>الباقة: ' + plan + '<br>المبلغ: <b>' + amount + ' ج.م</b><br>رقم التحويل: ' + esc_(ref) + '</p>' +
      '<p><a href="' + receiptUrl + '">صورة الإيصال</a></p>' +
      '<p>اتأكد إن المبلغ وصل في تطبيق البنك أو InstaPay الأول، وبعدين:</p>' +
      '<p><a href="' + link + '" style="background:#5B4BF5;color:#fff;padding:10px 18px;border-radius:10px;text-decoration:none">مراجعة الطلب والموافقة</a></p>' +
      '</div>',
  });
}

function approvePage_(id, k) {
  if (!id || k !== adminKey_(id)) return HtmlService.createHtmlOutput('<p dir="rtl">رابط غير صالح</p>');
  const orders = sheet_(SHEET_ORDERS, ORDER_HEADERS);
  const r = findRow_(orders, O.id, id);
  if (r < 0) return HtmlService.createHtmlOutput('<p dir="rtl">الطلب مش موجود</p>');
  const t = HtmlService.createTemplateFromFile('Approve');
  t.order = orders.getRange(r, 1, 1, ORDER_HEADERS.length).getDisplayValues()[0];
  t.id = id;
  t.k = k;
  return t.evaluate().setTitle('مراجعة طلب ' + id).addMetaTag('viewport', 'width=device-width, initial-scale=1');
}

/** يتنادى من صفحة المراجعة. */
function decide(id, k, decision) {
  if (k !== adminKey_(id)) throw new Error('رابط غير صالح');
  return decide_(id, decision);
}

function decide_(id, decision) {
  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    const orders = sheet_(SHEET_ORDERS, ORDER_HEADERS);
    const r = findRow_(orders, O.id, id);
    if (r < 0) throw new Error('الطلب مش موجود');
    const o = orders.getRange(r, 1, 1, ORDER_HEADERS.length).getValues()[0];
    if (o[O.status] !== 'pending') return { ok: true, already: o[O.status] };
    if (decision === 'approve') applyPayment_(o[O.device], o[O.plan], o[O.name], o[O.phone]);
    orders.getRange(r, O.status + 1, 1, 2).setValues([[decision === 'approve' ? 'approved' : 'rejected', new Date()]]);
    const phone = waPhone_(String(o[O.phone]));
    const msg = decision === 'approve'
      ? 'أهلاً ' + o[O.name] + '، تم تفعيل Walletak على جهازك. افتح التطبيق واضغط "تحقق من التفعيل". شكراً لك!'
      : 'أهلاً ' + o[O.name] + '، للأسف مقدرناش نأكد التحويل الخاص بطلبك ' + id + '. ممكن تبعتلنا صورة الإيصال تاني؟';
    return { ok: true, status: decision, wa: 'https://wa.me/' + phone + '?text=' + encodeURIComponent(msg) };
  } finally {
    lock.releaseLock();
  }
}

/** يطبّق الدفع على الجهاز: مرة واحدة = للأبد، سنوي/تجديد = سنة من تاريخ الانتهاء أو من النهارده. */
function applyPayment_(device, plan, name, phone) {
  const sh = sheet_(SHEET_DEVICES, DEVICE_HEADERS);
  let r = findRow_(sh, D.device, device);
  const now = Date.now();
  if (r < 0) {
    sh.appendRow([device, new Date(now), new Date(now), '', '', false, 'active', name, phone, '']);
    r = sh.getLastRow();
  }
  const row = sh.getRange(r, 1, 1, DEVICE_HEADERS.length).getValues()[0];
  if (plan === 'lifetime') {
    if (!row[D.lifetimeAt]) row[D.lifetimeAt] = new Date(now);
  } else {
    const current = row[D.paidUntil] ? new Date(row[D.paidUntil]).getTime() : 0;
    row[D.paidUntil] = new Date(Math.max(now, current) + 365 * DAY);
    row[D.hadAnnual] = true;
  }
  row[D.status] = 'active';
  sh.getRange(r, 1, 1, DEVICE_HEADERS.length).setValues([row]);
}

// ───────────── قائمة الشيت ─────────────

function onOpen() {
  SpreadsheetApp.getUi().createMenu('Walletak')
    .addItem('1. تجهيز الشيت', 'setup')
    .addItem('2. تعيين المفتاح السري', 'setPrivateKey')
    .addSeparator()
    .addItem('موافقة على الطلب المحدد', 'approveSelected')
    .addItem('رفض الطلب المحدد', 'rejectSelected')
    .addSeparator()
    .addItem('إيقاف الجهاز المحدد', 'revokeSelected')
    .addItem('إعادة تشغيل الجهاز المحدد', 'unrevokeSelected')
    .addItem('نقل الترخيص لجهاز جديد', 'transferSelected')
    .addToUi();
}

function setup() {
  sheet_(SHEET_DEVICES, DEVICE_HEADERS);
  sheet_(SHEET_ORDERS, ORDER_HEADERS);
  settings_();
  receiptsFolder_();
  adminSecret_();
  SpreadsheetApp.getUi().alert('تم تجهيز الشيت. اكتب بياناتك في شيت "الإعدادات"، وبعدين: Walletak > تعيين المفتاح السري.');
}

function setPrivateKey() {
  const ui = SpreadsheetApp.getUi();
  const r = ui.prompt('المفتاح السري', 'الصق المفتاح السري (Private key) من صفحة توليد المفاتيح', ui.ButtonSet.OK_CANCEL);
  if (r.getSelectedButton() !== ui.Button.OK) return;
  const pem = normalizePem_(r.getResponseText());
  Utilities.computeRsaSha256Signature('test', pem); // يتأكد إن المفتاح سليم
  PropertiesService.getScriptProperties().setProperty('PRIVATE_KEY', pem);
  ui.alert('تم حفظ المفتاح. متحتفظش بيه في أي مكان تاني غير نسخة احتياطية آمنة.');
}

function selectedValue_(sheetName, col) {
  const sh = SpreadsheetApp.getActiveSheet();
  if (sh.getName() !== sheetName) throw new Error('افتح شيت "' + sheetName + '" وحدد صف');
  const r = sh.getActiveRange().getRow();
  if (r < 2) throw new Error('حدد صف فيه بيانات');
  return sh.getRange(r, col + 1).getValue();
}

function approveSelected() { showDecision_(decide_(selectedValue_(SHEET_ORDERS, O.id), 'approve')); }
function rejectSelected() { showDecision_(decide_(selectedValue_(SHEET_ORDERS, O.id), 'reject')); }

function showDecision_(res) {
  const html = res.already
    ? '<p dir="rtl">الطلب ده متراجع قبل كده: ' + res.already + '</p>'
    : '<p dir="rtl">تم. <a href="' + res.wa + '" target="_blank">ابعت رسالة واتساب للعميل</a></p>';
  SpreadsheetApp.getUi().showModalDialog(HtmlService.createHtmlOutput(html).setWidth(360).setHeight(120), 'Walletak');
}

function setDeviceStatus_(status) {
  const device = selectedValue_(SHEET_DEVICES, D.device);
  const sh = sheet_(SHEET_DEVICES, DEVICE_HEADERS);
  sh.getRange(findRow_(sh, D.device, device), D.status + 1).setValue(status);
}
function revokeSelected() { setDeviceStatus_('revoked'); }
function unrevokeSelected() { setDeviceStatus_('active'); }

/** لو العميل غيّر موبايله: ينقل المدفوع للجهاز الجديد ويوقف القديم. */
function transferSelected() {
  const ui = SpreadsheetApp.getUi();
  const oldDevice = selectedValue_(SHEET_DEVICES, D.device);
  const r = ui.prompt('نقل الترخيص', 'اكتب كود الجهاز الجديد', ui.ButtonSet.OK_CANCEL);
  if (r.getSelectedButton() !== ui.Button.OK) return;
  const nd = r.getResponseText().trim().toUpperCase();
  if (!DEVICE_RE.test(nd)) throw new Error('كود الجهاز مش صحيح');
  const sh = sheet_(SHEET_DEVICES, DEVICE_HEADERS);
  const or = findRow_(sh, D.device, oldDevice);
  const old = sh.getRange(or, 1, 1, DEVICE_HEADERS.length).getValues()[0];
  let nr = findRow_(sh, D.device, nd);
  if (nr < 0) { sh.appendRow([nd, new Date(), new Date(), '', '', false, 'active', '', '', '']); nr = sh.getLastRow(); }
  sh.getRange(nr, D.paidUntil + 1, 1, 3).setValues([[old[D.paidUntil], old[D.lifetimeAt], old[D.hadAnnual]]]);
  sh.getRange(nr, D.status + 1, 1, 3).setValues([['active', old[D.name], old[D.phone]]]);
  sh.getRange(or, D.status + 1).setValue('revoked');
  ui.alert('تم نقل الترخيص إلى ' + nd + ' وإيقاف ' + oldDevice);
}

// ───────────── أدوات ─────────────

function sheet_(name, headers) {
  const ss = SpreadsheetApp.getActive();
  let sh = ss.getSheetByName(name);
  if (!sh) {
    sh = ss.insertSheet(name);
    sh.appendRow(headers);
    sh.setFrozenRows(1);
    sh.setRightToLeft(true);
    sh.getRange(1, 1, 1, headers.length).setFontWeight('bold').setBackground('#EEF0FF');
  }
  return sh;
}

function settings_() {
  const ss = SpreadsheetApp.getActive();
  let sh = ss.getSheetByName(SHEET_SETTINGS);
  if (!sh) {
    sh = ss.insertSheet(SHEET_SETTINGS);
    sh.appendRow(['المفتاح', 'القيمة', 'الشرح']);
    DEFAULT_SETTINGS.forEach(function (r) { sh.appendRow(r); });
    sh.setRightToLeft(true);
    sh.getRange(1, 1, 1, 3).setFontWeight('bold').setBackground('#EEF0FF');
  }
  const out = {};
  DEFAULT_SETTINGS.forEach(function (r) { out[r[0]] = r[1]; });
  sh.getDataRange().getValues().slice(1).forEach(function (r) { if (r[0] && r[1] !== '') out[r[0]] = r[1]; });
  return out;
}

function findRow_(sh, col, value) {
  const last = sh.getLastRow();
  if (last < 2) return -1;
  const vals = sh.getRange(2, col + 1, last - 1, 1).getValues();
  for (let i = 0; i < vals.length; i++) if (String(vals[i][0]) === String(value)) return i + 2;
  return -1;
}

function receiptsFolder_() {
  const props = PropertiesService.getScriptProperties();
  const id = props.getProperty('RECEIPTS_FOLDER');
  if (id) { try { return DriveApp.getFolderById(id); } catch (e) { /* اتمسح: نعمل واحد جديد */ } }
  const f = DriveApp.createFolder('Walletak - إيصالات الدفع');
  props.setProperty('RECEIPTS_FOLDER', f.getId());
  return f;
}

function adminSecret_() {
  const props = PropertiesService.getScriptProperties();
  let s = props.getProperty('ADMIN_SECRET');
  if (!s) { s = Utilities.getUuid() + Utilities.getUuid(); props.setProperty('ADMIN_SECRET', s); }
  return s;
}

function adminKey_(id) {
  const raw = Utilities.computeHmacSha256Signature(String(id), adminSecret_());
  return Utilities.base64EncodeWebSafe(raw).replace(/=+$/, '').slice(0, 32);
}

function waPhone_(p) {
  let d = String(p).replace(/\D/g, '');
  if (d.indexOf('00') === 0) d = d.slice(2);
  if (d.indexOf('01') === 0 && d.length === 11) d = '2' + d; // رقم مصري
  return d;
}

function esc_(s) {
  return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; });
}
