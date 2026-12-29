import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/l10n.dart';
import '../../services/bullion_dealers.dart';
import '../../services/metal_prices.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../widgets/icons.dart';

/// الرقم من غير أصفار زيادة: 10000 ← "10"، 15550 ← "15.55".
String plainNumber(int minor) => NumberFormat('0.###', 'en').format(Money.fromMinor(minor));

/// "عيار 21" للذهب، و"عيار 925" للفضة.
String purityLabel(int purity) => isEnglish && purity > 24 ? '$purity' : tr('عيار {0}', [purity]);

/// الاسم لما المستخدم ميكتبش اسم: "3 × جنيه ذهب" أو "ذهب 10 جم".
String _autoName(String type, int? weight, int? coin) {
  final metal = assetTypeNames[type] ?? type;
  if (weight == null) return metal;
  return coin == null ? '$metal ${tr('{0} جم', [plainNumber(weight)])}' : coinLabel(coin, weight ~/ coin);
}

/// سطر السبيكة في قايمة الأصول: الوزن والعيار، والمكسب أو الخسارة لو سعر الشراء متسجل.
class MetalAssetTile extends StatelessWidget {
  const MetalAssetTile(this.asset, {super.key, required this.onTap, required this.onLongPress});
  final Asset asset;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final look = LookTheme.of(context);
    final gain = asset.gain;
    final paid = asset.purchaseValue ?? 0;
    final percent = paid > 0 && gain != null ? ' (${(gain.abs() * 100 / paid).toStringAsFixed(1)}%)' : '';
    return ListTile(
      leading: const Icon(Icons.diamond_outlined),
      title: Text(asset.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text([
            if (asset.coinCount case final n? when coinLabel(asset.coinWeight!, n) != asset.name)
              coinLabel(asset.coinWeight!, n)
            else
              assetTypeNames[asset.type] ?? asset.type,
            if (asset.isWeighed) ...[tr('{0} جم', [plainNumber(asset.weight!)]), purityLabel(asset.purity!)],
            ?asset.dealer,
          ].join(' • ')),
          if (gain != null)
            Text(
              gain < 0
                  ? tr('خسارة {0}', ['${s.fmt(-gain)}$percent'])
                  : tr('مكسب {0}', ['${s.fmt(gain)}$percent']),
              style: TextStyle(color: look.amount(gain, look.positive)),
            ),
        ],
      ),
      trailing: Text(s.fmt(asset.currentValue), style: TextStyle(color: look.amount(asset.currentValue))),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// كارت سعر الجرام لكل عيار عند المستخدم، ومصدره ووقته.
class MetalPricesCard extends StatefulWidget {
  const MetalPricesCard({super.key, required this.assets, required this.onChanged});
  final List<Asset> assets;

  /// بعد أي تغيير في الأسعار (قيمة السبايك اتغيرت).
  final Future<void> Function() onChanged;

