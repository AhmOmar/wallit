import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/auto_backup.dart';
import '../widgets/icon_picker.dart';

/// شاشة النسخ الاحتياطي التلقائي: الفولدر، التكرار، ويوم الرفع.
class AutoBackupScreen extends StatefulWidget {
  const AutoBackupScreen({super.key});

  @override
  State<AutoBackupScreen> createState() => _AutoBackupScreenState();
}

class _AutoBackupScreenState extends State<AutoBackupScreen> {
  AutoBackupConfig? _c;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AutoBackup.config().then((c) => mounted ? setState(() => _c = c) : null);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _do(Future<AutoBackupConfig?> Function() action, {String? done}) async {
    setState(() => _busy = true);
    try {
      final c = await action();
      if (c != null && mounted) setState(() => _c = c);
      if (done != null && mounted) _snack(done);
    } on AutoBackupException catch (e) {
      if (mounted) _snack(e.message);
      final c = await AutoBackup.config();
      if (mounted) setState(() => _c = c);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFolder() => _do(AutoBackup.pickFolder);

  Future<void> _toggle(bool on) async {
    if (on && !_c!.hasFolder) {
      await _pickFolder();
      if (!mounted || !_c!.hasFolder) return;
    }
    await _do(() => AutoBackup.update(enabled: on));
    // أول ما يتفعّل نعمل نسخة على طول، عشان نتأكد إن الفولدر شغال.
    if (on && mounted && _c!.lastRun == null) {
      await _do(AutoBackup.runNow, done: 'اتعملت أول نسخة في الفولدر');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      appBar: AppBar(title: const Text('النسخ الاحتياطي التلقائي')),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : AbsorbPointer(
              absorbing: _busy,
              child: ListView(
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  SwitchListTile(
                    secondary: const IconBadge(icon: Icons.backup_outlined, color: Color(0xFF0EA5E9)),
                    title: const Text('نسخ تلقائي'),
                    subtitle: Text(c.enabled ? c.scheduleLabel : 'متوقف'),
                    value: c.enabled,
                    onChanged: _toggle,
                  ),
                  ListTile(
                    leading: const IconBadge(icon: Icons.folder_outlined, color: Color(0xFFF59E0B)),
                    title: const Text('مكان الحفظ'),
                    subtitle: Text(c.folderName ?? 'اختار فولدر على الموبايل أو في تطبيق تخزين سحابي'),
                    trailing: TextButton(onPressed: _pickFolder, child: Text(c.hasFolder ? 'تغيير' : 'اختيار')),
                  ),
                  const Divider(),
                  const ListTile(title: Text('الميعاد', style: TextStyle(fontWeight: FontWeight.bold))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SegmentedButton<BackupFrequency>(
                      segments: const [
                        ButtonSegment(value: BackupFrequency.daily, label: Text('يومي')),
                        ButtonSegment(value: BackupFrequency.weekly, label: Text('أسبوعي')),
                        ButtonSegment(value: BackupFrequency.monthly, label: Text('شهري')),
                      ],
                      selected: {c.frequency},
                      onSelectionChanged: (v) => _do(() => AutoBackup.update(frequency: v.first)),
                    ),
                  ),
                  if (c.frequency == BackupFrequency.weekly)
                    ListTile(
                      title: const Text('يوم الرفع'),
                      trailing: DropdownButton<int>(
                        value: c.weekday,
                        underline: const SizedBox(),
                        items: [
                          for (final e in backupWeekdays.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                        ],
                        onChanged: (v) => _do(() => AutoBackup.update(weekday: v)),
                      ),
                    ),
                  if (c.frequency == BackupFrequency.monthly)
                    ListTile(
                      title: const Text('تاريخ الرفع من كل شهر'),
                      subtitle: c.dayOfMonth > 28 ? const Text('في الشهور الأقصر بيترفع آخر يوم في الشهر') : null,
                      trailing: DropdownButton<int>(
                        value: c.dayOfMonth,
                        underline: const SizedBox(),
                        items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
                        onChanged: (v) => _do(() => AutoBackup.update(dayOfMonth: v)),
                      ),
                    ),
                  ListTile(
                    title: const Text('عدد النسخ اللي تفضل محفوظة'),
                    subtitle: const Text('النسخ التلقائية الأقدم بتتمسح من الفولدر'),
                    trailing: DropdownButton<int>(
                      value: c.keep,
                      underline: const SizedBox(),
                      items: [
                        for (final k in const [5, 10, 30]) DropdownMenuItem(value: k, child: Text('آخر $k')),
                        const DropdownMenuItem(value: 0, child: Text('الكل')),
                      ],
                      onChanged: (v) => _do(() => AutoBackup.update(keep: v)),
                    ),
                  ),
                  const Divider(),
                  _status(c),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: OutlinedButton.icon(
                      onPressed: c.hasFolder ? () => _do(AutoBackup.runNow, done: 'اتعملت نسخة في الفولدر') : null,
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: const Text('اعمل نسخة دلوقتي'),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Text(
                      'أندرويد بيشغّل النسخة في الخلفية في اليوم المحدد أول ما يقدر، ولو الموبايل كان مقفول '
                      'بتتعمل أول ما تفتح التطبيق. للاسترجاع: "استرجاع نسخة احتياطية" واختار الملف من نفس الفولدر.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _status(AutoBackupConfig c) {
    final df = DateFormat('EEEE d MMMM yyyy', 'ar');
    final tf = DateFormat('EEEE d MMMM، h:mm a', 'ar');
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.history),
          title: const Text('آخر نسخة'),
          subtitle: Text(c.lastRun == null ? 'لسه متعملتش' : tf.format(c.lastRun!)),
        ),
        if (c.enabled && c.nextRun != null)
          ListTile(
            leading: const Icon(Icons.event_outlined),
            title: const Text('النسخة الجاية'),
            subtitle: Text(df.format(c.nextRun!)),
          ),
        if (c.lastError != null)
          ListTile(
            leading: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
            title: const Text('آخر محاولة فشلت'),
            subtitle: Text(c.lastError!),
          ),
      ],
    );
  }
}
