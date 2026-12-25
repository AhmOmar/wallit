import 'package:flutter/foundation.dart' show kIsWeb;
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
import '../../l10n/l10n.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final startDay = s.settings.monthStartDay;
    final sample = FinancialPeriod.forDate(DateTime.now(), startDay);
    return ListView(
      children: [
        ListTile(title: Text(tr('المزيد'), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
        ListTile(
          leading: const IconBadge(icon: Icons.workspace_premium, color: Color(0xFFF59E0B)),
          title: const Text('WaLLIt Premium'),
          subtitle: Text(s.billing.isPremium
              ? (s.billing.inTrial ? tr('أنت في فترة التجربة المجانية') : tr('اشتراكك فعّال'))
              : tr('ابدأ تجربتك المجانية 7 أيام')),
          onTap: () => s.billing is DirectBilling ? openLicenseScreen(context) : openPaywall(context),
        ),
        if (!kIsWeb) ListTile(
          leading: const IconBadge(icon: Icons.sms_outlined, color: Color(0xFF14B8A6)),
          title: Text(tr('عمليات من رسايل البنوك')),
          subtitle: Text(s.pendingImports > 0
              ? tr('{0} عملية مستنية تأكيدك', [s.pendingImports])
              : tr('التطبيق يقرا رسايل البنك ويجهزلك العملية')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsImportsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.donut_large, color: Color(0xFFF97316)),
          title: Text(tr('الميزانيات')),
          subtitle: Text(tr('حد شهري لكل فئة مع تنبيه قبل ما تتخطاه')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BudgetsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.bar_chart, color: Color(0xFF6366F1)),
          title: Text(tr('التقارير')),
          subtitle: Text(tr('مقارنة آخر 6 شهور ومتوسطاتك ونسبة التوفير')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.savings_outlined, color: Color(0xFF0EA5E9)),
          title: Text(tr('المدخرات والأصول')),
          subtitle: Text(tr('أهداف الادخار، الأصول، وصافي الثروة')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavingsAssetsScreen())),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.category_outlined, color: Color(0xFF8B5CF6)),
          title: Text(tr('الفئات والبنود')),
          subtitle: Text(tr('تعديل الفئات والبنود وأيقوناتها وألوانها')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriesScreen())),
        ),
        const Divider(),
        ListTile(title: Text(tr('الإعدادات'), style: TextStyle(fontWeight: FontWeight.bold))),
        ListTile(
          leading: const IconBadge(icon: Icons.translate, color: Color(0xFF3B82F6)),
          title: Text(tr('اللغة')),
          trailing: DropdownButton<String>(
            value: s.language,
            underline: const SizedBox(),
            // اسم كل لغة بيظهر بلغته نفسها عشان اللي مش فاهم اللغة الحالية يلاقيها.
            items: const [
              DropdownMenuItem(value: 'ar', child: Text('العربية')),
              DropdownMenuItem(value: 'en', child: Text('English')),
            ],
            onChanged: (v) => s.setLanguage(v!),
          ),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.palette_outlined, color: Color(0xFFEC4899)),
          title: Text(tr('المظهر')),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'light', label: Text(tr('فاتح')), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: 'dark', label: Text(tr('داكن')), icon: Icon(Icons.dark_mode_outlined)),
                ButtonSegment(value: 'system', label: Text(tr('تلقائي')), icon: Icon(Icons.brightness_auto_outlined)),
              ],
              selected: {s.settings.themeMode},
              onSelectionChanged: (v) => s.setThemeMode(v.first),
            ),
          ),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.currency_exchange, color: Color(0xFF10B981)),
          title: Text(tr('العملة')),
          trailing: DropdownButton<String>(
            value: s.settings.currencyCode,
            underline: const SizedBox(),
            items: [for (final c in Currencies.all) DropdownMenuItem(value: c.code, child: Text('${c.symbol}  ${tr(c.nameAr)}'))],
            onChanged: (v) => s.setCurrency(v!),
          ),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.date_range, color: Color(0xFFF59E0B)),
          title: Text(tr('يوم بداية الشهر المالي')),
          subtitle: Text(tr('مثال: فترة {0} {1}. الفترة بتتسمّى باسم شهر نهايتها، والنهاية تُحسب تلقائياً قبل بداية الشهر التالي بيوم.', [periodName(sample), periodRange(sample)])),
          trailing: DropdownButton<int>(
            value: startDay,
            underline: const SizedBox(),
            items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
            onChanged: (v) => s.setMonthStartDay(v!),
          ),
        ),
        SwitchListTile(
          secondary: const IconBadge(icon: Icons.fingerprint, color: Color(0xFF64748B)),
          title: Text(tr('قفل التطبيق بالبصمة')),
          subtitle: Text(tr('يطلب البصمة أو الوجه عند فتح التطبيق')),
          value: s.settings.appLock,
          onChanged: (v) async {
            if (v && !await confirmCanLock()) {
              if (context.mounted) _snack(context, tr('الجهاز لا يدعم القفل أو لم يتم التأكيد'));
              return;
            }
            await s.setAppLock(v);
          },
        ),
        const Divider(),
        ListTile(title: Text(tr('بياناتك'), style: TextStyle(fontWeight: FontWeight.bold))),
        ListTile(
          leading: const IconBadge(icon: Icons.table_view, color: Color(0xFF16A34A)),
          title: Text(tr('تصدير الحركات إلى Excel')),
          subtitle: Text(tr('ملف CSV يفتح في Excel و Google Sheets')),
          onTap: () => _guard(context, () => DataTools(s.repo).shareCsv()),
        ),
        ListTile(
          leading: const IconBadge(icon: Icons.cloud_upload_outlined, color: Color(0xFF0EA5E9)),
          title: Text(tr('عمل نسخة احتياطية')),
          subtitle: Text(tr('احفظها في Google Drive أو ابعتها لنفسك')),
          onTap: () => _guard(context, () => DataTools(s.repo).shareBackup()),
        ),
        if (AutoBackup.supported)
          ListTile(
            leading: const IconBadge(icon: Icons.backup_outlined, color: Color(0xFF6366F1)),
            title: Text(tr('النسخ الاحتياطي التلقائي')),
            subtitle: Text(tr('على Google Drive يومي أو أسبوعي أو شهري')),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AutoBackupScreen())),
          ),
        ListTile(
          leading: const IconBadge(icon: Icons.settings_backup_restore, color: Color(0xFFF59E0B)),
          title: Text(tr('استرجاع نسخة احتياطية')),
          subtitle: Text(tr('يستبدل كل البيانات الحالية بالنسخة')),
          onTap: () => _restore(context, s),
        ),
        ListTile(
          leading: IconBadge(icon: Icons.lock_outline, color: Color(0xFF64748B)),
          title: Text(tr('بياناتك محفوظة على هاتفك فقط')),
          subtitle: Text(tr('لا نرسل أي بيانات مالية لأي خادم. احتفظ بنسخة احتياطية بانتظام.')),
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
    if (context.mounted) _snack(context, tr('تعذر إتمام العملية'));
  }
}

Future<void> _restore(BuildContext context, AppState s) async {
  final tools = DataTools(s.repo);
  final bytes = await tools.pickBackup();
  if (bytes == null || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('استرجاع النسخة؟')),
      content: Text(tr('كل البيانات الحالية هتتستبدل بالبيانات اللي في النسخة. ننصح تعمل نسخة احتياطية الأول.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('استرجاع'))),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await tools.restore(bytes);
    await s.init();
    if (context.mounted) _snack(context, tr('تم استرجاع النسخة بنجاح'));
  } on FormatException {
    if (context.mounted) _snack(context, tr('الملف ده مش نسخة احتياطية من WaLLIt'));
  }
}