  @override
  State<MetalPricesCard> createState() => _MetalPricesCardState();
}

class _MetalPricesCardState extends State<MetalPricesCard> {
  bool _busy = false;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await context.read<AppState>().refreshMetalPrices(force: true);
      await widget.onChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(tr('معرفناش نجيب السعر الجديد. جرّب تاني أو اكتبه بنفسك.'))));
  }

  Future<void> _edit(MetalKey key, MetalPrice? price) async {
    final s = context.read<AppState>();
    final c = TextEditingController(text: price?.value == null ? '' : plainNumber(price!.value!));
    // (سعر جديد) أو (null = ارجع لسعر النت). إلغاء الحوار بيرجع null من غير record.
    final result = await showDialog<(int?,)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${assetTypeNames[key.metal]} ${purityLabel(key.purity)}'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('سعر الجرام'), helperText: tr('السعر اللي التاجر يشتري بيه منك'), helperMaxLines: 2),
        ),
        actions: [
          if (price?.isManual ?? false)
            TextButton(onPressed: () => Navigator.pop(ctx, (null,)), child: Text(tr('ارجع للسعر التلقائي'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء'))),
          FilledButton(
            onPressed: () {
              final v = Money.parse(c.text);
              if (v != null && v > 0) Navigator.pop(ctx, (v,));
            },
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
    if (result == null) return;
    await s.run((r) => r.setManualMetalPrice(s.settings.currencyCode, key, result.$1));
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final keys = {
      for (final a in widget.assets)
        if (a.isWeighed) (metal: a.type, purity: a.purity!),
    }.toList()
      ..sort((a, b) => a.metal == b.metal ? b.purity.compareTo(a.purity) : a.metal.compareTo(b.metal));
    if (keys.isEmpty) return const SizedBox.shrink();
    final small = Theme.of(context).textTheme.bodySmall;
    final auto = {for (final k in keys) if (s.metalPrices[k] case final p? when !p.isManual && p.auto != null) k.metal};
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              dense: true,
              title: Text(tr('سعر الجرام النهارده'), style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(tr('سعر البيع للتاجر، من غير مصنعية')),
              trailing: !s.hasLiveMetalPrices
                  ? null
                  : IconButton(
                      tooltip: tr('تحديث الأسعار'),
                      onPressed: _busy ? null : _refresh,
                      icon: _busy
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh),
                    ),
            ),
            for (final k in keys)
              ListTile(
                dense: true,
                title: Text('${assetTypeNames[k.metal]} ${purityLabel(k.purity)}'),
                subtitle: Text(_status(s.metalPrices[k])),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (s.metalPrices[k]?.value case final v?) Text(s.fmt(v)),
                  const SizedBox(width: 8),
                  const Icon(Icons.edit_outlined, size: 18),
                ]),
                onTap: () => _edit(k, s.metalPrices[k]),
              ),
            if (auto.contains('gold'))
              _SourceLink(tr('سعر الذهب: السوق المصري. المصدر: جراماتي (gramaty.app)'), 'https://gramaty.app/prices', small),
            if (auto.contains('silver'))
              _SourceLink(tr('سعر الفضة: تقدير من السعر العالمي والدولار. المصدر: xaus.com'), 'https://xaus.com', small),
          ],
        ),
      ),
    );
  }

  String _status(MetalPrice? p) {
    if (p?.value == null) return tr('اضغط واكتب السعر');
    if (p!.isManual) return tr('سعر كتبته بنفسك');
    return tr('آخر تحديث {0}', [DateFormat('d MMM، h:mm a', lc).format(p.asOf!.toLocal())]);
  }
}

class _SourceLink extends StatelessWidget {
  const _SourceLink(this.text, this.url, this.style);
  final String text;
  final String url;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(text, style: style?.copyWith(decoration: TextDecoration.underline)),
        ),
      );
}

/// تأكيد مسح ذهب أو فضة. null = إلغاء، true = امسح ورجّع تمن الشراء للحساب، false = امسح بس.
Future<bool?> confirmDeleteMetal(BuildContext context, Asset a) {
  final paid = a.paidAccountId != null;
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('مسح {0}؟', [a.name])),
      content: !paid
          ? null
          : Text(tr('اتدفع فيه {0} من {1}. ترجّع المبلغ للحساب؟',
              [ctx.read<AppState>().fmt(a.purchaseValue ?? 0), a.paidAccountName ?? ''])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء'))),
        if (paid) TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('امسح بس'))),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, paid), child: Text(paid ? tr('امسح ورجّع المبلغ') : tr('حذف'))),
      ],
    ),
  );
}

/// نموذج إضافة أو تعديل ذهب أو فضة. يرجع true لو اتحفظ.
Future<bool> showMetalForm(BuildContext context, {required String type, Asset? asset}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MetalForm(type, asset),
    ) ??
    false;

class _MetalForm extends StatefulWidget {
  const _MetalForm(this.type, this.asset);
  final String type;
  final Asset? asset;

  @override
  State<_MetalForm> createState() => _MetalFormState();
}

class _MetalFormState extends State<_MetalForm> {
  late final _name = TextEditingController(text: _customName(widget.asset));

  /// الاسم اللي المستخدم كتبه. الاسم التلقائي بيتساب فاضي عشان يتغير مع العدد أو الوزن.
  static String? _customName(Asset? a) =>
      a == null || a.name == _autoName(a.type, a.weight, a.coinWeight) ? null : a.name;

  late final _weight = _numberField(widget.asset?.weight);
  late final _purchase = _numberField(widget.asset?.purchaseValue);
  late final _value = _numberField(widget.asset?.currentValue);
  final _gram = TextEditingController();
  final _dealerName = TextEditingController();
  late final _extra = _numberField(widget.asset?.extraPerGram == 0 ? null : widget.asset?.extraPerGram);

