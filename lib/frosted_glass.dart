import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Общая сила размытия для всего стекла: 20% от прежней (было 26).
const double kGlassBlur = 5;

/// Стекло как на iPhone: размытие того, что под ним, полупрозрачный белый и тонкий светлый край.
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
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: br,
        boxShadow: [
          BoxShadow(color: const Color(0xFF0B3B2E).withValues(alpha: 0.14), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: br,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: kGlassBlur, sigmaY: kGlassBlur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: br,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: darkMode.value
                    ? [
                        AppColors.surface.withValues(alpha: 0.32),
                        AppColors.surface.withValues(alpha: 0.14),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.42),
                        Colors.white.withValues(alpha: 0.18),
                      ],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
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
