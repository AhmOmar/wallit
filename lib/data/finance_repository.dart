import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../core/look.dart';
import '../core/money.dart';
import '../core/period.dart';
import '../services/bank_sms_parser.dart';
import '../services/merchant_rules.dart';
import '../services/recurring_detector.dart';
import 'app_database.dart';
import 'models.dart';

/// كل عمليات القراءة والكتابة على قاعدة البيانات تمر من هنا،
/// فلا تتعامل الشاشات مع SQL مباشرة.
class FinanceRepository {
  FinanceRepository(this._appDb);
  final AppDatabase _appDb;
  AppDatabase get database => _appDb;
  Database get _db => _appDb.db;

  String _now() => DateTime.now().toIso8601String();

  // ───────────── الإعدادات ─────────────
  Future<AppSettings> getSettings() async {
    final rows = await _db.query('settings', where: 'id = 1');
    return AppSettings.fromMap(rows.first);
  }

  Future<void> updateSettings({
    String? currencyCode,
    String? language,
    int? monthStartDay,
    String? themeMode,
    int? defaultAccountId,
    bool? onboardingDone,
    bool? appLock,
    Look? look,
  }) async {
    final values = <String, Object?>{'updated_at': _now()};
    if (currencyCode != null) values['currency_code'] = currencyCode;
    if (language != null) values['language'] = language;
    if (monthStartDay != null) {
      if (monthStartDay < 1 || monthStartDay > 31) {
        throw ArgumentError('month_start_day must be 1..31');
      }
      values['month_start_day'] = monthStartDay;
    }
    if (themeMode != null) values['theme_mode'] = themeMode;
    if (defaultAccountId != null) values['default_account_id'] = defaultAccountId;
    if (onboardingDone != null) values['onboarding_done'] = onboardingDone ? 1 : 0;
    if (appLock != null) values['app_lock'] = appLock ? 1 : 0;
    if (look != null) values.addAll(look.toMap());
    await _db.update('settings', values, where: 'id = 1');
  }

  /// صورة الخلفية اللي المستخدم اختارها، أو null.
  Future<Uint8List?> getWallpaper() async {
    final rows = await _db.query('wallpaper', where: 'id = 1');
    return rows.isEmpty ? null : rows.first['bytes'] as Uint8List;
  }

  Future<void> setWallpaper(Uint8List bytes) =>
      _db.insert('wallpaper', {'id': 1, 'bytes': bytes}, conflictAlgorithm: ConflictAlgorithm.replace);

  // ───────────── الحسابات ─────────────
  Future<List<Account>> getAccounts() async {
    final rows = await _db.query('accounts', where: 'is_archived = 0', orderBy: 'sort_order, id');
    return rows.map(Account.fromMap).toList();
  }

  Future<int> addAccount(String name, String type,
          {int openingBalance = 0, String icon = 'cash', int color = 0xFF2E7D32, int? creditLimit, String? cardLast4}) =>
      _db.insert('accounts', {
        'name': name,
        'type': type,
        'opening_balance': openingBalance,
        'icon': icon,
        'color': color,
        'credit_limit': Account.isLiabilityType(type) ? creditLimit : null,
        'card_last4': _last4Column(cardLast4),
        'created_at': _now(),
      });

  /// رصيد الحساب = الرصيد الافتتاحي + الدخل − المصروف ± التحويلات − الادخار.
  Future<int> accountBalance(int accountId) async {
    final r = await _db.rawQuery('''
      SELECT
        (SELECT opening_balance FROM accounts WHERE id = ?1)
        + COALESCE((SELECT SUM(CASE
            WHEN type = 'income' AND account_id = ?1 THEN amount
            WHEN type IN ('expense','saving') AND account_id = ?1 THEN -amount
            WHEN type = 'transfer' AND account_id = ?1 THEN -amount
            WHEN type = 'transfer' AND to_account_id = ?1 THEN amount
            ELSE 0 END) FROM transactions), 0) AS balance
    ''', [accountId]);
    return (r.first['balance'] as int?) ?? 0;
  }

  Future<void> updateAccount(int id,
          {required String name,
          required String type,
          required int openingBalance,
          required String icon,
          required int color,
          int? creditLimit,
          String? cardLast4}) =>
      _db.update(
        'accounts',
        {
          'name': name,
          'type': type,
          'opening_balance': openingBalance,
          'icon': icon,
          'color': color,
          'credit_limit': Account.isLiabilityType(type) ? creditLimit : null,
          'card_last4': _last4Column(cardLast4),
        },
        where: 'id = ?',
        whereArgs: [id],
      );

  static String? _last4Column(String? raw) {
    final l = Account.parseLast4(raw);
    return l.isEmpty ? null : l.join(',');
  }

  /// الأرشفة بدل الحذف حتى تبقى الحركات القديمة سليمة.
  Future<void> archiveAccount(int id) => _db.transaction((txn) async {
        await txn.update('accounts', {'is_archived': 1}, where: 'id = ?', whereArgs: [id]);
        await txn.rawUpdate('UPDATE settings SET default_account_id = NULL WHERE default_account_id = ?', [id]);
      });

  /// أرصدة كل الحسابات النشطة في استعلام واحد.
  Future<Map<int, int>> accountBalances() async {
    final rows = await _db.rawQuery('''
      SELECT a.id,
        a.opening_balance + COALESCE((SELECT SUM(CASE
            WHEN t.type = 'income' AND t.account_id = a.id THEN t.amount
            WHEN t.type IN ('expense','saving') AND t.account_id = a.id THEN -t.amount
            WHEN t.type = 'transfer' AND t.to_account_id = a.id THEN t.amount
            WHEN t.type = 'transfer' AND t.account_id = a.id THEN -t.amount
            ELSE 0 END)
          FROM transactions t WHERE t.account_id = a.id OR t.to_account_id = a.id), 0) AS balance
      FROM accounts a WHERE a.is_archived = 0
    ''');
    return {for (final r in rows) r['id'] as int: (r['balance'] as int?) ?? 0};
  }

  /// كل حركات حساب: دخل ومصروف وادخار منه، وتحويلات منه وإليه. الأحدث أولاً.
  Future<List<TransactionRecord>> getAccountTransactions(int accountId) async {
    final rows = await _db.rawQuery('''
      $_txSelect
      WHERE t.account_id = ?1 OR t.to_account_id = ?1
      ORDER BY t.date DESC, t.id DESC
    ''', [accountId]);
    return rows.map(TransactionRecord.fromMap).toList();
  }

  static const _txSelect = '''
      SELECT t.*, c.name AS category_name, c.icon AS category_icon, c.color AS category_color, i.name AS item_name, i.icon AS item_icon, i.color AS item_color,
        a.name AS account_name, ta.name AS to_account_name
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      LEFT JOIN items i ON i.id = t.item_id
      LEFT JOIN accounts a ON a.id = t.account_id
      LEFT JOIN accounts ta ON ta.id = t.to_account_id
  ''';

