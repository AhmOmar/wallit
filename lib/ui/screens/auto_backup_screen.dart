import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/auto_backup.dart';
import '../widgets/icon_picker.dart';
import '../../l10n/l10n.dart';

/// شاشة النسخ الاحتياطي التلقائي على Google Drive: الحساب، التكرار، ويوم الرفع.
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

  Future<void> _connect() => _do(AutoBackup.connectDrive);

  Future<void> _disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('فك ربط Google Drive؟')),
        content: Text(tr('النسخ التلقائي هيقف. النسخ اللي اترفعت قبل كده هتفضل على Drive.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('فك الربط'))),
        ],
      ),
    );
    if (ok == true) await _do(AutoBackup.disconnectDrive);
  }

  Future<void> _toggle(bool on) async {
    if (on && !_c!.connected) {
      await _connect();
      if (!mounted || !_c!.connected) return;
    }
    await _do(() => AutoBackup.update(enabled: on));
    // أول ما يتفعّل نرفع نسخة على طول، عشان نتأكد إن الرفع شغال.
    if (on && mounted && _c!.lastRun == null) {
      await _do(AutoBackup.runNow, done: tr('اترفعت أول نسخة على Google Drive'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      appBar: AppBar(title: Text(tr('النسخ الاحتياطي التلقائي'))),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : AbsorbPointer(
              absorbing: _busy,
              child: ListView(
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  SwitchListTile(
                    secondary: const IconBadge(icon: Icons.backup_outlined, color: Color(0xFF0EA5E9)),
                    title: Text(tr('نسخ تلقائي')),
                    subtitle: Text(c.enabled ? c.scheduleLabel : tr('متوقف')),
                    value: c.enabled,
                    onChanged: _toggle,
                  ),
                  ListTile(
                    leading: const IconBadge(icon: Icons.add_to_drive, color: Color(0xFF16A34A)),
                    title: const Text('Google Drive'),
                    subtitle: Text(c.connected
                        ? tr('{0}\nفولدر "{1}"', [c.account, c.folderName])
                        : tr('اربط حساب جوجل عشان النسخ تترفع عليه')),
                    isThreeLine: c.connected,
                    trailing: c.connected
                        ? TextButton(onPressed: _disconnect, child: Text(tr('فك الربط')))
                        : FilledButton(onPressed: _connect, child: Text(tr('ربط'))),
                  ),
                  const Divider(),
                  ListTile(title: Text(tr('الميعاد'), style: TextStyle(fontWeight: FontWeight.bold))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SegmentedButton<BackupFrequency>(
                      segments: [
                        ButtonSegment(value: BackupFrequency.daily, label: Text(tr('يومي'))),
                        ButtonSegment(value: BackupFrequency.weekly, label: Text(tr('أسبوعي'))),
                        ButtonSegment(value: BackupFrequency.monthly, label: Text(tr('شهري'))),
                      ],
                      selected: {c.frequency},
                      onSelectionChanged: (v) => _do(() => AutoBackup.update(frequency: v.first)),
                    ),
                  ),
                  if (c.frequency == BackupFrequency.weekly)
                    ListTile(
                      title: Text(tr('يوم الرفع')),
                      trailing: DropdownButton<int>(
                        value: c.weekday,
                        underline: const SizedBox(),
                        items: [
                          for (final e in backupWeekdays.entries) DropdownMenuItem(value: e.key, child: Text(tr(e.value))),
                        ],
                        onChanged: (v) => _do(() => AutoBackup.update(weekday: v)),
                      ),
                    ),
                  if (c.frequency == BackupFrequency.monthly)
                    ListTile(
                      title: Text(tr('تاريخ الرفع من كل شهر')),
                      subtitle: c.dayOfMonth > 28 ? Text(tr('في الشهور الأقصر بيترفع آخر يوم في الشهر')) : null,
                      trailing: DropdownButton<int>(
                        value: c.dayOfMonth,
                        underline: const SizedBox(),
                        items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
                        onChanged: (v) => _do(() => AutoBackup.update(dayOfMonth: v)),
                      ),
                    ),
                  ListTile(
                    title: Text(tr('عدد النسخ اللي تفضل محفوظة')),
                    subtitle: Text(tr('النسخ التلقائية الأقدم بتتمسح من Drive')),
                    trailing: DropdownButton<int>(
                      value: c.keep,
                      underline: const SizedBox(),
                      items: [
                        for (final k in const [5, 10, 30]) DropdownMenuItem(value: k, child: Text(tr('آخر {0}', [k]))),
                        DropdownMenuItem(value: 0, child: Text(tr('الكل'))),
                      ],
                      onChanged: (v) => _do(() => AutoBackup.update(keep: v)),
                    ),
                  ),
                  const Divider(),
                  _status(c),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: OutlinedButton.icon(
                      onPressed: c.connected ? () => _do(AutoBackup.runNow, done: tr('اترفعت نسخة على Google Drive')) : null,
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text(tr('ارفع نسخة دلوقتي')),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Text(
                      tr('أندرويد بيرفع النسخة في الخلفية في اليوم المحدد أول ما يكون فيه نت، ولو اتأخرت بتترفع أول ما تفتح التطبيق. التطبيق بيشوف بس الملفات اللي هو رفعها على Drive. للاسترجاع: "استرجاع نسخة احتياطية" واختار الملف من Drive.'),
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _status(AutoBackupConfig c) {
    final df = DateFormat('EEEE d MMMM yyyy', lc);
    final tf = DateFormat(tr('EEEE d MMMM، h:mm a'), lc);
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.history),
          title: Text(tr('آخر نسخة اترفعت')),
          subtitle: Text(c.lastRun == null ? tr('لسه متعملتش') : tf.format(c.lastRun!)),
        ),
        if (c.enabled && c.nextRun != null)
          ListTile(
            leading: const Icon(Icons.event_outlined),
            title: Text(tr('النسخة الجاية')),
            subtitle: Text(df.format(c.nextRun!)),
          ),
        if (c.lastError != null)
          ListTile(
            leading: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
            title: Text(tr('آخر محاولة فشلت')),
            subtitle: Text(c.lastError!),
          ),
      ],
    );
  }
}
