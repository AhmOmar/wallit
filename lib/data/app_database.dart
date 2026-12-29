import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../platform/web_support.dart';
import 'seed_data.dart';

/// قاعدة البيانات المحلية للتطبيق (SQLite).
///
/// تُنشأ تلقائياً على هاتف كل مستخدم عند أول تشغيل، ولا تحتاج أي خادم.
/// عند تغيير بنية الجداول مستقبلاً: زِد [schemaVersion] وأضف خطوة في [_onUpgrade].
class AppDatabase {
  static const fileName = 'wallit.db';
  static const schemaVersion = 13;

  AppDatabase._(this.db, this._factory, this.path);
  Database db;
  final DatabaseFactory _factory;

  /// مسار ملف قاعدة البيانات (للنسخ الاحتياطي).
  final String path;

  static Future<AppDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? platformDatabaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    return AppDatabase._(await _openAt(f, dbPath), f, dbPath);
  }

  static Future<Database> _openAt(DatabaseFactory f, String dbPath) => f.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: schemaVersion,
          // المفاتيح الأجنبية تُفعّل في onOpen (بعد الإنشاء والترقية) وليس onConfigure، لأن إعادة بناء
          // جدول أثناء الترقية (مثل الإصدار 4) تتطلب إيقافها، ولا يمكن تغييرها داخل transaction.
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
          onOpen: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );

  /// محتوى ملف قاعدة البيانات (النسخة الاحتياطية في نسخة الويب، اللي مفيهاش ملفات).
  Future<Uint8List> readBytes() => _factory.readDatabaseBytes(path);

  /// استرجاع نسخة احتياطية: يتحقق أن [bytes] قاعدة Walletak صالحة، ثم يستبدل الملف ويعيد الفتح
  /// (مع الترقية تلقائياً لو النسخة من إصدار أقدم). لو الملف غير صالح يرمي [FormatException] ولا يلمس البيانات.
  Future<void> restoreFrom(List<int> bytes) async {
    final tmp = '$path.restore';
    final data = Uint8List.fromList(bytes);
    if (kIsWeb) {
      await _factory.writeDatabaseBytes(tmp, data);
    } else {
      await File(tmp).writeAsBytes(data, flush: true);
    }
    try {
      // الويب مبيدعمش singleInstance: false، والمسار المؤقت مش مفتوح في أي حتة تانية.
      final probe = await _factory.openDatabase(tmp, options: OpenDatabaseOptions(readOnly: true, singleInstance: kIsWeb));
      try {
        final t = await probe.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('settings','accounts','transactions')");
        if (t.length != 3) throw const FormatException('not a Walletak backup');
      } finally {
        await probe.close();
      }
    } on FormatException {
      await _factory.deleteDatabase(tmp);
      rethrow;
    } catch (_) {
      await _factory.deleteDatabase(tmp);
      throw const FormatException('not a valid database file');
    }
    await db.close();
    await _factory.deleteDatabase(path);
    if (kIsWeb) {
      await _factory.writeDatabaseBytes(path, data);
      await _factory.deleteDatabase(tmp);
    } else {
      await File(tmp).rename(path);
    }
    db = await _openAt(_factory, path);
  }

  Future<void> close() => db.close();

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    for (final sql in [...schemaV1, ...migrationV2, ...migrationV3, ...migrationV4, ...migrationV5, ...migrationV6, ...migrationV7, ...migrationV8, ...migrationV9, ...migrationV10, ...migrationV11, ...migrationV12, ...migrationV13]) {
      batch.execute(sql);
    }
    await batch.commit(noResult: true);
    await seed(db);
  }

  static Future<void> _onUpgrade(Database db, int from, int to) async {
    if (from < 2) {
      for (final sql in migrationV2) {
        await db.execute(sql);
      }
    }
    if (from < 3) {
      for (final sql in migrationV3) {
        await db.execute(sql);
      }
    }
    if (from < 4) {
      for (final sql in migrationV4) {
        await db.execute(sql);
      }
    }
    if (from < 5) {
      for (final sql in migrationV5) {
        await db.execute(sql);
      }
    }
    if (from < 6) {
      for (final sql in migrationV6) {
        await db.execute(sql);
      }
    }
    if (from < 7) {
      for (final sql in migrationV7) {
        await db.execute(sql);
      }
    }
    if (from < 8) {
      for (final sql in migrationV8) {
        await db.execute(sql);
      }
    }
    if (from < 9) {
      for (final sql in migrationV9) {
        await db.execute(sql);
      }
    }
    if (from < 10) {
      for (final sql in migrationV10) {
        await db.execute(sql);
      }
    }
    if (from < 11) {
      for (final sql in migrationV11) {
        await db.execute(sql);
      }
    }
    if (from < 12) {
      for (final sql in migrationV12) {
        await db.execute(sql);
      }
    }
    if (from < 13) {
      for (final sql in migrationV13) {
        await db.execute(sql);
      }
    }
  }

  /// البيانات الافتراضية: الإعدادات، حساب نقدي، والفئات والعناصر بالعربية.
  static Future<void> seed(DatabaseExecutor db) async {
    final now = DateTime.now().toIso8601String();
    await db.insert('settings', {
      'id': 1,
      'currency_code': 'EGP',
      'language': 'ar',
      'month_start_day': 1,
      'theme_mode': 'system',
      'default_account_id': 1,
      'onboarding_done': 0,
      'updated_at': now,
    });
    await db.insert('accounts', {
      'id': 1,
      'name': 'نقدي',
      'type': 'cash',
      'opening_balance': 0,
      'icon': 'cash',
      'color': 0xFF2E7D32,
      'sort_order': 0,
      'created_at': now,
    });

    Future<void> insertAll(List<SeedCategory> list, String type) async {
      for (var i = 0; i < list.length; i++) {
        final c = list[i];
        final id = await db.insert('categories', {
          'name': c.name,
          'type': type,
          'icon': c.icon,
          'color': c.color,
          'sort_order': i,
          'is_default': 1,
          'created_at': now,
        });
        for (var j = 0; j < c.items.length; j++) {
          await db.insert('items', {
            'category_id': id,
            'name': c.items[j],
            'sort_order': j,
            'created_at': now,
          });
        }
      }
    }

    await insertAll(seedIncomeCategories, 'income');
    await insertAll(seedExpenseCategories, 'expense');
  }
}

