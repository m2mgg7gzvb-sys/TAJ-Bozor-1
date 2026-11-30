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
/// Каждая новая буква вспыхивает зелёным свечением под собой.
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

/// Ищет в поддереве поля объект, который рисует текст (RenderEditable).
RenderEditable? _findEditable(RenderObject? node) {
  if (node == null) return null;
  if (node is RenderEditable) return node;
  RenderEditable? found;
  node.visitChildren((child) {
    found ??= _findEditable(child);
  });
  return found;
}

class _GlowLayer extends StatefulWidget {
  const _GlowLayer();

  @override
  State<_GlowLayer> createState() => _GlowLayerState();
}

class _GlowLayerState extends State<_GlowLayer> with TickerProviderStateMixin {
  // Как у поля в чате: градиент по контуру медленно скользит, без затухания
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  /// Вспышка под только что введённой буквой.
  late final AnimationController _flash =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  Element? _lastField;
  int _lastLen = 0;
  Offset? _flashAt;

  @override
  void dispose() {
    _c.dispose();
    _flash.dispose();
    super.dispose();
  }

  /// Если в поле прибавилась буква, запоминаем место каретки и запускаем вспышку.
  void _checkTyping(Element field, RenderObject overlayBox) {
    final re = _findEditable(field.renderObject);
    if (re == null) return;
    final len = re.text?.toPlainText().length ?? 0;
    final isSameField = _lastField == field;
    final grew = isSameField && len > _lastLen;
    _lastField = field;
    _lastLen = len;
    if (!grew) return;
    final sel = re.selection;
    if (sel == null || !sel.isValid || !sel.isCollapsed) return;
    final caret = re.getLocalRectForCaret(TextPosition(offset: sel.baseOffset));
    // Под буквой: чуть левее каретки, у нижнего края строки.
    _flashAt = re.localToGlobal(Offset(caret.left - 6, caret.bottom - 2), ancestor: overlayBox);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _flash.forward(from: 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Element?>(
      valueListenable: FieldGlow._active,
      builder: (_, field, __) {
        if (field == null) {
          _lastField = null;
          return const SizedBox.shrink();
        }
        return AnimatedBuilder(
          animation: Listenable.merge([_c, _flash]),
          builder: (context, __) {
            final overlayBox = appNavigatorKey.currentState?.overlay?.context.findRenderObject();
            final rect = _rectOf(field, overlayBox);
            if (rect == null) return const SizedBox.shrink();
            if (overlayBox != null) _checkTyping(field, overlayBox);
            final f = _flash.value;
            final flashCenter = _flashAt;
            return Positioned.fill(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fromRect(
                    rect: rect.inflate(1),
                    child: IgnorePointer(
                      child: CustomPaint(painter: _ShimmerBorderPainter(_c.value)),
                    ),
                  ),
                  if (f > 0 && f < 1 && flashCenter != null)
                    Positioned.fromRect(
                      rect: Rect.fromCenter(center: flashCenter, width: 22, height: 22),
                      child: IgnorePointer(
                        child: Opacity(
                          // Держится ярко почти до конца и гаснет только в самом конце, без провала посередине
                          opacity: f < 0.6 ? 1.0 : ((1 - f) / 0.4).clamp(0.0, 1.0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  AppColors.primary.withValues(alpha: 0.7),
                                  AppColors.primary.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Положение поля относительно оверлея; пересчитывается каждый кадр, поэтому следует за прокруткой.
  Rect? _rectOf(Element field, RenderObject? overlayBox) {
    if (!field.mounted) return null;
    final box = field.renderObject;
    if (overlayBox is! RenderBox || !overlayBox.hasSize) return null;
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    return topLeft & box.size;
  }
}

/// Контур поля: тонкая зелёная полоса, которая плавно скользит по кругу.
class _ShimmerBorderPainter extends CustomPainter {
  _ShimmerBorderPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final dx = -1.0 + 2 * t;
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14));
    canvas.drawRRect(
      rrect.deflate(0.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = LinearGradient(
          begin: Alignment(dx - 1, 0),
          end: Alignment(dx + 1, 0),
          colors: const [AppColors.primary, Color(0xFF7FE0C0), AppColors.primary],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _ShimmerBorderPainter old) => old.t != t;
}
