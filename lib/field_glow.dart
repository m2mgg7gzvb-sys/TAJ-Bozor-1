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
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);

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
            final p = Curves.easeInOut.transform(_c.value);
            final f = _flash.value;
            final flashCenter = _flashAt;
            return Positioned.fill(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fromRect(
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
                  ),
                  if (f > 0 && f < 1 && flashCenter != null)
                    Positioned.fromRect(
                      rect: Rect.fromCenter(center: flashCenter, width: 56, height: 56),
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: (1 - f).clamp(0.0, 1.0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  AppColors.primary.withValues(alpha: 0.55),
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