  // ───────────── الفئات والعناصر ─────────────
  Future<List<Category>> getCategories({String? type}) async {
    final cats = await _db.query(
      'categories',
      where: type == null ? 'is_archived = 0' : 'is_archived = 0 AND type = ?',
      whereArgs: type == null ? null : [type],
      orderBy: 'type, sort_order, id',
    );
    final items = await _db.query('items', where: 'is_archived = 0', orderBy: 'sort_order, id');
    final byCat = <int, List<Item>>{};
    for (final i in items.map(Item.fromMap)) {
      byCat.putIfAbsent(i.categoryId, () => []).add(i);
    }
    return cats.map((c) => Category.fromMap(c, byCat[c['id']] ?? const [])).toList();
  }

  Future<int> addCategory(String name, String type, {String icon = 'other', int color = 0xFF757575}) async {
    final maxOrder = Sqflite.firstIntValue(
            await _db.rawQuery('SELECT MAX(sort_order) FROM categories WHERE type = ?', [type])) ??
        0;
    return _db.insert('categories', {
      'name': name,
      'type': type,
      'icon': icon,
      'color': color,
      'sort_order': maxOrder + 1,
      'created_at': _now(),
    });
  }

  Future<void> renameCategory(int id, String name) =>
      _db.update('categories', {'name': name}, where: 'id = ?', whereArgs: [id]);

  Future<void> updateCategory(int id, {required String name, required String icon, required int color}) =>
      _db.update('categories', {'name': name, 'icon': icon, 'color': color}, where: 'id = ?', whereArgs: [id]);

  /// [icon] و [color] = null يعني أن البند يرث شكل الفئة.
  Future<void> updateItem(int id, {required String name, String? icon, int? color}) =>
      _db.update('items', {'name': name, 'icon': icon, 'color': color}, where: 'id = ?', whereArgs: [id]);

  /// الأرشفة بدل الحذف حتى لا تضيع الحركات القديمة المرتبطة بالفئة.
  Future<void> archiveCategory(int id) =>
      _db.update('categories', {'is_archived': 1}, where: 'id = ?', whereArgs: [id]);

  Future<int> addItem(int categoryId, String name, {String? icon, int? color}) async {
    final maxOrder = Sqflite.firstIntValue(
            await _db.rawQuery('SELECT MAX(sort_order) FROM items WHERE category_id = ?', [categoryId])) ??
        0;
    return _db.insert('items', {
      'category_id': categoryId,
      'name': name,
      'icon': icon,
      'color': color,
      'sort_order': maxOrder + 1,
      'created_at': _now(),
    });
  }

  Future<void> archiveItem(int id) => _db.update('items', {'is_archived': 1}, where: 'id = ?', whereArgs: [id]);

  // ───────────── الحركات ─────────────
  Future<int> addTransaction({
    required TxType type,
    required int amount,
    required DateTime date,
    int? accountId,
    int? toAccountId,
    int? categoryId,
    int? itemId,
    int? billId,
    int? savingsGoalId,
    String? note,
    DatabaseExecutor? executor,
  }) {
    _validate(type, amount, accountId, toAccountId);
    final now = _now();
    return (executor ?? _db).insert('transactions', {
      'type': type.name,
      'amount': amount,
      'date': dateKey(date),
      'account_id': accountId,
      'to_account_id': toAccountId,
      'category_id': categoryId,
      'item_id': itemId,
      'bill_id': billId,
      'savings_goal_id': savingsGoalId,
      'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
      'created_at': now,
      'updated_at': now,
    });
  }

  void _validate(TxType type, int amount, int? accountId, int? toAccountId) {
    if (amount <= 0) throw ArgumentError('amount must be > 0');
    if (type == TxType.transfer) {
      // تحويل بدون حساب مصدر = سداد من مصدر خارجي (فلوس من برّه التطبيق): يقلل الدين
      // من غير ما يتحسب دخل أو مصروف.
      if (toAccountId == null) throw ArgumentError('transfer needs a destination account');
      if (accountId == toAccountId) throw ArgumentError('transfer accounts must differ');
    }
  }

