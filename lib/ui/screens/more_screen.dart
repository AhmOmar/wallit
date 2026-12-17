import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../core/period.dart';
import '../../state/app_state.dart';
import '../widgets/period_header.dart';
import '../widgets/icon_picker.dart';
import '../../services/data_tools.dart';
import '../../services/auto_backup.dart';
import 'auto_backup_screen.dart';
import 'budgets_screen.dart';
import 'categories_screen.dart';
import 'lock_gate.dart';
import '../../billing/direct_billing.dart';
import 'license_screen.dart';
import 'paywall_screen.dart';
import 'reports_screen.dart';
import 'savings_assets_screen.dart';
import 'sms_imports_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final startDay = s.settings.monthStartDay;
    final sample = FinancialPeriod.forDate(DateTime.now(), startDay);
    return ListView(
      children: [
        const ListTile(title: Text('المزيد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
        ListTile(
          leading: const IconBadge(icon: Icons.workspace_premium, color: Color(0xFFF59E0B)),
          title: const Text('WaLLIt Premium'),
          subtitle: Text(s.billing.isPremium
              ? (s.billing.inTrial ? 'أنت في فترة التجربة المجانية' : 'اشتراكك فعّال')
              : 'ابدأ تجربتك المجانية 7 أيام'),
          onTap: () => s.billing is DirectBilling ? openLicenseScreen(context) : openPaywall(context),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.sms_outlined, color: Color(0xFF14B8A6)),
          title: const Text('عمليات من رسايل البنوك'),
          subtitle: Text(s.pendingImports > 0
              ? '${s.pendingImports} عملية مستنية تأكيدك'
              : 'التطبيق يقرا رسايل البنك ويجهزلك العملية'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsImportsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.donut_large, color: Color(0xFFF97316)),
          title: const Text('الميزانيات'),
          subtitle: const Text('حد شهري لكل فئة مع تنبيه قبل ما تتخطاه'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BudgetsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.bar_chart, color: Color(0xFF6366F1)),
          title: const Text('التقارير'),
          subtitle: const Text('مقارنة آخر 6 شهور ومتوسطاتك ونسبة التوفير'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.savings_outlined, color: Color(0xFF0EA5E9)),
          title: const Text('المدخرات والأصول'),
          subtitle: const Text('أهداف الادخار، الأصول، وصافي الثروة'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavingsAssetsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.category_outlined, color: Color(0xFF8B5CF6)),
          title: const Text('الفئات والبنود'),
          subtitle: const Text('تعديل الفئات والبنود وأيقوناتها وألوانها'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriesScreen())),
        ),
        const Divider(),
        const ListTile(title: Text('الإعدادات', style: TextStyle(fontWeight: FontWeight.bold))),
        ListTile(
          leading: const IconBadge(icon: Icons.palette_outlined, color: Color(0xFFEC4899)),
          title: const Text('المظهر'),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'light', label: Text('فاتح'), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: 'dark', label: Text('داكن'), icon: Icon(Icons.dark_mode_outlined)),
                ButtonSegment(value: 'system', label: Text('تلقائي'), icon: Icon(Icons.brightness_auto_outlined)),
              ],
              selected: {s.settings.themeMode},
              onSelectionChanged: (v) => s.setThemeMode(v.first),
            ),
          ),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.currency_exchange, color: Color(0xFF10B981)),
          title: const Text('العملة'),
          trailing: DropdownButton<String>(
            value: s.settings.currencyCode,
            underline: const SizedBox(),
            items: [for (final c in Currencies.all) DropdownMenuItem(value: c.code, child: Text(c.nameAr))],
            onChanged: (v) => s.setCurrency(v!),
          ),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.date_range, color: Color(0xFFF59E0B)),
          title: const Text('يوم بداية الشهر المالي'),
          subtitle: Text('مثال: فترة ${periodName(sample)} ${periodRange(sample)}. '
              'الفترة بتتسمّى باسم شهر نهايتها، والنهاية تُحسب تلقائياً قبل بداية الشهر التالي بيوم.'),
          trailing: DropdownButton<int>(
            value: startDay,
            underline: const SizedBox(),
            items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
            onChanged: (v) => s.setMonthStartDay(v!),
          ),
        ),
        SwitchListTile(
          secondary: const IconBadge(icon: Icons.fingerprint, color: Color(0xFF64748B)),
          title: const Text('قفل التطبيق بالبصمة'),
          subtitle: const Text('يطلب البصمة أو الوجه عند فتح التطبيق'),
          value: s.settings.appLock,
          onChanged: (v) async {
            if (v && !await confirmCanLock()) {
              if (context.mounted) _snack(context, 'الجهاز لا يدعم القفل أو لم يتم التأكيد');
              return;
            }
            await s.setAppLock(v);
          },
        ),
        const Divider(),
        const ListTile(title: Text('بياناتك', style: TextStyle(fontWeight: FontWeight.bold))),
        ListTile(
          leading: const IconBadge(icon: Icons.table_view, color: Color(0xFF16A34A)),
          title: const Text('تصدير الحركات إلى Excel'),
          subtitle: const Text('ملف CSV يفتح في Excel و Google Sheets'),
          onTap: () => _guard(context, () => DataTools(s.repo).shareCsv()),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.cloud_upload_outlined, color: Color(0xFF0EA5E9)),
          title: const Text('عمل نسخة احتياطية'),
          subtitle: const Text('احفظها في Google Drive أو ابعتها لنفسك'),
          onTap: () => _guard(context, () => DataTools(s.repo).shareBackup()),
        ),
        if (AutoBackup.supported)
          ListTile(
            leading: const IconBadge(icon: Icons.backup_outlined, color: Color(0xFF6366F1)),
            title: const Text('النسخ الاحتياطي التلقائي'),
            subtitle: const Text('على Google Drive يومي أو أسبوعي أو شهري'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AutoBackupScreen())),
          ),
        ListTile(
          leading: const IconBadge(icon: Icons.settings_backup_restore, color: Color(0xFFF59E0B)),
          title: const Text('استرجاع نسخة احتياطية'),
          subtitle: const Text('يستبدل كل البيانات الحالية بالنسخة'),
          onTap: () => _restore(context, s),
        ),
        const ListTile(
          leading: IconBadge(icon: Icons.lock_outline, color: Color(0xFF64748B)),
          title: Text('بياناتك محفوظة على هاتفك فقط'),
          subtitle: Text('لا نرسل أي بيانات مالية لأي خادم. احتفظ بنسخة احتياطية بانتظام.'),
        ),
      ],
    );
  }
}

void _snack(BuildContext context, String m) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

Future<void> _guard(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) _snack(context, 'تعذر إتمام العملية');
  }
}

Future<void> _restore(BuildContext context, AppState s) async {
  final tools = DataTools(s.repo);
  final bytes = await tools.pickBackup();
  if (bytes == null || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('استرجاع النسخة؟'),
      content: const Text('كل البيانات الحالية هتتستبدل بالبيانات اللي في النسخة. ننصح تعمل نسخة احتياطية الأول.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('استرجاع')),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await tools.restore(bytes);
    await s.init();
    if (context.mounted) _snack(context, 'تم استرجاع النسخة بنجاح');
  } on FormatException {
    if (context.mounted) _snack(context, 'الملف ده مش نسخة احتياطية من WaLLIt');
  }
}
