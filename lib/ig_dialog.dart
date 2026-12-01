import 'package:flutter/material.dart';

import 'frosted_glass.dart';
import 'theme.dart';

/// Окно в стиле Instagram: заголовок и текст по центру, кнопки в столбик на всю ширину
/// с тонкими разделителями. Параметры те же, что у AlertDialog, поэтому замена простая.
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
          for (var i = 0; i < acts.length; i++) ...[
            // Кнопки по центру, вдвое уже окна, высотой 28, со скруглением; текст белый
            Center(
              child: FractionallySizedBox(
                widthFactor: 0.5,
                child: SizedBox(
                  height: 28,
                  child: TextButtonTheme(
                    data: TextButtonThemeData(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    child: acts[i],
                  ),
                ),
              ),
            ),
          ],
          if (acts.isEmpty) const SizedBox(height: 8),
        ],
        ),
      ),
    );
  }
}
