import 'dart:math' as math;

import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

class PieSlice {
  const PieSlice(this.name, this.value, this.color);
  final String name;
  final int value;
  final Color color;
}

/// النسبة من غير كسور، وأي حاجة أقل من نص في المية "<1%" بدل ما تبان صفر.
String piePercent(int value, int total) {
  final f = NumberFormat.percentPattern(lc);
  final r = total == 0 ? 0.0 : value / total;
  return '\u2066${r > 0 && r < 0.005 ? '<${f.format(0.01)}' : f.format(r)}\u2069';
}

/// دايرة كاملة، اسم كل فئة ونسبتها عليها. الشريحة اللي الكلام مش هيدخل جواها
/// بيتكتب اسمها ونسبتها جنبها بخط واصل ليها.
class ExpensePie extends StatelessWidget {
  const ExpensePie({super.key, required this.slices});

  /// مرتبة من الأكبر للأصغر.
  final List<PieSlice> slices;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final s in slices) if (s.value > 0) s];
    if (shown.isEmpty) return const SizedBox.shrink();
    final total = shown.fold(0, (a, s) => a + s.value);
    final theme = Theme.of(context);
    final style = DefaultTextStyle.of(context).style;
    return Semantics(
      label: [for (final s in shown) '${s.name} ${piePercent(s.value, total)}'].join('، '),
      child: LayoutBuilder(builder: (context, box) {
        final layout = PieLayout.compute(
          width: box.maxWidth,
          slices: shown,
          style: style,
          outsideColor: theme.colorScheme.onSurface,
          scaler: MediaQuery.textScalerOf(context),
          direction: Directionality.of(context),
        );
        return CustomPaint(
          size: Size(box.maxWidth, layout.height),
          painter: _PiePainter(layout, theme.colorScheme.onSurfaceVariant),
        );
      }),
    );
  }
}

class PieLabel {
  PieLabel(this.lines, this.rect, {this.leader});
  final List<TextPainter> lines;
  final Rect rect;

  /// الخط من حرف الدايرة للكلام، أو null لو الكلام جوه الشريحة.
  final List<Offset>? leader;
}

/// حساب أماكن الشرايح والكلام، منفصل عن الرسم.
class PieLayout {
  PieLayout._(this.slices, this.height, this.center, this.radius, this.start, this.sweeps, this.labels);
  final List<PieSlice> slices;
  final double height;
  final Offset center;
  final double radius;
  final double start;
  final List<double> sweeps;
  final List<PieLabel> labels;

  static const _maxRadius = 125.0;
  static const _gap = 14.0;

