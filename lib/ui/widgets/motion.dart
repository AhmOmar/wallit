import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../state/app_state.dart';
import '../../l10n/l10n.dart';
import '../look_theme.dart';

/// دخول هادي: العنصر بيطلع من تحت ورا اللي قبله حسب [index]. بيتشغل مرة واحدة أول ما يظهر.
class Rise extends StatelessWidget {
  const Rise({super.key, this.index = 0, this.enabled = true, required this.child});
  final int index;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled || index > 9 || MediaQuery.disableAnimationsOf(context)) return child;
    final total = 380 + index * 45;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(index * 45 / total, 1, curve: Curves.easeOutCubic),
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}

/// بيختفي بهدوء وهو داخل تحت الرأس الثابت (ارتفاعه [header]) في أعلى القائمة.
class FadeUnder extends SingleChildRenderObjectWidget {
  const FadeUnder({super.key, required this.header, required super.child});
  final double header;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFadeUnder(Scrollable.of(context).position, header);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderFadeUnder)
    ..position = Scrollable.of(context).position
    ..header = header;
}

class _RenderFadeUnder extends RenderProxyBox {
  _RenderFadeUnder(this._position, this._header);

  ScrollPosition _position;
  set position(ScrollPosition v) {
    if (identical(v, _position)) return;
    if (attached) _position.removeListener(markNeedsPaint);
    _position = v;
    if (attached) _position.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  double _header;
  set header(double v) {
    if (v == _header) return;
    _header = v;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _position.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  /// الجزء الظاهر من العنصر تحت الرأس الثابت: 1 ظاهر كله، 0 مستخبي.
  double get _visible {
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (viewport == null || size.height == 0) return 1;
    final top = localToGlobal(Offset.zero, ancestor: viewport).dy;
    // بيختفي كله لما أكتر من نصه يبقى تحت الرأس، عشان كلامه ميركبش على كلام الرأس.
    return (1 - (_header - top) / (size.height * 0.6)).clamp(0.0, 1.0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final v = _visible;
    if (v == 0) return;
    if (v == 1) return super.paint(context, offset);
    context.pushOpacity(offset, (v * 255).round(), super.paint);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      _visible > 0.4 && super.hitTest(result, position: position);
}

/// سحب الصف بيظهر زرارين تعديل وحذف. صف واحد بس يفضل مفتوح.
class SwipeActions extends StatefulWidget {
  const SwipeActions({super.key, required this.onEdit, required this.onDelete, required this.child, this.radius = 20});
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Widget child;
  final double radius;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions> with SingleTickerProviderStateMixin {
  static const _width = 128.0;
  static final _open = ValueNotifier<Object?>(null);
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));

  @override
  void initState() {
    super.initState();
    _open.addListener(_onOtherOpened);
  }

  @override
  void dispose() {
    _open.removeListener(_onOtherOpened);
    _c.dispose();
    super.dispose();
  }

  void _onOtherOpened() {
    if (_open.value != this && _c.value > 0) _c.animateTo(0, curve: Curves.easeOutCubic);
  }

  void _close() => _c.animateTo(0, curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    // العربي: السحب لليمين والزراير على الشمال. الإنجليزي بالعكس.
    final dir = Directionality.of(context) == TextDirection.rtl ? 1.0 : -1.0;
    Widget action(String label, IconData icon, Color color, VoidCallback onTap) => Expanded(
          child: Material(
            color: color,
            child: Tooltip(
              message: label,
              child: InkWell(
                onTap: () {
                  _close();
                  onTap();
                },
                child: Center(child: Icon(icon, color: Colors.white, size: 22)),
              ),
            ),
          ),
        );
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: tr('تعديل')): widget.onEdit,
        CustomSemanticsAction(label: tr('حذف')): widget.onDelete,
      },
      child: GestureDetector(
        onHorizontalDragStart: (_) => _open.value = this,
        onHorizontalDragUpdate: (d) => _c.value += d.primaryDelta! * dir / _width,
        onHorizontalDragEnd: (d) {
          final v = (d.primaryVelocity ?? 0) * dir;
          _c.animateTo(v > 300 || (v > -300 && _c.value > 0.45) ? 1 : 0, curve: Curves.easeOutCubic);
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.radius),
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) => Stack(
              children: [
                if (_c.value > 0)
                  PositionedDirectional(
                    end: 0,
                    top: 0,
                    bottom: 0,
                    width: _width * _c.value,
                    child: Row(
                      children: [
                        action(tr('تعديل'), Icons.edit_outlined, LookTheme.of(context).palette.hero, widget.onEdit),
                        action(tr('حذف'), Icons.delete_outline, const Color(0xFFC01C42), widget.onDelete),
                      ],
                    ),
                  ),
                Transform.translate(offset: Offset(_width * _c.value * dir, 0), child: child),
              ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// شريط نسبة بيكبر لحد قيمته.
class GrowBar extends StatelessWidget {
  const GrowBar({super.key, required this.ratio, required this.color, this.height = 6});
  final double ratio;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: LinearProgressIndicator(
            value: v,
            minHeight: height,
            color: color,
            backgroundColor: color.withValues(alpha: 0.16),
          ),
        ),
      );
}

/// مكان البيانات وهي بتتحمّل.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key});

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.45).animate(_c),
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            for (var i = 0; i < 6; i++)
              Container(
                height: 66,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
          ],
        ),
      );
}

/// مبلغ برقم كبير وعلامة العملة صغيرة جنبه، ومن غير كسور لو المبلغ صحيح.
class MoneyText extends StatelessWidget {
  const MoneyText(this.minor, {super.key, this.size = 16, this.color, this.sign});
  final int minor;
  final double size;
  final Color? color;

  /// علامة قبل المبلغ بدل علامته الأصلية.
  final String? sign;

  @override
  Widget build(BuildContext context) {
    final code = context.select<AppState, String>((s) => s.settings.currencyCode);
    final symbol = Currencies.byCode(code).symbol;
    final full = Money.format(minor, code, sign: sign);
    final number = full.replaceAll(RegExp('[\u2066\u2069\u00A0]'), '').replaceFirst(symbol, '').replaceFirst(RegExp(r'\.0+$'), '');
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: '$symbol ', style: TextStyle(fontSize: size * 0.68, fontWeight: FontWeight.w500)),
          TextSpan(text: number),
        ]),
        textDirection: TextDirection.ltr,
        semanticsLabel: full,
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