/// الإصدار 2: أيقونة ولون اختياريان لكل بند (لو فاضيين يورث من الفئة).
const migrationV2 = <String>[
  'ALTER TABLE items ADD COLUMN icon TEXT',
  'ALTER TABLE items ADD COLUMN color INTEGER',
];

/// الإصدار 3: الميزانيات الشهرية لكل فئة، وقفل التطبيق.
const migrationV3 = <String>[
  '''
  CREATE TABLE budgets (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    category_id INTEGER NOT NULL UNIQUE REFERENCES categories(id) ON DELETE CASCADE,
    amount INTEGER NOT NULL CHECK (amount > 0),
    created_at TEXT NOT NULL
  )''',
  'ALTER TABLE settings ADD COLUMN app_lock INTEGER NOT NULL DEFAULT 0',
];

/// الإصدار 4: نوعا حساب جديدان: تطبيقات تمويل (financing) وتطبيقات استثمار (investment).
/// SQLite لا يعدّل قيد CHECK، فنعيد بناء جدول الحسابات بنفس الأعمدة والمعرّفات.
/// يعمل والمفاتيح الأجنبية متوقفة (انظر onOpen) حتى لا يمس حذف الجدول القديم حركات المستخدم.
const migrationV4 = <String>[
  '''
  CREATE TABLE accounts_v4 (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('cash','bank','wallet','card','financing','investment','other')),
    opening_balance INTEGER NOT NULL DEFAULT 0,
    icon TEXT NOT NULL DEFAULT 'cash',
    color INTEGER NOT NULL DEFAULT 4280391411,
    sort_order INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
  )''',
  '''
  INSERT INTO accounts_v4 (id, name, type, opening_balance, icon, color, sort_order, is_archived, created_at)
  SELECT id, name, type, opening_balance, icon, color, sort_order, is_archived, created_at FROM accounts''',
  'DROP TABLE accounts',
  'ALTER TABLE accounts_v4 RENAME TO accounts',
];

/// الإصدار 5: حسابات الدين (بطاقة ائتمان وتطبيقات تمويل) لها حد ائتماني اختياري،
/// والفاتورة ممكن تكون خطة أقساط على حساب دين (سدادها تحويل للحساب مش مصروف).
const migrationV5 = <String>[
  'ALTER TABLE accounts ADD COLUMN credit_limit INTEGER',
  'ALTER TABLE bills ADD COLUMN debt_account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL',
];

