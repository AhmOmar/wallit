import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/icon_picker.dart';
import '../widgets/icons.dart';
import '../../l10n/l10n.dart';

Future<String?> askText(BuildContext context, String title, {String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(tr('حفظ'))),
      ],
    ),
  );
}

class NamedIcon {
  final String name;
  final String icon;
  final int color;
  final bool inherit;
  const NamedIcon(this.name, this.icon, this.color, {this.inherit = false});
}

/// نموذج موحد: اسم + أيقونة + لون. [canInherit] للبنود: يسمح باستخدام شكل الفئة.
Future<NamedIcon?> showNamedIconForm(
  BuildContext context, {
  required String title,
  String name = '',
  required String icon,
  required int color,
  bool canInherit = false,
  bool inherit = false,
}) =>
    showModalBottomSheet<NamedIcon>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NamedIconForm(title, name, icon, color, canInherit, inherit),
    );

class _NamedIconForm extends StatefulWidget {
  const _NamedIconForm(this.title, this.name, this.icon, this.color, this.canInherit, this.inherit);
  final String title;
  final String name;
  final String icon;
  final int color;
  final bool canInherit;
  final bool inherit;

  @override
  State<_NamedIconForm> createState() => _NamedIconFormState();
}

class _NamedIconFormState extends State<_NamedIconForm> {
  late final _name = TextEditingController(text: widget.name);
  late String _icon = widget.icon;
  late int _color = widget.color;
  late bool _inherit = widget.inherit;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await showIconPicker(context, icon: _icon, color: _color);
    if (r != null) {
      setState(() {
        _icon = r.icon;
        _color = r.color;
        _inherit = false;
      });
    }
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    Navigator.pop(context, NamedIcon(n, _icon, _color, inherit: _inherit));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconBadge(icon: iconFor(_icon), color: Color(_color), size: 56, onTap: _pick),
                    const PositionedDirectional(
                      end: -4,
                      bottom: -4,
                      child: CircleAvatar(radius: 11, child: Icon(Icons.edit, size: 13)),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _name,
                    autofocus: widget.name.isEmpty,
                    decoration: InputDecoration(labelText: tr('الاسم')),
                    onSubmitted: (_) => _save(),
                  ),
                ),
              ],
            ),
            if (widget.canInherit)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('نفس أيقونة ولون الفئة')),
                value: _inherit,
                onChanged: (v) => setState(() => _inherit = v),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(tr('حفظ'))),
          ],
        ),
      );
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('الفئات والبنود')),
          bottom: TabBar(tabs: [Tab(text: tr('المصروفات')), Tab(text: tr('الدخل'))]),
        ),
        body: const TabBarView(children: [_CategoryList('expense'), _CategoryList('income')]),
      ),
    );
  }
}

class _CategoryList extends StatelessWidget {
  const _CategoryList(this.type);
  final String type;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cats = s.categoriesOf(type);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      children: [
        for (final c in cats) _CategoryTile(c),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: Text(tr('إضافة فئة')),
          onPressed: () async {
            final r = await showNamedIconForm(context,
                title: tr('فئة جديدة'), icon: 'other', color: paletteColors[type == 'income' ? 0 : 9]);
            if (r != null) await s.run((repo) => repo.addCategory(r.name, type, icon: r.icon, color: r.color));
          },
        ),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile(this.c);
  final Category c;

  Future<void> _edit(BuildContext context) async {
    final s = context.read<AppState>();
    final r = await showNamedIconForm(context, title: tr('تعديل الفئة'), name: c.name, icon: c.icon, color: c.color);
    if (r != null) await s.run((repo) => repo.updateCategory(c.id, name: r.name, icon: r.icon, color: r.color));
  }

  Future<void> _editItem(BuildContext context, Item? i) async {
    final s = context.read<AppState>();
    final r = await showNamedIconForm(
      context,
      title: i == null ? tr('بند جديد في {0}', [c.name]) : tr('تعديل البند'),
      name: i?.name ?? '',
      icon: i?.icon ?? c.icon,
      color: i?.color ?? c.color,
      canInherit: true,
      inherit: i == null || i.icon == null,
    );
    if (r == null) return;
    final icon = r.inherit ? null : r.icon;
    final color = r.inherit ? null : r.color;
    if (i == null) {
      await s.run((repo) => repo.addItem(c.id, r.name, icon: icon, color: color));
    } else {
      await s.run((repo) => repo.updateItem(i.id, name: r.name, icon: icon, color: color));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        leading: IconBadge(icon: iconFor(c.icon), color: Color(c.color), onTap: () => _edit(context)),
        title: Text(c.name),
        subtitle: Text(tr('{0} بند', [c.items.length])),
        children: [
          for (final i in c.items)
            ListTile(
              contentPadding: const EdgeInsetsDirectional.only(start: 24, end: 8),
              leading: IconBadge(icon: iconFor(i.icon ?? c.icon), color: Color(i.color ?? c.color), size: 34),
              title: Text(i.name),
              onTap: () => _editItem(context, i),
              trailing: IconButton(
                tooltip: tr('إخفاء'),
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => s.run((r) => r.archiveItem(i.id)),
              ),
            ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(tr('بند')),
                onPressed: () => _editItem(context, null),
              ),
              TextButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: Text(tr('تعديل')),
                onPressed: () => _edit(context),
              ),
              TextButton.icon(
                icon: const Icon(Icons.archive_outlined),
                label: Text(tr('إخفاء')),
                onPressed: () => s.run((r) => r.archiveCategory(c.id)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