  /// الشركة المختارة: null = سعر السوق من غير شركة، و[_otherDealer] = المستخدم بيكتب اسمها.
  late String? _dealer = widget.asset?.dealer;
  static const _otherDealer = '';

  /// شركات كتبها المستخدم في سبايك تانية، وآخر فرق سعر لكل واحدة.
  Map<String, int> _ownDealers = {};
  late int _purity = widget.asset?.purity ?? metalPurities[widget.type]!.first;
  /// الحساب اللي سعر الشراء بيتخصم منه، وتاريخ الخصم.
  late int? _paidFrom = widget.asset?.paidAccountId;
  late DateTime _paidOn = widget.asset?.paidOn ?? DateTime.now();

  bool _saving = false;
  bool _loadingPrice = false;
  String? _error;

  TextEditingController _numberField(int? minor) =>
      TextEditingController(text: minor == null ? '' : plainNumber(minor));

  /// وزن العملة لو المستخدم بيسجل جنيهات ذهب، أو null للسبيكة.
  late int? _coin = widget.asset?.coinWeight;
  late final _count = TextEditingController(text: '${widget.asset?.coinCount ?? 1}');

  /// الجنيهات الذهب كلها عيار 21.
  MetalKey get _key => (metal: widget.type, purity: _coin == null ? _purity : 21);

  bool get _hasWeight => _coin != null || _weight.text.trim().isNotEmpty;

  /// عدد الجنيهات، أو null لو مش رقم صحيح أكبر من صفر.
  int? get _countValue {
    final v = Money.parse(_count.text);
    return v == null || v == 0 || v % Money.scale != 0 ? null : v ~/ Money.scale;
  }

  /// الوزن الكلي ×1000، أو null لو مش صحيح.
  int? get _weightValue {
    if (_coin case final coin?) return _countValue == null ? null : _countValue! * coin;
    return Money.parse(_weight.text);
  }

  @override
  void initState() {
    super.initState();
    _loadPrice();
    _loadOwnDealers();
  }

  Future<void> _loadOwnDealers() async {
    final assets = await context.read<AppState>().repo.getAssets();
    if (!mounted) return;
    setState(() => _ownDealers = {
          for (final a in assets)
            if (a.type == widget.type && a.dealer != null && !bullionDealers.containsKey(a.dealer)) a.dealer!: a.extraPerGram,
        });
  }

  /// يملا فرق السعر المعلن للشركة لما الشركة أو الوزن أو العيار يتغير. المستخدم يقدر يعدّله بعدها.
  void _fillExtra() {
    final d = _dealer;
    if (d == null) return _extra.clear();
    if (d == _otherDealer) return;
    final known = _coin == null ? knownCashback(d, _key, _weightValue) : knownCoinCashback(d, _coin!);
    final v = known ?? _ownDealers[d];
    _extra.text = v == null || v == 0 ? '' : plainNumber(v);
  }

  /// فرق السعر، ممكن بالسالب. null لو مش رقم.
  int? get _extraValue {
    final t = _extra.text.trim();
    if (t.isEmpty || _dealer == null) return 0;
    final v = Money.parse(t.replaceFirst(RegExp('^[-−]'), ''));
    return v == null ? null : (RegExp('^[-−]').hasMatch(t) ? -v : v);
  }