/// الإصدار 6: سحب العمليات من رسايل البنوك.
/// `card_last4`: آخر 4 أرقام من كروت الحساب (أكتر من كارت مفصولين بفاصلة) للمطابقة مع الرسالة.
/// `sms_imports`: كل رسالة عملية اتقرت، مستنية تأكيد المستخدم أو اتسجلت أو اتجاهلت.
/// `fingerprint` يمنع إن نفس الرسالة تتقري مرتين.
const migrationV6 = <String>[
  'ALTER TABLE accounts ADD COLUMN card_last4 TEXT',
  '''
  CREATE TABLE sms_imports (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    fingerprint TEXT NOT NULL UNIQUE,
    sender TEXT NOT NULL,
    body TEXT NOT NULL,
    received_at TEXT NOT NULL,
    amount INTEGER NOT NULL CHECK (amount > 0),
    direction TEXT NOT NULL CHECK (direction IN ('debit','credit')),
    last4 TEXT,
    merchant TEXT,
    bank TEXT,
    account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','added','ignored')),
    transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,
    created_at TEXT NOT NULL
  )''',
  'CREATE INDEX idx_sms_status ON sms_imports(status, received_at)',
];

/// الإصدار 7: الاقتراحات اللي المستخدم قال عليها "مش دلوقتي" (زي مصروف متكرر مش عايزه فاتورة).
const migrationV7 = <String>[
  '''
  CREATE TABLE dismissed_suggestions (
    key TEXT PRIMARY KEY,
    created_at TEXT NOT NULL
  )''',
];

/// الإصدار 8: ميزانية لبند واحد أو أكثر داخل الفئة.
/// نشيل قيد UNIQUE من category_id (فئة واحدة ممكن يبقى لها أكثر من ميزانية: للفئة كلها ولبنود منها)،
/// وجدول budget_items يحدد بنود كل ميزانية. ميزانية من غير بنود = الفئة كلها.
/// يعمل والمفاتيح الأجنبية متوقفة (انظر onOpen) زي الإصدار 4، فنفس المعرّفات بتتنقل.
const migrationV8 = <String>[
  '''
  CREATE TABLE budgets_v8 (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
    amount INTEGER NOT NULL CHECK (amount > 0),
    created_at TEXT NOT NULL
  )''',
  'INSERT INTO budgets_v8 (id, category_id, amount, created_at) SELECT id, category_id, amount, created_at FROM budgets',
  'DROP TABLE budgets',
  'ALTER TABLE budgets_v8 RENAME TO budgets',
  'CREATE INDEX idx_budgets_category ON budgets(category_id)',
  '''
  CREATE TABLE budget_items (
    budget_id INTEGER NOT NULL REFERENCES budgets(id) ON DELETE CASCADE,
    item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    PRIMARY KEY (budget_id, item_id)
  )''',
];

/// الإصدار 9: شكل التطبيق (لون وشكل الخلفية، نوع الكروت، مربع الحركات) وصورة الخلفية.
/// الصورة في جدول لوحدها عشان متتقريش مع الإعدادات في كل تحديث، وجوه القاعدة عشان تدخل في النسخة الاحتياطية.
const migrationV9 = <String>[
  "ALTER TABLE settings ADD COLUMN look_color TEXT NOT NULL DEFAULT 'blue'",
  "ALTER TABLE settings ADD COLUMN look_shape TEXT NOT NULL DEFAULT 'glow'",
  "ALTER TABLE settings ADD COLUMN look_card TEXT NOT NULL DEFAULT 'glass'",
  "ALTER TABLE settings ADD COLUMN look_tx TEXT NOT NULL DEFAULT 'each'",
  'CREATE TABLE wallpaper (id INTEGER PRIMARY KEY CHECK (id = 1), bytes BLOB NOT NULL)',
];

/// الإصدار 10: ألوان الفئات والبنود بقت من لوحة الألوان الجديدة (من غير فوشيا وبنفسجي).
/// كل لون قديم بيتحول لأقرب لون جديد، وأي لون مش في الجدول بيفضل زي ما هو.
final migrationV10 = <String>[
  for (final table in ['categories', 'items'])
    'UPDATE $table SET color = CASE color '
        '${[for (final e in _recolorV10.entries) 'WHEN ${e.key} THEN ${e.value}'].join(' ')} '
        'ELSE color END',
];

