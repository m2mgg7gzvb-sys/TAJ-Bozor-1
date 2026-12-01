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
  });

  final Widget child;
  final double radius;
  final double? height;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return Container(
      height: height,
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
      child: ClipRRect(
        borderRadius: br,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: br,
              color: Colors.white.withValues(alpha: 0.10),
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.5), width: 1),
                left: BorderSide(color: Colors.white.withValues(alpha: 0.5), width: 1),
                right: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1),
                bottom: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