  Future<void> _loadPrice() async {
    _loadingPrice = true;
    try {
      await context.read<AppState>().refreshMetalPrices(metals: {widget.type});
    } catch (_) {
      // من غير سعر: المستخدم يكتبه بنفسه.
    } finally {
      if (mounted) setState(() => _loadingPrice = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _weight, _purchase, _value, _gram, _dealerName, _extra, _count]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final s = context.read<AppState>();
    final hasWeight = _hasWeight;
    final weight = hasWeight ? _weightValue : null;
    final hasPurchase = _purchase.text.trim().isNotEmpty;
    final purchase = hasPurchase ? Money.parse(_purchase.text) : null;
    final known = s.metalPrices[_key]?.value;
    final gram = hasWeight && known == null ? Money.parse(_gram.text) : null;
    final value = hasWeight ? 0 : Money.parse(_value.text);
    final extra = _extraValue;
    final dealer = _dealer == _otherDealer ? _dealerName.text.trim() : _dealer;
    String? error;
    if (hasWeight && (weight == null || weight == 0)) {
      error = _coin == null ? tr('اكتب الوزن بالجرام، زي 10 أو 2.5') : tr('اكتب عدد الجنيهات، زي 1 أو 3');
    } else if (hasPurchase && purchase == null) {
      error = tr('سعر الشراء مش رقم صحيح');
    } else if (_paidFrom != null && (purchase ?? 0) == 0) {
      error = tr('اكتب إجمالي سعر الشراء عشان نخصمه من الحساب');
    } else if (dealer != null && dealer.isEmpty) {
      error = tr('اكتب اسم الشركة أو التاجر');
    } else if (extra == null) {
      error = tr('فرق السعر مش رقم صحيح');
    } else if (hasWeight && known == null && (gram == null || gram == 0)) {
      error = tr('اكتب سعر الجرام النهارده');
    } else if (value == null) {
      error = tr('اكتب الوزن، أو القيمة الحالية لو مش عارفه');
    }
    if (error != null) return setState(() => _error = error);

    setState(() => _saving = true);
    final currency = s.settings.currencyCode;
    final typed = _name.text.trim();
    final name = typed.isNotEmpty ? typed : _autoName(widget.type, weight, _coin);
    try {
      await s.run((r) async {
        if (gram != null) await r.setManualMetalPrice(currency, _key, gram);
        await r.saveMetalAsset(
          id: widget.asset?.id,
          name: name,
          type: widget.type,
          currency: currency,
          weight: weight,
          purity: _key.purity,
          coinWeight: _coin,
          purchaseValue: purchase,
          currentValue: value!,
          dealer: dealer,
          extraPerGram: extra!,
          paidAccountId: _paidFrom,
          paidOn: _paidOn,
        );
      });
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// "اتدفع من حساب": الحساب وتاريخ الشراء والرصيد بعده.
  List<Widget> _paidFromFields(AppState s) {
    final old = widget.asset;
    final account = _paidFrom;
    final purchase = Money.parse(_purchase.text) ?? 0;
    // الرصيد الحالي مخصوم منه السعر القديم لو بنعدّل نفس الشراء.
    final refund = old != null && old.paidAccountId == account ? old.purchaseValue ?? 0 : 0;
    final after = account == null || s.accountById(account) == null ? null : s.balanceOf(account) + refund - purchase;
    return [
      DropdownButtonFormField<int?>(
        key: const ValueKey('paidFrom'),
        initialValue: account,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr('اتدفع من حساب (اختياري)'),
          helperText: after == null
              ? tr('زي تطبيق الاستثمار. المبلغ بيتخصم من رصيده من غير ما يتحسب مصروف')
              : tr('الرصيد بعد الشراء: {0}', [s.fmt(after)]),
          helperMaxLines: 2,
          helperStyle: after != null && after < 0 ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem(value: null, child: Text(tr('شراء قديم (من غير خصم)'))),
          for (final a in s.accounts) DropdownMenuItem(value: a.id, child: Text(a.name)),
          // حساب مخفي: يفضل ظاهر هنا عشان الخصم القديم ميضيعش مع التعديل.
          if (old?.paidAccountId case final id? when s.accountById(id) == null)
            DropdownMenuItem(value: id, child: Text(old!.paidAccountName ?? '')),
        ],
        onChanged: (v) => setState(() {
          _paidFrom = v;
          _error = null;
        }),
      ),
      if (account != null)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(DateFormat('EEEE d MMMM yyyy', lc).format(_paidOn)),
          subtitle: Text(tr('تاريخ الشراء')),
          trailing: const Icon(Icons.edit_calendar_outlined),
          onTap: () async {
            final d = await showDatePicker(
                context: context, initialDate: _paidOn, firstDate: DateTime(2000), lastDate: DateTime(2100));
            if (d != null && mounted) setState(() => _paidOn = d);
          },
        ),
      const SizedBox(height: 12),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final weight = _weightValue;
    final hasWeight = _hasWeight;
    final market = s.metalPrices[_key]?.value;
    final price = market == null ? null : math.max(market + (_extraValue ?? 0), 0);
    const gap = SizedBox(height: 12);
    Widget number(TextEditingController c, String label, {String? helper, VoidCallback? onChanged}) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {
            _error = null;
            onChanged?.call();
          }),
          decoration: InputDecoration(
              labelText: label, helperText: helper, helperMaxLines: 2, border: const OutlineInputBorder()),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(assetTypeNames[widget.type]!, style: Theme.of(context).textTheme.titleLarge),
            gap,
            if (widget.type == 'gold') ...[
              DropdownButtonFormField<int?>(
                initialValue: _coin,
                decoration: InputDecoration(labelText: tr('النوع'), border: const OutlineInputBorder()),
                items: [
                  DropdownMenuItem(value: null, child: Text(tr('سبيكة أو مشغولات'))),
                  for (final e in goldCoinNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() {
                  _coin = v;
                  _error = null;
                  _fillExtra();
                }),
              ),
              gap,
            ],
            TextField(
              controller: _name,
              decoration: InputDecoration(
                  labelText: tr('الاسم (اختياري)'), hintText: tr('مثال: سبيكة Gold Era'), border: const OutlineInputBorder()),
            ),
            gap,
            if (_coin != null)
              number(_count, tr('العدد'),
                  helper: weight == null ? null : tr('عيار 21، الوزن {0} جم', [plainNumber(weight)]))
            else ...[
              number(_weight, tr('الوزن بالجرام'), onChanged: _fillExtra),
              gap,
              DropdownButtonFormField<int>(
                initialValue: _purity,
                decoration: InputDecoration(labelText: tr('العيار'), border: const OutlineInputBorder()),
                items: [
                  for (final p in {...metalPurities[widget.type]!, _purity})
                    DropdownMenuItem(value: p, child: Text(purityLabel(p))),
                ],
                onChanged: (v) => setState(() {
                  _purity = v!;
                  _fillExtra();
                }),
              ),
            ],
            gap,
            DropdownButtonFormField<String?>(
              // المفتاح يعيد بناء القايمة لما شركات المستخدم تتحمّل.
              key: ValueKey(_ownDealers.length),
              initialValue: _dealer,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('الشركة'), border: const OutlineInputBorder()),
              items: [
                DropdownMenuItem(value: null, child: Text(tr('من غير شركة (سعر السوق)'))),
                DropdownMenuItem(value: _otherDealer, child: Text(tr('شركة أو تاجر تاني...'))),
                for (final d in {..._ownDealers.keys, ?widget.asset?.dealer, ...bullionDealers.keys})
                  DropdownMenuItem(value: d, child: Text(d)),
              ],
              onChanged: (v) => setState(() {
                _dealer = v;
                _extra.clear();
                _fillExtra();
              }),
            ),
            gap,
            if (_dealer == _otherDealer) ...[
              TextField(
                controller: _dealerName,
                decoration: InputDecoration(labelText: tr('اسم الشركة أو التاجر'), border: const OutlineInputBorder()),
              ),
              gap,
            ],
            if (_dealer != null && hasWeight) ...[
              TextField(
                controller: _extra,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: tr('الكاش باك للجرام'),
                  helperText: tr('اللي بيدفعه فوق سعر السوق لو الغلاف مقفول. لو بيدفع أقل من السوق اكتبه بالسالب، زي -20'),
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              gap,
            ],
            number(_purchase, tr('إجمالي سعر الشراء (اختياري)'), helper: tr('كل اللي دفعته بالمصنعية، عشان نحسب المكسب أو الخسارة')),
            gap,
            ..._paidFromFields(s),
            if (!hasWeight)
              number(_value, tr('القيمة الحالية'), helper: tr('بس لو مش عارف الوزن. لو كتبت الوزن هنحسبها لك'))
            else if (price != null)
              Text(
                weight == null
                    ? tr('سعر الجرام {0}', [s.fmt(price)])
                    : tr('سعر الجرام {0}، والقيمة {1}', [s.fmt(price), s.fmt((weight * price / 1000).round())]),
                style: const TextStyle(fontWeight: FontWeight.w600),
              )
            else if (_loadingPrice)
              const LinearProgressIndicator()
            else
              number(_gram, tr('سعر الجرام النهارده'), helper: tr('السعر اللي التاجر يشتري بيه منك')),
            if (_error != null) ...[
              gap,
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            gap,
            FilledButton(onPressed: _saving ? null : _save, child: Text(tr('حفظ'))),
          ],
        ),
      ),
    );
  }
}