/// الإصدار 11: سبائك الذهب والفضة بالوزن والعيار.
/// `weight`: الوزن بالجرام ×1000. `purity`: العيار للذهب (24، 21...) أو النقاء للفضة (999، 925).
/// `dealer`: الشركة أو التاجر. `extra_per_gram`: اللي بيدفعه فوق سعر السوق للجرام (كاش باك)، أو أقل بالسالب.
/// `metal_prices`: سعر بيع الجرام لكل عيار وعملة. `price` من النت، و`manual_price` كتبه المستخدم وليه الأولوية.
/// SQLite لا يعدّل قيد CHECK، فنعيد بناء جدول الأصول عشان يقبل نوع 'silver'.
const migrationV11 = <String>[
  '''
  CREATE TABLE assets_v11 (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('real_estate','vehicle','gold','silver','stocks','deposit','crypto','other')),
    current_value INTEGER NOT NULL DEFAULT 0,
    purchase_value INTEGER,
    purchase_date TEXT,
    note TEXT,
    weight INTEGER CHECK (weight > 0),
    purity INTEGER,
    dealer TEXT,
    extra_per_gram INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''',
  '''
  INSERT INTO assets_v11 (id, name, type, current_value, purchase_value, purchase_date, note, created_at, updated_at)
  SELECT id, name, type, current_value, purchase_value, purchase_date, note, created_at, updated_at FROM assets''',
  'DROP TABLE assets',
  'ALTER TABLE assets_v11 RENAME TO assets',
  '''
  CREATE TABLE metal_prices (
    metal TEXT NOT NULL CHECK (metal IN ('gold','silver')),
    purity INTEGER NOT NULL,
    currency TEXT NOT NULL,
    price INTEGER,
    as_of TEXT,
    manual_price INTEGER,
    PRIMARY KEY (metal, purity, currency)
  )''',
];

/// الإصدار 12: الجنيهات الذهب. `coin_weight`: وزن العملة الواحدة بالجرام ×1000 (الجنيه = 8000)،
/// و`weight` فاضل هو الوزن الكلي، فالعدد = `weight` ÷ `coin_weight`. فاضي للسبايك.
const migrationV12 = <String>[
  'ALTER TABLE assets ADD COLUMN coin_weight INTEGER CHECK (coin_weight > 0)',
];

/// الإصدار 13: ذهب أو فضة اتدفع تمنهم من حساب. الشراء حركة `transfer` من الحساب ومن غير حساب مستلم،
/// فبيقلل رصيد الحساب من غير ما يتحسب مصروف، و`asset_id` بيربطه بالأصل.
const migrationV13 = <String>[
  'ALTER TABLE transactions ADD COLUMN asset_id INTEGER REFERENCES assets(id) ON DELETE SET NULL',
  'CREATE INDEX idx_tx_asset ON transactions(asset_id)',
];

const _recolorV10 = <int, int>{
  // ألوان الفئات الافتراضية القديمة
  0xFF6D4C41: 0xFF78909C,
  0xFF1E88E5: 0xFF1565C0,
  0xFF8E24AA: 0xFF388E3C,
  0xFF3949AB: 0xFF29B6F6,
  0xFFD81B60: 0xFFFBC02D,
  0xFF00ACC1: 0xFF90CAF9,
  0xFF455A64: 0xFF8E1B3A,
  0xFF757575: 0xFFB0BEC5,
  0xFF00897B: 0xFF29B6F6,
  0xFF5D4037: 0xFFEF6C00,
  // ألوان لوحة الاختيار القديمة
  0xFF10B981: 0xFF66BB6A,
  0xFF059669: 0xFF388E3C,
  0xFF14B8A6: 0xFF66BB6A,
  0xFF0D9488: 0xFF2E7D32,
  0xFF06B6D4: 0xFF4FC3F7,
  0xFF0EA5E9: 0xFF29B6F6,
  0xFF3B82F6: 0xFF1E88E5,
  0xFF2563EB: 0xFF1565C0,
  0xFF6366F1: 0xFF64B5F6,
  0xFF4F46E5: 0xFF0D47A1,
  0xFF8B5CF6: 0xFF64B5F6,
  0xFF7C3AED: 0xFF0D47A1,
  0xFFA855F7: 0xFF90CAF9,
  0xFFD946EF: 0xFFA63A50,
  0xFFEC4899: 0xFFA63A50,
  0xFFDB2777: 0xFF8E1B3A,
  0xFFF43F5E: 0xFFEF5350,
  0xFFE11D48: 0xFFE53935,
  0xFFEF4444: 0xFFE53935,
  0xFFF97316: 0xFFEF6C00,
  0xFFF59E0B: 0xFFFFA726,
  0xFFEAB308: 0xFFFBC02D,
  0xFF84CC16: 0xFF66BB6A,
  0xFF22C55E: 0xFF388E3C,
  0xFF78716C: 0xFF78909C,
  0xFF1E293B: 0xFF475569,
  0xFF92400E: 0xFFD84315,
  0xFF9F1239: 0xFF8E1B3A,
};