  /// تعديل حركة موجودة. يحافظ على اتساق أهداف الادخار (يطرح المبلغ القديم ويضيف الجديد).
  Future<void> updateTransaction(
    int id, {
    required TxType type,
    required int amount,
    required DateTime date,
    int? accountId,
    int? toAccountId,
    int? categoryId,
    int? itemId,
    String? note,
  }) =>
      _db.transaction((txn) async {
        _validate(type, amount, accountId, toAccountId);
        final rows = await txn.query('transactions', where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) throw StateError('transaction $id not found');
        final old = TransactionRecord.fromMap(rows.first);
        final goalId = type == TxType.saving ? old.savingsGoalId : null;
        if (old.type == TxType.saving && old.savingsGoalId != null) {
          await txn.rawUpdate('UPDATE savings_goals SET saved_amount = MAX(0, saved_amount - ?) WHERE id = ?',
              [old.amount, old.savingsGoalId]);
        }
        if (goalId != null) {
          await txn.rawUpdate('UPDATE savings_goals SET saved_amount = saved_amount + ? WHERE id = ?', [amount, goalId]);
        }
        for (final g in {old.savingsGoalId, goalId}.whereType<int>()) {
          await txn.rawUpdate(
              'UPDATE savings_goals SET is_completed = CASE WHEN saved_amount >= target_amount THEN 1 ELSE 0 END WHERE id = ?',
              [g]);
        }
        final isTransfer = type == TxType.transfer;
        await txn.update(
          'transactions',
          {
            'type': type.name,
            'amount': amount,
            'date': dateKey(date),
            'account_id': accountId,
            'to_account_id': isTransfer ? toAccountId : null,
            'category_id': isTransfer || type == TxType.saving ? null : categoryId,
            'item_id': isTransfer || type == TxType.saving ? null : itemId,
            'savings_goal_id': goalId,
            'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
            'updated_at': _now(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      });

  Future<void> deleteTransaction(int id) => _db.transaction((txn) async {
        final rows = await txn.query('transactions', where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) return;
        final t = TransactionRecord.fromMap(rows.first);
        if (t.type == TxType.saving && t.savingsGoalId != null) {
          await txn.rawUpdate(
              'UPDATE savings_goals SET saved_amount = MAX(0, saved_amount - ?), is_completed = 0 WHERE id = ?',
              [t.amount, t.savingsGoalId]);
        }
        await txn.update('reminders', {'status': 'pending', 'paid_date': null, 'transaction_id': null},
            where: 'transaction_id = ?', whereArgs: [id]);
        await txn.delete('transactions', where: 'id = ?', whereArgs: [id]);
      });

  /// حذف حركة مع الاحتفاظ بكل اللي اتغير، عشان [restoreTransaction] يرجّعها. null لو الحركة مش موجودة.
  Future<DeletedTransaction?> deleteForUndo(int id) async {
    final rows = await _db.query('transactions', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final reminders = await _db.query('reminders', where: 'transaction_id = ?', whereArgs: [id]);
    final imports = await _db.query('sms_imports', columns: ['id'], where: 'transaction_id = ?', whereArgs: [id]);
    final goals = row['savings_goal_id'] == null
        ? const <Map<String, Object?>>[]
        : await _db.query('savings_goals', where: 'id = ?', whereArgs: [row['savings_goal_id']]);
    await deleteTransaction(id);
    return DeletedTransaction(row, reminders, [for (final i in imports) i['id'] as int], goals.firstOrNull);
  }

  Future<void> restoreTransaction(DeletedTransaction d) => _db.transaction((txn) async {
        await txn.insert('transactions', d.row);
        final id = d.row['id'];
        for (final r in d.reminders) {
          await txn.update(
              'reminders', {'status': r['status'], 'paid_date': r['paid_date'], 'transaction_id': id},
              where: 'id = ?', whereArgs: [r['id']]);
        }
        for (final i in d.importIds) {
          await txn.update('sms_imports', {'transaction_id': id}, where: 'id = ?', whereArgs: [i]);
        }
        if (d.goal != null) {
          await txn.update('savings_goals',
              {'saved_amount': d.goal!['saved_amount'], 'is_completed': d.goal!['is_completed']},
              where: 'id = ?', whereArgs: [d.goal!['id']]);
        }
      });

  Future<List<TransactionRecord>> getTransactions(FinancialPeriod period, {int? limit}) async {
    final rows = await _db.rawQuery('''
      $_txSelect
      WHERE t.date BETWEEN ? AND ?
      ORDER BY t.date DESC, t.id DESC
      ${limit != null ? 'LIMIT $limit' : ''}
    ''', [dateKey(period.start), dateKey(period.end)]);
    return rows.map(TransactionRecord.fromMap).toList();
  }

  Future<PeriodSummary> getSummary(FinancialPeriod period) async {
    final args = [dateKey(period.start), dateKey(period.end)];
    final totals = await _db.rawQuery('''
      SELECT type, SUM(amount) AS total FROM transactions
      WHERE date BETWEEN ? AND ? GROUP BY type
    ''', args);
    int total(String t) => (totals.firstWhere((r) => r['type'] == t, orElse: () => {'total': 0})['total'] as int?) ?? 0;

    Future<List<CategoryTotal>> byCategory(String type) async {
      final rows = await _db.rawQuery('''
        SELECT c.id, c.name, c.icon, c.color, SUM(t.amount) AS total, COUNT(*) AS n
        FROM transactions t JOIN categories c ON c.id = t.category_id
        WHERE t.type = ? AND t.date BETWEEN ? AND ?
        GROUP BY c.id ORDER BY total DESC
      ''', [type, ...args]);
      return rows
          .map((r) => CategoryTotal(r['id'] as int, r['name'] as String, r['icon'] as String, r['color'] as int, r['total'] as int,
              count: r['n'] as int))
          .toList();
    }

    return PeriodSummary(
      period,
      total('income'),
      total('expense'),
      total('saving'),
      await byCategory('expense'),
      await byCategory('income'),
    );
  }

  /// بحث في الحركات: النص يطابق الملاحظة أو اسم الفئة أو البند أو الحساب.
  Future<List<TransactionRecord>> searchTransactions(TxFilter f, {int limit = 500}) async {
    final where = <String>[];
    final args = <Object?>[];
    final q = f.query.trim();
    if (q.isNotEmpty) {
      where.add('(t.note LIKE ? OR c.name LIKE ? OR i.name LIKE ? OR a.name LIKE ? OR ta.name LIKE ?)');
      args.addAll(List.filled(5, '%$q%'));
    }
    if (f.type != null) {
      where.add('t.type = ?');
      args.add(f.type!.name);
    }
    if (f.accountId != null) {
      where.add('(t.account_id = ? OR t.to_account_id = ?)');
      args.addAll([f.accountId, f.accountId]);
    }
    if (f.categoryId != null) {
      where.add('t.category_id = ?');
      args.add(f.categoryId);
    }
    if (f.from != null) {
      where.add('t.date >= ?');
      args.add(dateKey(f.from!));
    }
    if (f.to != null) {
      where.add('t.date <= ?');
      args.add(dateKey(f.to!));
    }
    final rows = await _db.rawQuery('''
      $_txSelect
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY t.date DESC, t.id DESC
      LIMIT $limit
    ''', args);
    return rows.map(TransactionRecord.fromMap).toList();
  }

  /// الحركات السابقة مجمّعة (نفس الوصف والفئة والبند والحساب) للإكمال التلقائي في إضافة حركة.
  /// من آخر [scan] حركة، والأحدث بيحدد المبلغ المقترح.
  Future<List<TxTemplate>> transactionTemplates({int scan = 1500}) async {
    final rows = await _db.rawQuery('''
      $_txSelect
      WHERE t.type IN ('income','expense','transfer')
        AND NOT (t.type = 'transfer' AND t.to_account_id IS NULL)
      ORDER BY t.date DESC, t.id DESC
      LIMIT $scan
    ''');
    final groups = <String, List<TransactionRecord>>{};
    for (final t in rows.map(TransactionRecord.fromMap)) {
      final label = t.note ?? t.itemName ?? t.categoryName;
      if (label == null || label.trim().isEmpty) continue;
      final key = [t.type.name, TxTemplate.fold(label), t.categoryId, t.itemId, t.accountId, t.toAccountId].join('|');
      groups.putIfAbsent(key, () => []).add(t);
    }
    return [
      for (final list in groups.values)
        TxTemplate(
          label: (list.first.note ?? list.first.itemName ?? list.first.categoryName)!.trim(),
          type: list.first.type,
          amount: list.first.amount,
          count: list.length,
          lastDate: list.first.date,
          note: list.first.note,
          categoryId: list.first.categoryId,
          itemId: list.first.itemId,
          accountId: list.first.accountId,
          toAccountId: list.first.toAccountId,
          detail: [
            if (list.first.type == TxType.transfer)
              '${list.first.accountName ?? 'مصدر خارجي'} ← ${list.first.toAccountName ?? '؟'}'
            else ...[
              if (list.first.note != null) list.first.itemName ?? list.first.categoryName,
              list.first.accountName,
            ],
          ].whereType<String>().join(' • '),
        ),
    ];
  }

  /// إجمالي الدخل والمصروف لعدة فترات (للتقارير)، لكل الحسابات أو لحساب واحد [accountId].
  Future<List<MonthTotals>> monthlyTotals(List<FinancialPeriod> periods, {int? accountId}) async {
    final out = <MonthTotals>[];
    for (final p in periods) {
      final r = await _db.rawQuery('''
        SELECT
          COALESCE(SUM(CASE WHEN type = 'income' THEN amount END), 0) AS inc,
          COALESCE(SUM(CASE WHEN type = 'expense' THEN amount END), 0) AS exp
        FROM transactions WHERE date BETWEEN ? AND ?
        ${accountId != null ? 'AND account_id = ?' : ''}
      ''', [dateKey(p.start), dateKey(p.end), ?accountId]);
      out.add(MonthTotals(p, r.first['inc'] as int, r.first['exp'] as int));
    }
    return out;
  }

  /// إجمالي كل فئة من نوع [type] ('expense' أو 'income') في الفترة، الأكبر الأول.
  /// لحساب واحد لو اتحدد [accountId]، وإلا لكل الحسابات. التحويلات بين الحسابات مش داخلة.
  Future<List<CategoryTotal>> categoryTotals(FinancialPeriod period, String type, {int? accountId}) async {
    final rows = await _db.rawQuery('''
      SELECT COALESCE(c.id, 0) AS id, COALESCE(c.name, '') AS name, COALESCE(c.icon, 'other') AS icon,
        COALESCE(c.color, 4285887861) AS color, SUM(t.amount) AS total
      FROM transactions t LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.type = ? AND t.date BETWEEN ? AND ?
      ${accountId != null ? 'AND t.account_id = ?' : ''}
      GROUP BY c.id ORDER BY total DESC
    ''', [type, dateKey(period.start), dateKey(period.end), ?accountId]);
    return rows
        .map((r) => CategoryTotal(r['id'] as int, r['name'] as String, r['icon'] as String, r['color'] as int, r['total'] as int))
        .toList();
  }

  /// ملف CSV يفتح في Excel مباشرة (UTF-8 مع BOM) لكل الحركات في الفترة.
  Future<String> exportCsv({DateTime? from, DateTime? to}) async {
    final rows = await searchTransactions(TxFilter(from: from, to: to), limit: 1000000);
    String cell(Object? v) {
      final s = (v ?? '').toString();
      return (s.contains(',') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    const typeNames = {
      TxType.income: 'دخل',
      TxType.expense: 'مصروف',
      TxType.transfer: 'تحويل',
      TxType.saving: 'ادخار',
    };
    final b = StringBuffer('﻿');
    b.writeln(['التاريخ', 'النوع', 'المبلغ', 'الحساب', 'إلى حساب', 'الفئة', 'البند', 'ملاحظة'].join(','));
    for (final t in rows.reversed) {
      final amount = Money.fromMinor(t.amount).toString();
      b.writeln([
        dateKey(t.date),
        typeNames[t.type],
        t.type == TxType.income || t.type == TxType.transfer ? amount : '-$amount',
        t.type == TxType.transfer && t.accountId == null ? 'مصدر خارجي' : t.accountName,
        t.isAssetPurchase ? 'ذهب أو فضة' : t.toAccountName,
        t.categoryName,
        t.itemName,
        t.note,
      ].map(cell).join(','));
    }
    return b.toString();
  }

  // ───────────── الميزانيات ─────────────
  /// يحفظ ميزانية لفئة كلها ([itemIds] فاضية) أو لبند واحد أو أكثر منها مجتمعين.
  /// [budgetId] لتعديل ميزانية موجودة. لو مفيش، وفيه ميزانية لنفس الفئة بنفس البنود بالظبط، بتتعدل هي بدل التكرار.
  /// يرجع معرّف الميزانية.
  Future<int> setBudget(int categoryId, int amount, {List<int> itemIds = const [], int? budgetId}) async {
    if (amount <= 0) throw ArgumentError('budget must be > 0');
    final items = itemIds.toSet();
    return _db.transaction((tx) async {
      var id = budgetId;
      if (id == null) {
        for (final b in await tx.query('budgets', columns: ['id'], where: 'category_id = ?', whereArgs: [categoryId])) {
          final bid = b['id'] as int;
          final rows = await tx.query('budget_items', columns: ['item_id'], where: 'budget_id = ?', whereArgs: [bid]);
          final existing = rows.map((r) => r['item_id'] as int).toSet();
          if (existing.length == items.length && existing.containsAll(items)) {
            id = bid;
            break;
          }
        }
      }
      if (id == null) {
        id = await tx.insert('budgets', {'category_id': categoryId, 'amount': amount, 'created_at': _now()});
      } else {
        await tx.update('budgets', {'category_id': categoryId, 'amount': amount}, where: 'id = ?', whereArgs: [id]);
        await tx.delete('budget_items', where: 'budget_id = ?', whereArgs: [id]);
      }
      for (final item in items) {
        await tx.insert('budget_items', {'budget_id': id, 'item_id': item});
      }
      return id;
    });
  }

  /// ميزانيات مقترحة: فئات مصروف من غير ميزانية، المستخدم صرف عليها في شهرين على الأقل من آخر 3 شهور
  /// قبل [current]. المبلغ متوسط الشهور اللي فيها بيانات، متقرّب لأعلى 50.
  Future<List<BudgetSuggestion>> budgetSuggestions(FinancialPeriod current, int startDay, {int limit = 3}) async {
    final totals = <int, List<int>>{};
    var months = 0;
    var p = current;
    for (var i = 0; i < 3; i++) {
      p = p.previous(startDay);
      final list = await categoryTotals(p, 'expense');
      if (list.isEmpty) continue;
      months++;
      for (final c in list) {
        (totals[c.categoryId] ??= []).add(c.total);
      }
    }
    if (months < 2) return const [];
    final skip = {
      for (final r in await _db.query('budgets', columns: ['category_id'])) 'budget:${r['category_id']}',
      for (final r in await _db.query('dismissed_suggestions', columns: ['key'])) r['key'],
    };
    const step = 50 * Money.scale;
    final out = [
      for (final c in await getCategories(type: 'expense'))
        if (!skip.contains('budget:${c.id}') && (totals[c.id]?.length ?? 0) >= 2)
          BudgetSuggestion(c, (totals[c.id]!.fold(0, (a, b) => a + b) / months / step).ceil() * step),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    return out.take(limit).toList();
  }

  Future<void> removeBudget(int budgetId) => _db.delete('budgets', where: 'id = ?', whereArgs: [budgetId]);

  /// حالة كل ميزانية في الفترة: الحد والمصروف الفعلي. الأعلى استهلاكاً أولاً.
  /// ميزانية البنود بتحسب مصروف البنود دي بس، وميزانية الفئة بتحسب الفئة كلها.
  Future<List<BudgetStatus>> getBudgets(FinancialPeriod period) async {
    final rows = await _db.rawQuery('''
      SELECT b.id, b.category_id, b.amount, c.name, c.icon, c.color,
        COALESCE((SELECT SUM(t.amount) FROM transactions t
          WHERE t.category_id = b.category_id AND t.type = 'expense' AND t.date BETWEEN ? AND ?
            AND (NOT EXISTS (SELECT 1 FROM budget_items bi WHERE bi.budget_id = b.id)
              OR t.item_id IN (SELECT bi.item_id FROM budget_items bi WHERE bi.budget_id = b.id))), 0) AS spent
      FROM budgets b JOIN categories c ON c.id = b.category_id
      WHERE c.is_archived = 0
    ''', [dateKey(period.start), dateKey(period.end)]);
    final itemRows = await _db.rawQuery('''
      SELECT bi.budget_id, i.id, i.name FROM budget_items bi JOIN items i ON i.id = bi.item_id
      ORDER BY i.sort_order, i.id
    ''');
    final ids = <int, List<int>>{}, names = <int, List<String>>{};
    for (final r in itemRows) {
      final bid = r['budget_id'] as int;
      (ids[bid] ??= []).add(r['id'] as int);
      (names[bid] ??= []).add(r['name'] as String);
    }
    final list = rows.map((r) {
      final id = r['id'] as int;
      return BudgetStatus(r['category_id'] as int, r['name'] as String, r['icon'] as String, r['color'] as int,
          r['amount'] as int, r['spent'] as int,
          id: id, itemIds: ids[id] ?? const [], itemNames: names[id] ?? const []);
    }).toList();
    list.sort((a, b) => b.ratio.compareTo(a.ratio));
    return list;
  }

  // ───────────── الفواتير والتذكيرات ─────────────
  Future<int> addBill({
    required String name,
    required int amount,
    required DateTime firstDueDate,
    String recurrence = 'monthly',
    int remindDaysBefore = 3,
    int? categoryId,
    int? itemId,
    int? accountId,
    DateTime? endDate,
    String? note,
  }) async {
    final id = await _db.insert('bills', {
      'name': name,
      'amount': amount,
      'category_id': categoryId,
      'item_id': itemId,
      'account_id': accountId,
      'first_due_date': dateKey(firstDueDate),
      'recurrence': recurrence,
      'remind_days_before': remindDaysBefore,
      'end_date': endDate == null ? null : dateKey(endDate),
      'note': note,
      'created_at': _now(),
    });
    await generateReminders();
    return id;
  }

  Future<List<Bill>> getBills() async {
    final rows = await _db.query('bills', where: 'is_active = 1', orderBy: 'name');
    return rows.map(Bill.fromMap).toList();
  }

  /// إيقاف فاتورة أو خطة أقساط (مثلاً اتسددت بدري): تختفي كل مواعيدها اللي متدفعتش
  /// (المتأخرة والجاية)، والمدفوع يفضل في السجل.
  Future<void> deactivateBill(int id) => _db.transaction((txn) async {
        await txn.update('bills', {'is_active': 0}, where: 'id = ?', whereArgs: [id]);
        await txn.delete('reminders', where: "bill_id = ? AND status = 'pending'", whereArgs: [id]);
      });

  /// يُنشئ سجلات التذكير لكل فاتورة نشطة حتى [horizonDays] يوماً قادمة.
  /// يُستدعى عند فتح التطبيق وبعد إضافة فاتورة. آمن للتكرار (UNIQUE bill_id, due_date).
  Future<void> generateReminders({DateTime? today, int horizonDays = 60}) async {
    final now = today ?? DateTime.now();
    final horizon = DateTime(now.year, now.month, now.day + horizonDays);
    final bills = await getBills();
    final batch = _db.batch();
    for (final b in bills) {
      for (var n = 0; n < 1000; n++) {
        final due = b.occurrence(n);
        if (due == null || due.isAfter(horizon)) break;
        if (b.endDate != null && due.isAfter(b.endDate!)) break;
        batch.insert(
          'reminders',
          {
            'bill_id': b.id,
            'due_date': dateKey(due),
            'remind_date': dateKey(due.subtract(Duration(days: b.remindDaysBefore))),
            'amount': b.amount,
            'status': 'pending',
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
    await batch.commit(noResult: true);
  }

  /// التذكيرات غير المدفوعة: المتأخرة + المستحقة حتى [days] يوماً قادمة.
  Future<List<Reminder>> getOpenReminders({DateTime? today, int days = 30}) async {
    final now = today ?? DateTime.now();
    final until = DateTime(now.year, now.month, now.day + days);
    final rows = await _db.rawQuery('''
      SELECT r.*, b.name AS bill_name, b.recurrence AS bill_recurrence, b.debt_account_id, b.account_id AS bill_account_id FROM reminders r JOIN bills b ON b.id = r.bill_id
      WHERE r.status = 'pending' AND r.due_date <= ?
      ORDER BY r.due_date
    ''', [dateKey(until)]);
    return rows.map(Reminder.fromMap).toList();
  }

  Future<List<Reminder>> getOverdueReminders({DateTime? today}) async {
    final now = today ?? DateTime.now();
    final rows = await _db.rawQuery('''
      SELECT r.*, b.name AS bill_name, b.recurrence AS bill_recurrence, b.debt_account_id, b.account_id AS bill_account_id FROM reminders r JOIN bills b ON b.id = r.bill_id
      WHERE r.status = 'pending' AND r.due_date < ?
      ORDER BY r.due_date
    ''', [dateKey(now)]);
    return rows.map(Reminder.fromMap).toList();
  }

  /// تسجيل دفع فاتورة: ينشئ حركة مصروف ويربطها بالتذكير.
  /// لو الفاتورة قسط على حساب دين: ينشئ تحويل من [accountId] لحساب الدين بدل المصروف
  /// (المصروف اتسجل مرة واحدة وقت الشراء). [external] = السداد من مصدر خارج التطبيق.
  Future<void> markReminderPaid(int reminderId, {DateTime? paidOn, int? amount, int? accountId, bool external = false}) =>
      _db.transaction((txn) async {
        final r = (await txn.query('reminders', where: 'id = ?', whereArgs: [reminderId])).first;
        final bill = Bill.fromMap((await txn.query('bills', where: 'id = ?', whereArgs: [r['bill_id']])).first);
        final date = paidOn ?? DateTime.now();
        final txId = bill.isInstallment
            ? await addTransaction(
                type: TxType.transfer,
                amount: amount ?? r['amount'] as int,
                date: date,
                accountId: external ? null : (accountId ?? bill.accountId),
                toAccountId: bill.debtAccountId,
                billId: bill.id,
                note: 'قسط ${bill.name}',
                executor: txn,
              )
            : await addTransaction(
          type: TxType.expense,
          amount: amount ?? r['amount'] as int,
          date: date,
          accountId: accountId ?? bill.accountId,
          categoryId: bill.categoryId,
          itemId: bill.itemId,
          billId: bill.id,
          note: bill.name,
          executor: txn,
        );
        await txn.update('reminders', {'status': 'paid', 'paid_date': dateKey(date), 'transaction_id': txId},
            where: 'id = ?', whereArgs: [reminderId]);
      });

  /// إلغاء موعد واحد من فاتورة متكررة. الصف بيفضل موجود عشان [generateReminders] ميعملوش تاني.
  Future<void> skipReminder(int reminderId) => _db.update('reminders', {'status': 'skipped'},
      where: "id = ? AND status = 'pending'", whereArgs: [reminderId]);

  /// تراجع عن [skipReminder].
  Future<void> unskipReminder(int reminderId) => _db.update('reminders', {'status': 'pending'},
      where: "id = ? AND status = 'skipped'", whereArgs: [reminderId]);

  // ───────────── الأقساط على حسابات الدين ─────────────

  /// شراء بالتقسيط على حساب دين: يسجّل المشتريات مصروفاً واحداً على الحساب (يزيد الدين)،
  /// وينشئ خطة من [months] قسطاً شهرياً تظهر في الفواتير. سداد كل قسط تحويل للحساب.
  /// [recordPurchase] = false لخطة قديمة مسجّلة قبل كده ضمن رصيد الحساب.
  /// القسمة على الشهور بتحط الباقي على القسط الأخير عشان المجموع يطابق بالظبط.
  Future<int> addInstallmentPlan({
    required int debtAccountId,
    required String name,
    required int totalAmount,
    required int months,
    required DateTime firstDueDate,
    DateTime? purchaseDate,
    bool recordPurchase = true,
    int? categoryId,
    int? itemId,
    int? payFromAccountId,
    int remindDaysBefore = 3,
  }) async {
    if (totalAmount <= 0) throw ArgumentError('amount must be > 0');
    if (months < 1 || months > 120) throw ArgumentError('months must be 1..120');
    final per = totalAmount ~/ months;
    final draft = Bill(
      id: 0,
      name: name,
      amount: per,
      firstDueDate: firstDueDate,
      recurrence: 'monthly',
      remindDaysBefore: remindDaysBefore,
      isActive: true,
    );
    final dues = [for (var n = 0; n < months; n++) draft.occurrence(n)!];
    final id = await _db.transaction((txn) async {
      if (recordPurchase) {
        await addTransaction(
          type: TxType.expense,
          amount: totalAmount,
          date: purchaseDate ?? DateTime.now(),
          accountId: debtAccountId,
          categoryId: categoryId,
          itemId: itemId,
          note: name,
          executor: txn,
        );
      }
      final billId = await txn.insert('bills', {
        'name': name,
        'amount': per,
        'category_id': categoryId,
        'item_id': itemId,
        'account_id': payFromAccountId,
        'debt_account_id': debtAccountId,
        'first_due_date': dateKey(firstDueDate),
        'recurrence': 'monthly',
        'remind_days_before': remindDaysBefore,
        'end_date': dateKey(dues.last),
        'created_at': _now(),
      });
      for (var n = 0; n < months; n++) {
        await txn.insert('reminders', {
          'bill_id': billId,
          'due_date': dateKey(dues[n]),
          'remind_date': dateKey(dues[n].subtract(Duration(days: remindDaysBefore))),
          'amount': n == months - 1 ? totalAmount - per * (months - 1) : per,
          'status': 'pending',
        });
      }
      return billId;
    });
    return id;
  }

  /// خطط الأقساط النشطة على حساب، الأقرب استحقاقاً أولاً (المنتهية في الآخر).
  Future<List<InstallmentPlan>> getInstallmentPlans(int debtAccountId) async {
    final rows = await _db.rawQuery('''
      SELECT b.*,
        COUNT(r.id) AS n,
        SUM(CASE WHEN r.status = 'paid' THEN 1 ELSE 0 END) AS paid_n,
        COALESCE(SUM(r.amount), 0) AS total,
        COALESCE(SUM(CASE WHEN r.status = 'paid' THEN r.amount ELSE 0 END), 0) AS paid_amount,
        MIN(CASE WHEN r.status = 'pending' THEN r.due_date END) AS next_due,
        (SELECT r2.amount FROM reminders r2 WHERE r2.bill_id = b.id AND r2.status = 'pending'
          ORDER BY r2.due_date LIMIT 1) AS next_amount
      FROM bills b JOIN reminders r ON r.bill_id = b.id
      WHERE b.debt_account_id = ? AND b.is_active = 1
      GROUP BY b.id
      ORDER BY next_due IS NULL, next_due
    ''', [debtAccountId]);
    return [
      for (final m in rows)
        InstallmentPlan(
          Bill.fromMap(m),
          m['n'] as int,
          (m['paid_n'] as int?) ?? 0,
          m['total'] as int,
          m['paid_amount'] as int,
          m['next_due'] == null ? null : parseDateKey(m['next_due'] as String),
          m['next_amount'] as int?,
        ),
    ];
  }

  // ───────────── رسايل البنوك ─────────────

  /// يقرا الرسايل ويحفظ العمليات الجديدة مستنية التأكيد. الرسالة اللي اتقرت قبل كده (حتى لو اتجاهلت)
  /// مبتترجعش. يرجّع عدد العمليات الجديدة.
  Future<int> importSms(List<RawSms> messages) async {
    final accounts = await getAccounts();
    int? match(String? last4) =>
        last4 == null ? null : accounts.where((a) => a.cardLast4.contains(last4)).firstOrNull?.id;
    var added = 0;
    await _db.transaction((txn) async {
      for (final m in messages) {
        final p = BankSmsParser.parse(m.sender, m.body);
        if (p == null || p.currency != 'EGP') continue;
        // نفس العملية ممكن توصل رسالة SMS وإشعار من تطبيق البنك: نفس المبلغ والاتجاه في خلال 10 دقايق من مرسل تاني.
        final twin = await txn.rawQuery('''
          SELECT id FROM sms_imports WHERE amount = ? AND direction = ? AND sender != ?
            AND ABS(strftime('%s', received_at) - strftime('%s', ?)) <= 600 LIMIT 1
        ''', [p.amount, p.direction.name, m.sender, m.date.toIso8601String()]);
        if (twin.isNotEmpty) continue;
        final fingerprint = '${m.sender}|${m.date.millisecondsSinceEpoch}|${m.body.length}';
        final seen = await txn.query('sms_imports', columns: ['id'], where: 'fingerprint = ?', whereArgs: [fingerprint]);
        if (seen.isNotEmpty) continue;
        await txn.insert(
          'sms_imports',
          {
            'fingerprint': fingerprint,
            'sender': m.sender,
            'body': m.body,
            'received_at': m.date.toIso8601String(),
            'amount': p.amount,
            'direction': p.direction.name,
            'last4': p.last4,
            'merchant': p.merchant,
            'bank': p.bank,
            'account_id': match(p.last4),
            'created_at': _now(),
          },
        );
        added++;
      }
    });
    return added;
  }

  /// تاريخ أحدث رسالة اتقرت (القراءة الجاية تبدأ من قبله بيوم احتياطاً).
  Future<DateTime?> lastImportedSmsAt() async {
    final v = (await _db.rawQuery('SELECT MAX(received_at) AS m FROM sms_imports')).first['m'] as String?;
    return v == null ? null : DateTime.parse(v).subtract(const Duration(days: 1));
  }

  Future<List<SmsImport>> getPendingImports() async {
    final rows = await _db.query('sms_imports', where: "status = 'pending'", orderBy: 'received_at DESC');
    return rows.map(SmsImport.fromMap).toList();
  }

  Future<int> pendingImportCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery("SELECT COUNT(*) FROM sms_imports WHERE status = 'pending'")) ?? 0;

  /// الفئة والبند من آخر عملية متأكدة لنفس المحل.
  Future<ImportSuggestion?> suggestionFor(String? merchant) async {
    if (merchant == null || merchant.trim().isEmpty) return null;
    final rows = await _db.rawQuery('''
      SELECT t.category_id, t.item_id FROM sms_imports s JOIN transactions t ON t.id = s.transaction_id
      WHERE s.status = 'added' AND s.merchant = ? COLLATE NOCASE AND t.category_id IS NOT NULL
      ORDER BY s.received_at DESC LIMIT 1
    ''', [merchant.trim()]);
    if (rows.isNotEmpty) return ImportSuggestion(rows.first['category_id'] as int?, rows.first['item_id'] as int?);
    // أول مرة نشوف المحل: نجرب المحلات المعروفة.
    final known = MerchantRules.match(merchant);
    if (known == null) return null;
    final cat = (await getCategories(type: 'expense')).where((c) => c.name == known.$1).firstOrNull;
    if (cat == null) return null;
    return ImportSuggestion(cat.id, cat.items.where((i) => i.name == known.$2).firstOrNull?.id);
  }

  /// تسجيل العملية. [rememberLast4]: يربط آخر 4 أرقام بالحساب المختار عشان الرسايل الجاية
  /// تتطابق لوحدها، ويحدّث باقي الرسايل المستنية بنفس الأرقام.
  Future<int> confirmImport(
    int importId, {
    required TxType type,
    required int amount,
    required DateTime date,
    int? accountId,
    int? toAccountId,
    int? categoryId,
    int? itemId,
    String? note,
    bool rememberLast4 = true,
  }) =>
      _db.transaction((txn) async {
        final row = (await txn.query('sms_imports', where: 'id = ?', whereArgs: [importId])).first;
        final imp = SmsImport.fromMap(row);
        final txId = await addTransaction(
          type: type,
          amount: amount,
          date: date,
          accountId: accountId,
          toAccountId: toAccountId,
          categoryId: categoryId,
          itemId: itemId,
          note: note,
          executor: txn,
        );
        await txn.update('sms_imports', {'status': 'added', 'transaction_id': txId, 'account_id': accountId ?? toAccountId},
            where: 'id = ?', whereArgs: [importId]);
        final linked = type == TxType.transfer ? toAccountId : accountId;
        if (rememberLast4 && imp.last4 != null && linked != null) {
          final acc = await txn.query('accounts', columns: ['card_last4'], where: 'id = ?', whereArgs: [linked]);
          final list = Account.parseLast4(acc.first['card_last4'] as String?);
          if (!list.contains(imp.last4)) {
            await txn.update('accounts', {'card_last4': [...list, imp.last4].join(',')},
                where: 'id = ?', whereArgs: [linked]);
          }
          await txn.update('sms_imports', {'account_id': linked},
              where: "status = 'pending' AND last4 = ? AND account_id IS NULL", whereArgs: [imp.last4]);
        }
        return txId;
      });

  Future<void> ignoreImport(int importId) =>
      _db.update('sms_imports', {'status': 'ignored'}, where: 'id = ?', whereArgs: [importId]);

  // ───────────── المصاريف المتكررة ─────────────

  /// مصاريف بتتكرر كل شهر من آخر 6 شهور ومش متسجلة فواتير.
  Future<List<RecurringSuggestion>> recurringSuggestions({DateTime? today}) async {
    final now = today ?? DateTime.now();
    final expenses = await searchTransactions(
      TxFilter(type: TxType.expense, from: DateTime(now.year, now.month - 6, 1), to: now),
      limit: 5000,
    );
    final dismissed = (await _db.query('dismissed_suggestions')).map((r) => r['key'] as String).toSet();
    return detectRecurring(expenses, today: now, bills: await getBills(), dismissed: dismissed);
  }

  Future<void> dismissSuggestion(String key) => _db.insert(
        'dismissed_suggestions',
        {'key': key, 'created_at': _now()},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

  /// يحوّل الاقتراح لفاتورة شهرية بنفس الاسم والمبلغ والفئة والحساب.
  Future<int> billFromSuggestion(RecurringSuggestion r) => addBill(
        name: r.name,
        amount: r.amount,
        firstDueDate: r.nextDue,
        categoryId: r.categoryId,
        itemId: r.itemId,
        accountId: r.accountId,
      );

  // ───────────── المدخرات ─────────────
  Future<List<SavingsGoal>> getSavingsGoals() async {
    final rows = await _db.query('savings_goals', orderBy: 'is_completed, id');
    return rows.map(SavingsGoal.fromMap).toList();
  }

  Future<int> addSavingsGoal(String name, int target, {DateTime? targetDate}) => _db.insert('savings_goals', {
        'name': name,
        'target_amount': target,
        'target_date': targetDate == null ? null : dateKey(targetDate),
        'created_at': _now(),
      });

  /// إيداع في هدف ادخار: يُسجَّل كحركة "ادخار" تخصم من الحساب وتزيد الهدف.
  Future<void> contributeToGoal(int goalId, int amount, {int? accountId, DateTime? date}) =>
      _db.transaction((txn) async {
        await addTransaction(
          type: TxType.saving,
          amount: amount,
          date: date ?? DateTime.now(),
          accountId: accountId,
          savingsGoalId: goalId,
          executor: txn,
        );
        await txn.rawUpdate('''
          UPDATE savings_goals SET saved_amount = saved_amount + ?,
            is_completed = CASE WHEN saved_amount + ? >= target_amount THEN 1 ELSE 0 END
          WHERE id = ?''', [amount, amount, goalId]);
      });

  // ───────────── الأصول ─────────────
  Future<List<Asset>> getAssets() async {
    final rows = await _db.rawQuery('''
      SELECT s.*, t.account_id AS paid_account_id, a.name AS paid_account_name, t.date AS paid_on
      FROM assets s
      LEFT JOIN transactions t ON t.asset_id = s.id
      LEFT JOIN accounts a ON a.id = t.account_id
      ORDER BY s.current_value DESC
    ''');
    return rows.map(Asset.fromMap).toList();
  }

  Future<int> addAsset(String name, String type, int currentValue, {int? purchaseValue, String? note}) {
    final now = _now();
    return _db.insert('assets', {
      'name': name,
      'type': type,
      'current_value': currentValue,
      'purchase_value': purchaseValue,
      'note': note,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateAssetValue(int id, int value) =>
      _db.update('assets', {'current_value': value, 'updated_at': _now()}, where: 'id = ?', whereArgs: [id]);

  /// إضافة ذهب أو فضة، أو تعديله لو [id] موجود. لو الوزن متسجل وسعر العيار معروف بعملة [currency]،
  /// القيمة بتتحسب من السعر بدل [currentValue].
  /// لو [paidAccountId] متحدد، [purchaseValue] بيتخصم منه بتاريخ [paidOn] كتحويل مش مصروف. ولو null أي خصم قديم بيتلغي.
  Future<void> saveMetalAsset({
    int? id,
    required String name,
    required String type,
    required String currency,
    int? weight,
    int? purity,
    int? purchaseValue,
    int currentValue = 0,
    String? dealer,
    int extraPerGram = 0,
    int? coinWeight,
    int? paidAccountId,
    DateTime? paidOn,
  }) async {
    if (paidAccountId != null && (purchaseValue ?? 0) <= 0) throw ArgumentError('a paid asset needs a purchase price');
    final values = <String, Object?>{
      'name': name,
      'type': type,
      'weight': weight,
      'purity': weight == null ? null : purity,
      'dealer': dealer,
      'extra_per_gram': weight == null ? 0 : extraPerGram,
      'coin_weight': coinWeight,
      'purchase_value': purchaseValue,
      'current_value': currentValue,
      'updated_at': _now(),
    };
    await _db.transaction((txn) async {
      final int assetId;
      if (id == null) {
        assetId = await txn.insert('assets', {...values, 'created_at': _now()});
      } else {
        assetId = id;
        await txn.update('assets', values, where: 'id = ?', whereArgs: [id]);
      }
      if (paidAccountId == null) {
        await txn.delete('transactions', where: 'asset_id = ?', whereArgs: [assetId]);
      } else {
        final payment = {
          'type': TxType.transfer.name,
          'amount': purchaseValue,
          'date': dateKey(paidOn ?? DateTime.now()),
          'account_id': paidAccountId,
          'note': name,
          'updated_at': _now(),
        };
        final changed = await txn.update('transactions', payment, where: 'asset_id = ?', whereArgs: [assetId]);
        if (changed == 0) await txn.insert('transactions', {...payment, 'asset_id': assetId, 'created_at': _now()});
      }
      await _applyMetalPrices(txn, currency);
    });
  }

  Future<Map<MetalKey, MetalPrice>> getMetalPrices(String currency) async {
    final rows = await _db.query('metal_prices', where: 'currency = ?', whereArgs: [currency]);
    return {
      for (final r in rows)
        (metal: r['metal'] as String, purity: r['purity'] as int): MetalPrice(
          auto: r['price'] as int?,
          asOf: r['as_of'] == null ? null : DateTime.parse(r['as_of'] as String),
          manual: r['manual_price'] as int?,
        ),
    };
  }

  /// يحفظ أسعار النت ويعيد حساب قيمة السبايك. سعر أقدم من المحفوظ بيتساب.
  Future<void> saveMetalQuotes(String currency, List<MetalQuote> quotes) => _db.transaction((txn) async {
        for (final q in quotes) {
          final asOf = q.asOf.toUtc().toIso8601String();
          final old = await _metalRow(txn, q.key, currency);
          final oldAsOf = old?['as_of'] as String?;
          if (oldAsOf != null && DateTime.parse(oldAsOf).isAfter(q.asOf)) continue;
          await _putMetalRow(txn, q.key, currency, {'price': q.price, 'as_of': asOf}, exists: old != null);
        }
        await _applyMetalPrices(txn, currency);
      });

  /// سعر جرام كتبه المستخدم. null يرجّع العيار لسعر النت.
  Future<void> setManualMetalPrice(String currency, MetalKey key, int? price) => _db.transaction((txn) async {
        final old = await _metalRow(txn, key, currency);
        await _putMetalRow(txn, key, currency, {'manual_price': price}, exists: old != null);
        await _applyMetalPrices(txn, currency);
      });

  Future<Map<String, Object?>?> _metalRow(DatabaseExecutor db, MetalKey key, String currency) async => (await db.query(
        'metal_prices',
        where: 'metal = ? AND purity = ? AND currency = ?',
        whereArgs: [key.metal, key.purity, currency],
      ))
          .firstOrNull;

  // من غير ON CONFLICT DO UPDATE عشان SQLite في أندرويد القديم مبيدعمهاش.
  Future<void> _putMetalRow(DatabaseExecutor db, MetalKey key, String currency, Map<String, Object?> values,
      {required bool exists}) async {
    if (exists) {
      await db.update('metal_prices', values,
          where: 'metal = ? AND purity = ? AND currency = ?', whereArgs: [key.metal, key.purity, currency]);
    } else {
      await db.insert('metal_prices', {'metal': key.metal, 'purity': key.purity, 'currency': currency, ...values});
    }
  }

  /// قيمة كل سبيكة = الوزن × (سعر الجرام لعيارها + فرق الشركة). السبيكة اللي عيارها ملوش سعر بتفضل بقيمتها.
  Future<void> _applyMetalPrices(DatabaseExecutor db, String currency) async {
    final rows = await db.query('metal_prices',
        where: 'currency = ? AND COALESCE(manual_price, price) IS NOT NULL', whereArgs: [currency]);
    for (final r in rows) {
      final price = (r['manual_price'] ?? r['price']) as int;
      await db.rawUpdate(
        'UPDATE assets SET current_value = CAST(ROUND(weight * MAX(? + extra_per_gram, 0) / 1000.0) AS INTEGER), updated_at = ? '
        'WHERE type = ? AND purity = ? AND weight IS NOT NULL',
        [price, _now(), r['metal'], r['purity']],
      );
    }
  }

  /// [refund]: يمسح كمان حركة الشراء، فالمبلغ يرجع للحساب اللي اتدفع منه. من غيره الحركة بتفضل والرصيد زي ما هو.
  Future<void> deleteAsset(int id, {bool refund = false}) => _db.transaction((txn) async {
        if (refund) await txn.delete('transactions', where: 'asset_id = ?', whereArgs: [id]);
        await txn.delete('assets', where: 'id = ?', whereArgs: [id]);
      });

  /// صافي الثروة = أرصدة الحسابات + المدخرات + قيمة الأصول.
  /// حسابات التمويل رصيدها سالب (مبلغ مستحق) فتُخصم تلقائياً، وحسابات الاستثمار تُضاف.
  Future<int> netWorth() async {
    var total = 0;
    for (final b in (await accountBalances()).values) {
      total += b;
    }
    total += Sqflite.firstIntValue(await _db.rawQuery('SELECT COALESCE(SUM(saved_amount),0) FROM savings_goals')) ?? 0;
    total += Sqflite.firstIntValue(await _db.rawQuery('SELECT COALESCE(SUM(current_value),0) FROM assets')) ?? 0;
    return total;
  }
}
