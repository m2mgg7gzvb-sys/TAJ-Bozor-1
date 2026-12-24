import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Общая сила размытия для всего стекла: 20% от прежней (было 26).
const double kGlassBlur = 5;

/// Стекло нижнего меню: тот же стиль, что и у окон (по образцу).
class FrostedGlass extends StatelessWidget {
  const FrostedGlass({
    super.key,
    required this.child,
    this.radius = 26,
    this.height,
    this.padding,
  });

  final Widget child;
  final double radius;
  final double? height;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => GlassWindow(
        radius: radius,
        height: height,
        padding: padding,
        child: child,
      );
}

/// Стекло-окно по образцу: полупрозрачная заливка 10%, размытие 20px, тонкий блик сверху и слева,
/// мягкая тень снизу. Используется для всех окон и диалогов.
class GlassWindow extends StatelessWidget {
  const GlassWindow({
    super.key,
    required this.child,
    this.radius = 26,
    this.height,
    this.padding,
    this.tint,
  });

  final Widget child;
  final double radius;
  final double? height;
  final EdgeInsetsGeometry? padding;
  /// Цвет заливки; по умолчанию почти прозрачный белый.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return Container(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Тень рисуется только снаружи окна: иначе она просвечивала сквозь
          // полупрозрачную заливку и давала мутное серое облако внутри.
          Positioned.fill(
            child: ClipPath(
              clipper: _OutsideRRectClipper(radius),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: br,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x80000000),
                      blurRadius: 50,
                      spreadRadius: -12,
                      offset: Offset(0, 25),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ClipRRect(
            borderRadius: br,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: br,
                  color: tint ?? Colors.white.withValues(alpha: 0.10),
                ),
                // Светлая рамка рисуется плавным градиентом по контуру, а не разными сторонами
                // Border: на скруглённых концах стороны стыковались и давали белые пятна.
                child: CustomPaint(
                  foregroundPainter: _GlassRimPainter(radius),
                  child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Обрезка по области вне скруглённого прямоугольника (для тени окна).
class _OutsideRRectClipper extends CustomClipper<Path> {
  _OutsideRRectClipper(this.radius);

  final double radius;

  @override
  Path getClip(Size size) {
    // Большой прямоугольник, а не размер окна: иначе размытая тень обрезалась по углам.
    final full = Path()..addRect(Rect.fromLTRB(-1000, -1000, size.width + 1000, size.height + 1000));
    final inner = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    return Path.combine(PathOperation.difference, full, inner);
  }

  @override
  bool shouldReclip(_OutsideRRectClipper oldClipper) => oldClipper.radius != radius;
}

/// Рамка стекла: тонкая линия с плавным переходом от светлого сверху-слева к приглушённому снизу-справа.
class _GlassRimPainter extends CustomPainter {
  _GlassRimPainter(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.5),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x80FFFFFF), Color(0x40FFFFFF)],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GlassRimPainter oldDelegate) => oldDelegate.radius != radius;
}