/// بنية الجداول - الإصدار 1.
/// المبالغ: INTEGER بوحدة ×1000 (انظر core/money.dart).
/// التواريخ: TEXT بصيغة yyyy-MM-dd، والأوقات: ISO-8601.
const schemaV1 = <String>[
  // الإعدادات (صف واحد فقط id = 1)
  '''
  CREATE TABLE settings (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    currency_code TEXT NOT NULL DEFAULT 'EGP',
    language TEXT NOT NULL DEFAULT 'ar',
    month_start_day INTEGER NOT NULL DEFAULT 1 CHECK (month_start_day BETWEEN 1 AND 31),
    theme_mode TEXT NOT NULL DEFAULT 'system',
    default_account_id INTEGER,
    onboarding_done INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL
  )''',

  // الحسابات: نقدي، بنك، محفظة إلكترونية، بطاقة
  '''
  CREATE TABLE accounts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('cash','bank','wallet','card','other')),
    opening_balance INTEGER NOT NULL DEFAULT 0,
    icon TEXT NOT NULL DEFAULT 'cash',
    color INTEGER NOT NULL DEFAULT 4280391411,
    sort_order INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
  )''',

  // الفئات الرئيسية: دخل أو مصروف
  '''
  CREATE TABLE categories (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('income','expense')),
    icon TEXT NOT NULL DEFAULT 'other',
    color INTEGER NOT NULL DEFAULT 4285427310,
    sort_order INTEGER NOT NULL DEFAULT 0,
    is_default INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
  )''',

  // العناصر التابعة لكل فئة (مثال: سكن ← كهرباء)
  '''
  CREATE TABLE items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    sort_order INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
  )''',

  // أهداف الادخار
  '''
  CREATE TABLE savings_goals (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    target_amount INTEGER NOT NULL,
    saved_amount INTEGER NOT NULL DEFAULT 0,
    target_date TEXT,
    icon TEXT NOT NULL DEFAULT 'savings',
    color INTEGER NOT NULL DEFAULT 4280391411,
    is_completed INTEGER NOT NULL DEFAULT 0,
    note TEXT,
    created_at TEXT NOT NULL
  )''',

  // الأصول: عقار، سيارة، ذهب، أسهم...
  '''
  CREATE TABLE assets (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('real_estate','vehicle','gold','stocks','deposit','crypto','other')),
    current_value INTEGER NOT NULL DEFAULT 0,
    purchase_value INTEGER,
    purchase_date TEXT,
    note TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''',

  // الفواتير والالتزامات المتكررة
  '''
  CREATE TABLE bills (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    amount INTEGER NOT NULL,
    category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
    item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
    account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL,
    first_due_date TEXT NOT NULL,
    recurrence TEXT NOT NULL DEFAULT 'monthly'
      CHECK (recurrence IN ('once','weekly','monthly','quarterly','semiannual','yearly')),
    remind_days_before INTEGER NOT NULL DEFAULT 3,
    end_date TEXT,
    is_active INTEGER NOT NULL DEFAULT 1,
    note TEXT,
    created_at TEXT NOT NULL
  )''',

  // الحركات المالية: دخل، مصروف، تحويل بين حسابات، إيداع في هدف ادخار
  '''
  CREATE TABLE transactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    type TEXT NOT NULL CHECK (type IN ('income','expense','transfer','saving')),
    amount INTEGER NOT NULL CHECK (amount >= 0),
    date TEXT NOT NULL,
    account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL,
    to_account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL,
    category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
    item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
    bill_id INTEGER REFERENCES bills(id) ON DELETE SET NULL,
    savings_goal_id INTEGER REFERENCES savings_goals(id) ON DELETE SET NULL,
    note TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''',

  // التذكيرات: استحقاق واحد لكل فاتورة في كل دورة، مع حالته
  '''
  CREATE TABLE reminders (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    bill_id INTEGER NOT NULL REFERENCES bills(id) ON DELETE CASCADE,
    due_date TEXT NOT NULL,
    remind_date TEXT NOT NULL,
    amount INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid','skipped')),
    paid_date TEXT,
    transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,
    notified_at TEXT,
    UNIQUE (bill_id, due_date)
  )''',

  'CREATE INDEX idx_tx_date ON transactions(date)',
  'CREATE INDEX idx_tx_category ON transactions(category_id)',
  'CREATE INDEX idx_items_category ON items(category_id)',
  'CREATE INDEX idx_reminders_due ON reminders(status, due_date)',
];