  static PieLayout compute({
    required double width,
    required List<PieSlice> slices,
    required TextStyle style,
    required Color outsideColor,
    required TextScaler scaler,
    required TextDirection direction,
  }) {
    final total = slices.fold(0, (a, s) => a + s.value);
    final sweeps = [for (final s in slices) 2 * math.pi * s.value / total];

    TextPainter text(String t, double size, FontWeight weight, Color color, double maxWidth) => TextPainter(
          text: TextSpan(text: t, style: style.copyWith(fontSize: size, fontWeight: weight, color: color, height: 1.25)),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: math.max(0, maxWidth));

    // أشكال الكلام جوه الشريحة بالترتيب: الخط الأكبر الأول، والاسم في سطر وبعدها في سطرين.
    Iterable<List<TextPainter>> inside(PieSlice s, double radius) sync* {
      final ink = s.color.computeLuminance() > 0.4 ? Colors.black87 : Colors.white;
      final words = s.name.trim().split(RegExp(r'\s+'));
      final half = (words.length / 2).ceil();
      for (final size in const [12.0, 11.0, 10.0]) {
        for (final name in [
          [s.name],
          if (words.length > 1) [words.take(half).join(' '), words.skip(half).join(' ')],
        ]) {
          yield [
            for (final n in name) text(n, size, FontWeight.w600, ink, radius * 0.95),
            text(piePercent(s.value, total), size + 1, FontWeight.w700, ink, radius * 0.95),
          ];
        }
      }
    }

    // الأصغر بيطلع بره واحدة واحدة لحد ما كل اللي فاضل كلامه يدخل جوه شريحته.
    for (var out = 0;; out++) {
      final first = slices.length - out;
      final outSweep = sweeps.skip(first).fold(0.0, (a, b) => a + b);
      // الشرايح الصغيرة في النص الشمال، ولو كتير بتتوزع على الناحيتين.
      final start = out == 0 ? -math.pi / 2 : outSweep / 2 - math.pi;
      final bothSides = outSweep > math.pi * 0.95;
      // عرض الكلام اللي بره على قد أطول اسم، وبحد أقصى عشان الدايرة متصغرش. الاسم الأطول بيتقص والنسبة لأ.
      var need = 0.0;
      final pcts = <int, TextPainter>{};
      for (var i = first; i < slices.length; i++) {
        final pct = pcts[i] = text(piePercent(slices[i].value, total), 11, FontWeight.w700, outsideColor, width);
        final name = text(slices[i].name, 11, FontWeight.w500, outsideColor, width);
        need = math.max(need, name.width + 4 + pct.width);
      }
      final gutter = out == 0 ? 0.0 : math.min(width * (bothSides ? 0.29 : 0.36), need.ceilToDouble() + _gap);
      final radius = math.min(_maxRadius, (width - gutter * (bothSides ? 2 : 1)) / 2);
      // الدايرة والكلام اللي جنبها في نص الكارت مع بعض.
      final cx = width / 2 + (bothSides ? 0 : gutter / 2);

      final mids = <double>[];
      var a = start;
      for (final s in sweeps) {
        mids.add(a + s / 2);
        a += s;
      }

      final insideLabels = <PieLabel>[];
      for (var i = 0; i < first; i++) {
        PieLabel? label;
        for (final lines in inside(slices[i], radius)) {
          final rect = _fitInside(lines, mids[i], sweeps[i], radius);
          if (rect == null) continue;
          label = PieLabel(lines, rect);
          break;
        }
        if (label == null) break;
        insideLabels.add(label);
      }
      if (insideLabels.length < first) continue;

      final outsideLabels = <PieLabel>[];
      for (final left in [true, false]) {
        final side = [
          for (var i = first; i < slices.length; i++)
            if ((!bothSides || math.cos(mids[i]) < 0) == left) i,
        ]..sort((x, y) => math.sin(mids[x]).compareTo(math.sin(mids[y])));
        if (side.isEmpty) continue;
        final names = {
          for (final i in side)
            i: text(slices[i].name, 11, FontWeight.w500, outsideColor, gutter - _gap - 4 - pcts[i]!.width),
        };
        final row = side.fold(0.0, (h, i) => math.max(h, math.max(names[i]!.height, pcts[i]!.height))) + 3;
        // كل اسم قدام شريحته. لو زحمة بيبعد لفوق أو لتحت بس، فالخطوط متعديش على الدايرة.
        final ys = [for (final i in side) radius * math.sin(mids[i])];
        final split = ys.where((y) => y < 0).length;
        final crowded = split > 0 && split < ys.length && ys[split] - ys[split - 1] < row;
        for (var i = split - 1; i >= 0; i--) {
          final limit = i == split - 1 ? (crowded ? -row / 2 : 0.0) : ys[i + 1] - row;
          ys[i] = math.min(ys[i], limit);
        }
        for (var i = split; i < ys.length; i++) {
          final limit = i == split ? (crowded ? row / 2 : 0.0) : ys[i - 1] + row;
          ys[i] = math.max(ys[i], limit);
        }
        final dir = left ? -1.0 : 1.0;
        final edge = dir * (radius + _gap);
        for (final (n, i) in side.indexed) {
          final w = names[i]!.width + 4 + pcts[i]!.width;
          final unit = Offset(math.cos(mids[i]), math.sin(mids[i]));
          outsideLabels.add(PieLabel(
            [names[i]!, pcts[i]!],
            Rect.fromLTWH(left ? edge - w : edge, ys[n] - row / 2, w, row),
            leader: [unit * (radius - 5), unit * (radius + 4), Offset(edge - dir * 3, ys[n])],
          ));
        }
      }
      // الارتفاع بيكبر لو الأسماء اللي بره أطول من الدايرة.
      final top = outsideLabels.fold(-radius, (m, l) => math.min(m, l.rect.top));
      final bottom = outsideLabels.fold(radius, (m, l) => math.max(m, l.rect.bottom));
      final height = bottom - top;
      final center = Offset(cx, -top);
      return PieLayout._(slices, height, center, radius, start, sweeps, [
        for (final l in [...insideLabels, ...outsideLabels])
          PieLabel(l.lines, l.rect.shift(center), leader: l.leader?.map((p) => p + center).toList()),
      ]);
    }
  }

