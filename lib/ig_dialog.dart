import 'package:flutter/material.dart';

import 'frosted_glass.dart';
import 'theme.dart';

/// Стеклянное окно: заголовок и текст по центру; кнопки в ряд: отмена слева (только рамка), действие справа. Параметры те же, что у AlertDialog, поэтому замена простая.
class IgAlertDialog extends StatelessWidget {
  const IgAlertDialog({super.key, this.title, this.content, this.actions});

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final acts = actions ?? const <Widget>[];
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: GlassWindow(
        radius: 28,
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
              child: DefaultTextStyle(
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
                child: title!,
              ),
            ),
          if (content != null)
            Padding(
              padding: EdgeInsets.fromLTRB(24, title != null ? 4 : 24, 24, 20),
              child: DefaultTextStyle(
                style: TextStyle(color: Colors.white, fontSize: 15, height: 1.35),
                textAlign: TextAlign.center,
                child: content!,
              ),
            ),
          if (acts.length == 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextButtonTheme(
                data: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Colors.white)),
                child: acts[0],
              ),
            ),
          if (acts.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  // Первая кнопка (отмена): только рамка, без заливки
                  for (var i = 0; i < acts.length - 1; i++) ...[
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: TextButtonTheme(
                          data: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Colors.white)),
                          child: acts[i],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  // Последняя кнопка (основное действие) справа, стандартного размера
                  Expanded(
                    child: TextButtonTheme(
                      data: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Colors.white)),
                      child: acts.last,
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(height: acts.isEmpty ? 8 : 16),
        ],
        ),
      ),
    );
  }
}
