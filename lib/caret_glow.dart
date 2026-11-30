import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

const _glowCore = Color(0xFF39836F);
const _glowMint = Color(0xFF7FE0C0);

/// Ищет в поддереве поля объект, который рисует текст и каретку (RenderEditable).
RenderEditable? _findEditable(RenderObject? node) {
  if (node == null) return null;
  if (node is RenderEditable) return node;
  RenderEditable? found;
  node.visitChildren((child) {
    found ??= _findEditable(child);
  });
  return found;
}

/// Мягкое изумрудное свечение над текстовым курсором существующего поля.
/// Кладётся в Stack рядом с TextField (поле не заменяется и не перехватывает касания).
/// Позиция каретки берётся из самого поля каждый кадр, поэтому свечение следует за
/// вводом, удалением, вставкой и перемещением курсора. Плавность даёт сглаживание позиции.
class CaretGlow extends StatefulWidget {
  const CaretGlow({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.fieldKey,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Ключ самого TextField, из него достаётся RenderEditable.
  final GlobalKey fieldKey;

  @override
  State<CaretGlow> createState() => _CaretGlowState();
}

class _CaretGlowState extends State<CaretGlow> with TickerProviderStateMixin {
  /// Едва заметная пульсация.
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
        ..repeat(reverse: true);

  /// Плавное появление при фокусе и исчезновение при потере.
  late final AnimationController _presence =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 280));

  Offset? _shown;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChanged);
    _onFocusChanged();
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    _pulse.dispose();
    _presence.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (widget.focusNode.hasFocus) {
      _presence.forward();
    } else {
      _presence.reverse();
    }
  }

  /// Координаты каретки в системе этого виджета (или null, если поле ещё не разложено).
  Offset? _caretPosition() {
    final box = context.findRenderObject();
    final re = _findEditable(widget.fieldKey.currentContext?.findRenderObject());
    if (box is! RenderBox || !box.attached || re == null || !re.attached) return null;
    final sel = widget.controller.selection;
    if (!sel.isValid) return null;
    final caret = re.getLocalRectForCaret(TextPosition(offset: sel.extentOffset));
    return re.localToGlobal(caret.center, ancestor: box);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_pulse, _presence]),
      builder: (context, _) {
        final target = _caretPosition();
        if (target != null) {
          // Сглаживание: свечение плывёт за курсором и не прыгает при вводе.
          _shown = _shown == null ? target : Offset.lerp(_shown, target, 0.3)!;
        }
        final p = Curves.easeOut.transform(_presence.value);
        final center = _shown;
        if (center == null || p == 0) return const SizedBox.shrink();
        return IgnorePointer(
          child: CustomPaint(
            painter: _CaretGlowPainter(center: center, pulse: _pulse.value, presence: p),
          ),
        );
      },
    );
  }
}

class _CaretGlowPainter extends CustomPainter {
  _CaretGlowPainter({required this.center, required this.pulse, required this.presence});

  final Offset center;
  final double pulse;
  final double presence;

  @override
  void paint(Canvas canvas, Size size) {
    // Пульсация едва заметная: амплитуда около 8%.
    final a = presence * (0.92 + 0.08 * pulse);

    // Один цельный ореол: радиальный градиент с максимумом у курсора и мягким размытием по Гауссу.
    // Мягкий градиент без MaskFilter: размытие через шейдер не даёт прямоугольных артефактов.
    // Плавный спад без «кружка» в центре: непрозрачность убывает ступенями, без резкого пика.
    const radius = 34.0;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _glowCore.withValues(alpha: 0.3 * a),
            _glowMint.withValues(alpha: 0.24 * a),
            _glowMint.withValues(alpha: 0.14 * a),
            _glowMint.withValues(alpha: 0.05 * a),
            _glowMint.withValues(alpha: 0),
          ],
          stops: const [0, 0.25, 0.5, 0.78, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(covariant _CaretGlowPainter old) =>
      old.center != center || old.pulse != pulse || old.presence != presence;
}
