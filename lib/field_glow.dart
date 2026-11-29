import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'notify_store.dart';
import 'theme.dart';

/// Отметка для полей, у которых подсветка уже своя (например, поле сообщения в чате).
/// Общая подсветка такие поля пропускает.
class NoFieldGlow extends StatelessWidget {
  const NoFieldGlow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Общая зелёная подсветка для всех текстовых полей приложения: при вводе поле
/// светится поверх экрана, в фирменном зелёном цвете. Ничего не нужно вешать на каждое поле.
class FieldGlow {
  FieldGlow._();

  static final ValueNotifier<Element?> _active = ValueNotifier<Element?>(null);
  static bool _installed = false;

  /// Вызывается из билдера приложения; сама подождёт, пока появится навигатор.
  static void install() {
    if (_installed) return;
    final overlay = appNavigatorKey.currentState?.overlay;
    if (overlay == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => install());
      return;
    }
    _installed = true;
    overlay.insert(OverlayEntry(builder: (_) => const _GlowLayer()));
    FocusManager.instance.addListener(_onFocusChanged);
  }

  static void _onFocusChanged() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    Element? field;
    var skip = false;
    if (ctx != null) {
      ctx.visitAncestorElements((e) {
        if (e.widget is NoFieldGlow) skip = true;
        if (field == null && e.widget is InputDecorator) field = e;
        return true;
      });
    }
    _active.value = skip ? null : field;
  }
}

class _GlowLayer extends StatefulWidget {
  const _GlowLayer();

  @override
  State<_GlowLayer> createState() => _GlowLayerState();
}

class _GlowLayerState extends State<_GlowLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Element?>(
      valueListenable: FieldGlow._active,
      builder: (_, field, __) {
        if (field == null) return const SizedBox.shrink();
        return AnimatedBuilder(
          animation: _c,
          builder: (context, __) {
            final rect = _rectOf(context, field);
            if (rect == null) return const SizedBox.shrink();
            final p = Curves.easeInOut.transform(_c.value);
            return Positioned.fromRect(
              rect: rect.inflate(2),
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.5 + 0.4 * p),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.18 + 0.22 * p),
                        blurRadius: 12 + 8 * p,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Положение поля относительно оверлея; пересчитывается каждый кадр, поэтому следует за прокруткой.
  Rect? _rectOf(BuildContext context, Element field) {
    if (!field.mounted) return null;
    final overlayBox = appNavigatorKey.currentState?.overlay?.context.findRenderObject();
    final box = field.renderObject;
    if (overlayBox is! RenderBox || !overlayBox.hasSize) return null;
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    return topLeft & box.size;
  }
}
