// بيئة وهمية لخدمات Google Apps Script عشان نختبر Code.gs على الكمبيوتر بـ Node.
const crypto = require('crypto');
const fs = require('fs');
const vm = require('vm');
const path = require('path');

function makeSheet(name) {
  const data = [];
  const chain = () => api;
  const api = {
    name, data,
    getName: () => name,
    appendRow: (row) => { data.push(row.slice()); },
    getLastRow: () => data.length,
    setFrozenRows: chain, setRightToLeft: chain,
    getDataRange: () => api.getRange(1, 1, Math.max(data.length, 1), Math.max(1, ...data.map((r) => r.length))),
    getRange: (r, c, nr = 1, nc = 1) => {
      const range = {
        getValues: () => Array.from({ length: nr }, (_, i) => Array.from({ length: nc }, (_, j) => {
          const v = (data[r - 1 + i] || [])[c - 1 + j];
          return v === undefined ? '' : v;
        })),
        getDisplayValues: () => range.getValues().map((row) => row.map((v) => (v instanceof Date ? v.toISOString() : String(v)))),
        setValues: (vals) => { vals.forEach((row, i) => row.forEach((v, j) => {
          while (data.length < r + i) data.push([]);
          data[r - 1 + i][c - 1 + j] = typeof v === 'string' && v.startsWith("'") ? v.slice(1) : v;
        })); return range; },
        setValue: (v) => range.setValues([[v]]),
        setFontWeight: () => range, setBackground: () => range,
        getRow: () => r,
      };
      return range;
    },
  };
  return api;
}

function load(privatePem) {
  const sheets = {};
  const props = { PRIVATE_KEY: privatePem };
  const mails = [];
  const files = [];
  const folder = {
    getId: () => 'folder1',
    createFile: (b) => { files.push(b); return { getUrl: () => 'https://drive/' + b.name }; },
  };
  const ctx = {
    console, Date, Math, JSON, String, Number, Array, Object, encodeURIComponent, RegExp, Error,
    SpreadsheetApp: {
      getActive: () => ({
        getSheetByName: (n) => sheets[n] || null,
        insertSheet: (n) => (sheets[n] = makeSheet(n)),
      }),
    },
    LockService: { getScriptLock: () => ({ waitLock() {}, releaseLock() {} }) },
    PropertiesService: { getScriptProperties: () => ({ getProperty: (k) => props[k] || null, setProperty: (k, v) => { props[k] = v; } }) },
    Utilities: {
      computeRsaSha256Signature: (value, key) => [...crypto.sign('sha256', Buffer.from(value, 'utf8'), key)],
      base64Encode: (bytes) => Buffer.from(bytes.map((b) => b & 255)).toString('base64'),
      base64EncodeWebSafe: (bytes) => Buffer.from(bytes.map((b) => b & 255)).toString('base64url'),
      base64Decode: (s) => [...Buffer.from(s, 'base64')],
      computeHmacSha256Signature: (v, k) => [...crypto.createHmac('sha256', k).update(v).digest()],
      getUuid: () => crypto.randomUUID(),
      formatDate: (d) => d.toISOString().replace(/\D/g, '').slice(2, 14),
      newBlob: (bytes, type, name) => ({ bytes, type, name }),
    },
    DriveApp: {
      getFolderById: () => folder,
      createFolder: () => folder,
    },
    MailApp: { sendEmail: (m) => mails.push(m) },
    ScriptApp: { getService: () => ({ getUrl: () => 'https://script.google.com/macros/s/TEST/exec' }) },
    Session: { getEffectiveUser: () => ({ getEmail: () => 'owner@example.com' }) },
    ContentService: { createTextOutput: (t) => ({ setMimeType: () => ({ text: t }) }), MimeType: { JSON: 'json' } },
  };
  vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '../apps_script/Code.gs'), 'utf8'), ctx);
  return { ctx, sheets, props, mails, files };
}

module.exports = { load };