  /// مكان الكلام جوه الشريحة بالنسبة لمركز الدايرة، أو null لو مش هيدخل.
  static Rect? _fitInside(List<TextPainter> lines, double mid, double sweep, double radius) {
    final w = lines.fold(0.0, (m, l) => math.max(m, l.width)) + 4;
    final h = lines.fold(0.0, (m, l) => m + l.height) + 2;
    if (sweep > 2 * math.pi - 0.001) return Rect.fromCenter(center: Offset.zero, width: w, height: h);
    for (final k in const [0.6, 0.65, 0.55, 0.7, 0.5, 0.75, 0.8]) {
      final rect = Rect.fromCenter(center: Offset(math.cos(mid), math.sin(mid)) * (radius * k), width: w, height: h);
      final fits = [rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight].every((c) {
        final d = (c.direction - mid + math.pi) % (2 * math.pi) - math.pi;
        return c.distance <= radius - 3 && d.abs() <= sweep / 2;
      });
      // المركز نفسه جوه المستطيل يعني الكلام معدي على شرايح تانية.
      if (fits && !rect.contains(Offset.zero)) return rect;
    }
    return null;
  }
}

class _PiePainter extends CustomPainter {
  const _PiePainter(this.layout, this.leaderColor);
  final PieLayout layout;
  final Color leaderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final bounds = Rect.fromCircle(center: l.center, radius: l.radius);
    // الفواصل بتتمسح من الدايرة نفسها عشان خلفية الكارت تبان زي ما هي.
    canvas.saveLayer(bounds.inflate(2), Paint());
    var a = l.start;
    for (final (i, s) in l.slices.indexed) {
      canvas.drawArc(bounds, a, l.sweeps[i], true, Paint()..color = s.color);
      a += l.sweeps[i];
    }
    if (l.slices.length > 1) {
      final cut = Paint()
        ..blendMode = BlendMode.clear
        ..strokeWidth = 1.5;
      for (final s in l.sweeps) {
        canvas.drawLine(l.center, l.center + Offset(math.cos(a), math.sin(a)) * (l.radius + 1), cut);
        a += s;
      }
    }
    canvas.restore();

    final line = Paint()
      ..color = leaderColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final label in l.labels) {
      final r = label.rect;
      if (label.leader case final points?) {
        final [name, pct] = label.lines;
        canvas.drawPath(Path()..addPolygon(points, false), line);
        final rtl = name.textDirection == TextDirection.rtl;
        name.paint(canvas, Offset(rtl ? r.right - name.width : r.left, r.center.dy - name.height / 2));
        pct.paint(canvas, Offset(rtl ? r.left : r.right - pct.width, r.center.dy - pct.height / 2));
      } else {
        var y = r.center.dy - label.lines.fold(0.0, (h, t) => h + t.height) / 2;
        for (final t in label.lines) {
          t.paint(canvas, Offset(r.center.dx - t.width / 2, y));
          y += t.height;
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PiePainter old) => old.layout != layout || old.leaderColor != leaderColor;
}
