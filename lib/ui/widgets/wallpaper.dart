import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../look_theme.dart';

/// خلفية التطبيق: لون مع إضاءة ناعمة أو تدرج أو موجات أو صورة المستخدم.
class Wallpaper extends StatelessWidget {
  const Wallpaper({super.key, required this.child, this.theme});
  final Widget child;

  /// لعرض شكل غير الحالي (شاشة اختيار المظهر).
  final LookTheme? theme;

  @override
  Widget build(BuildContext context) {
    final t = theme ?? LookTheme.of(context);
    final photo = t.shape == LookShape.photo ? t.photo : null;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: photo == null
                ? CustomPaint(painter: _WallPainter(t))
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: t.base,
                      image: DecorationImage(image: MemoryImage(photo), fit: BoxFit.cover),
                    ),
                    // طبقة من لون الخلفية فوق الصورة عشان الكلام يفضل مقروء.
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [t.base.withValues(alpha: 0.66), t.base.withValues(alpha: 0.82)],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        child,
      ],
    );
  }
}

class _WallPainter extends CustomPainter {
  const _WallPainter(this.t);
  final LookTheme t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = t.base);
    switch (t.shape) {
      case LookShape.gradient:
        canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [t.glowA, t.base],
              stops: const [0, 0.68],
            ).createShader(rect),
        );
      case LookShape.waves:
        _wave(canvas, size, [0.32, 0.20, 0.27], t.glowB.withValues(alpha: 0.6));
        _wave(canvas, size, [0.20, 0.29, 0.13], t.glowA.withValues(alpha: 0.9));
        _wave(canvas, size, [0.83, 0.94, 0.86], t.glowB.withValues(alpha: 0.7), bottom: true);
      case LookShape.glow || LookShape.photo:
        _glow(canvas, size, const Offset(0.95, 0.92), 0.8, 0.30, t.glowA.withValues(alpha: 0.5));
        _glow(canvas, size, const Offset(0.10, 0.12), 1.1, 0.46, t.glowA);
        _glow(canvas, size, const Offset(0.88, 0.04), 0.9, 0.38, t.glowB);
    }
  }

  void _glow(Canvas canvas, Size size, Offset center, double rx, double ry, Color color) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(center.dx * size.width, center.dy * size.height)
      ..scale(rx * size.width, ry * size.height);
    const unit = Rect.fromLTRB(-1, -1, 1, 1);
    canvas
      ..drawRect(unit, Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(unit))
      ..restore();
  }

  /// موجة على عرض الشاشة ارتفاعاتها [h] (نسبة من الطول) عند البداية والنص والنهاية.
  void _wave(Canvas canvas, Size size, List<double> h, Color color, {bool bottom = false}) {
    final edge = bottom ? size.height : 0.0;
    final path = Path()
      ..moveTo(0, edge)
      ..lineTo(0, h[0] * size.height)
      ..cubicTo(size.width * 0.25, h[0] * size.height, size.width * 0.25, h[1] * size.height, size.width * 0.5, h[1] * size.height)
      ..cubicTo(size.width * 0.75, h[1] * size.height, size.width * 0.75, h[2] * size.height, size.width, h[2] * size.height)
      ..lineTo(size.width, edge)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WallPainter old) => old.t != t;
}

/// نفس حركة الانتقال العادية، بس كل صفحة وراها الخلفية بتاعتها عشان الصفحات متظهرش من تحت بعض.
class WallpaperTransitions extends PageTransitionsBuilder {
  const WallpaperTransitions(this.inner);
  final PageTransitionsBuilder inner;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      inner.buildTransitions(route, context, animation, secondaryAnimation, Wallpaper(child: child));
}

/// عداد نص دايرة بيتملي بنسبة [ratio].
class HalfGauge extends StatelessWidget {
  const HalfGauge({super.key, required this.ratio, required this.color, required this.child});
  final double ratio;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => CustomPaint(
          painter: _GaugePainter(v, color, Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
              Directionality.of(context) == TextDirection.rtl),
          child: child,
        ),
        child: SizedBox(width: 230, height: 122, child: child),
      );
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter(this.v, this.color, this.track, this.rtl);
  final double v;
  final Color color;
  final Color track;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: Offset(size.width / 2, size.height), radius: size.width / 2 - 13);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24;
    canvas.drawArc(rect, math.pi, math.pi, false, p..color = track);
    // في العربي بيتملي من اليمين.
    canvas.drawArc(rect, rtl ? 0 : math.pi, (rtl ? -1 : 1) * math.pi * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.v != v || old.color != color || old.track != track || old.rtl != rtl;
}
