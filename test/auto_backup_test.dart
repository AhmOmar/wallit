import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wallit/services/auto_backup.dart';
import 'package:wallit/ui/screens/auto_backup_screen.dart';

/// أندرويد وهمي: بيحفظ الإعدادات ويرد زي MainActivity.
class FakeAndroid {
  final calls = <String>[];
  final state = <String, Object?>{
    'enabled': false,
    'folderName': null,
    'frequency': 'weekly',
    'weekday': 6,
    'dayOfMonth': 1,
    'keep': 10,
    'lastRun': null,
    'lastError': null,
    'nextRun': null,
  };
  String? failRunWith;

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    switch (call.method) {
      case 'config':
        return state;
      case 'update':
        state.addAll((call.arguments as Map).cast<String, Object?>());
        return state;
      case 'pickFolder':
        state['folderName'] = 'WaLLIt Backups';
        return state;
      case 'runNow':
        if (failRunWith != null) {
          state['lastError'] = failRunWith;
          throw PlatformException(code: 'backup', message: failRunWith);
        }
        state['lastRun'] = DateTime(2026, 12, 16, 10).millisecondsSinceEpoch;
        state['lastError'] = null;
        return state;
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeAndroid android;

  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() {
    android = FakeAndroid();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('wallit/backup'), android.handle);
  });

  test('قراءة الإعدادات ووصف الجدول', () {
    final c = AutoBackupConfig.fromMap({
      'enabled': true,
      'folderName': 'Backups',
      'frequency': 'monthly',
      'dayOfMonth': 25,
      'lastRun': DateTime(2026, 11, 25).millisecondsSinceEpoch,
    });
    expect(c.hasFolder, isTrue);
    expect(c.frequency, BackupFrequency.monthly);
    expect(c.scheduleLabel, 'يوم 25 من كل شهر');
    expect(c.lastRun, DateTime(2026, 11, 25));
    expect(AutoBackupConfig.fromMap({'frequency': 'weekly', 'weekday': 6}).scheduleLabel, 'كل أسبوع يوم الجمعة');
    expect(AutoBackupConfig.fromMap({'frequency': 'daily'}).scheduleLabel, 'كل يوم');
  });

  test('update بيبعت القيم اللي اتغيرت بس', () async {
    await AutoBackup.update(frequency: BackupFrequency.daily);
    expect(android.state['frequency'], 'daily');
    expect(android.state['weekday'], 6);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ar'),
      home: Directionality(textDirection: TextDirection.rtl, child: AutoBackupScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('التفعيل بيطلب فولدر ويعمل أول نسخة', (tester) async {
    await open(tester);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(android.calls, containsAllInOrder(['pickFolder', 'update', 'runNow']));
    expect(android.state['enabled'], isTrue);
    expect(find.text('WaLLIt Backups'), findsOneWidget);
    expect(find.text('اتعملت أول نسخة في الفولدر'), findsOneWidget);
  });

  testWidgets('الشهري بيظهر اختيار تاريخ الرفع ويحفظه', (tester) async {
    android.state['folderName'] = 'Backups';
    await open(tester);
    expect(find.text('تاريخ الرفع من كل شهر'), findsNothing);
    await tester.tap(find.text('شهري'));
    await tester.pumpAndSettle();
    expect(android.state['frequency'], 'monthly');
    expect(find.text('تاريخ الرفع من كل شهر'), findsOneWidget);

    await tester.tap(find.byType(DropdownButton<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('7').last);
    await tester.pumpAndSettle();
    expect(android.state['dayOfMonth'], 7);
  });

  testWidgets('فشل النسخة بيظهر الرسالة', (tester) async {
    android.state['folderName'] = 'Backups';
    android.failRunWith = 'مش قادر أكتب في الفولدر، اختاره تاني';
    await open(tester);
    await tester.tap(find.text('اعمل نسخة دلوقتي'));
    await tester.pumpAndSettle();
    expect(find.text('آخر محاولة فشلت'), findsOneWidget);
    expect(find.text('مش قادر أكتب في الفولدر، اختاره تاني'), findsWidgets);
  });
}
