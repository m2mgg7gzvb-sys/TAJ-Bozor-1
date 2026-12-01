import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'caret_glow.dart';
import 'field_glow.dart';
import 'listings_screen.dart';
import 'saved_searches_store.dart';
import 'theme.dart';
import 'frosted_glass.dart';

const _historyKey = 'search_history';

/// Экран поиска: поле ввода, «Отменить» и история запросов.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

/// Полупрозрачное стекло под полем поиска: размытие фона, светлая заливка с тонкой кромкой
/// и движущийся неоновый свет по внутреннему краю капсулы, как в примере.
class _GlassBackdrop extends StatefulWidget {
  const _GlassBackdrop();

  @override
  State<_GlassBackdrop> createState() => _GlassBackdropState();
}

class _GlassBackdropState extends State<_GlassBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _rim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))..repeat();

  @override
  void dispose() {
    _rim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(28);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: kGlassBlur, sigmaY: kGlassBlur),
        child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0.03)],
          ),
        ),
        child: AnimatedBuilder(
          animation: _rim,
          builder: (_, __) => CustomPaint(painter: _NeonRimPainter(_rim.value)),
        ),
        ),
      ),
    );
  }
}

/// Неоновый свет по внутреннему краю капсулы: широкое мягкое свечение и яркая тонкая линия,
/// которые плавно переливаются по контуру.
class _NeonRimPainter extends CustomPainter {
  _NeonRimPainter(this.t);

  final double t;

  static const _neon = Color(0xFF39836F);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect.deflate(1.5), const Radius.circular(28));
    // Точка, где сейчас самый яркий свет, плавно едет по кругу капсулы.
    final dx = -1.0 + 2 * t;
    final shader = LinearGradient(
      begin: Alignment(dx - 1, 0),
      end: Alignment(dx + 1, 0),
      colors: [
        _neon.withValues(alpha: 0),
        _neon.withValues(alpha: 0.75),
        _neon.withValues(alpha: 0),
      ],
    ).createShader(rect);

    // На светлой теме контур чёткий: без широкого размытого ореола.
    if (!darkMode.value) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _neon.withValues(alpha: 0.55),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..shader = shader,
      );
      return;
    }
    // Постоянное слабое свечение по всему контуру: видно и в покое, до ввода текста.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = _neon.withValues(alpha: 0.18),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _neon.withValues(alpha: 0.4),
    );
    // Движущийся яркий свет поверх постоянного.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..shader = shader
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _NeonRimPainter old) => old.t != t;
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _fieldKey = GlobalKey();
  List<String> _history = [];

  @override
  void initState() {
    super.initState();
    // Клавиатура открывается сразу после перехода на экран (после окончания анимации перехода)
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _focus.requestFocus();
    });
    _loadHistory();
    SavedSearchesStore.load();
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) setState(() => _history = prefs.getStringList(_historyKey) ?? []);
    } catch (_) {
      // Историю можно не сохранять: поиск работает и без неё.
    }
  }

  Future<void> _saveHistory(List<String> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, items);
    } catch (_) {
      // Не критично: запрос всё равно выполнится.
    }
  }

  void _search(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return;
    final updated = [q, ..._history.where((e) => e != q)].take(10).toList();
    setState(() => _history = updated);
    _saveHistory(updated);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ListingsScreen(initialQuery: q, title: q)),
    );
  }

  Future<void> _clear() async {
    setState(() => _history = []);
    await _saveHistory([]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    // NoFieldGlow: у этого поля своё свечение курсора, общая вспышка буквы не нужна
                    child: DefaultSelectionStyle(
                      // Без серой подсветки выделения (выбор текста при этом работает)
                      selectionColor: Colors.transparent,
                      child: NoFieldGlow(
                      child: Stack(
                      children: [
                        // Прозрачное стекло позади поля (блюр фона и полупрозрачная заливка)
                        const Positioned.fill(child: _GlassBackdrop()),
                        TextField(
                          key: _fieldKey,
                          // Без автоисправления и подсказок: iOS не подсвечивает набираемый текст серым
                          autocorrect: false,
                          enableSuggestions: false,
                          controller: _ctrl,
                          focusNode: _focus,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _search,
                          // Неоновое свечение текста: мягкая мятно-зелёная тень у букв
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 16,
                            // Неоновый ореол вокруг букв: близкий яркий слой и широкий мягкий
            // Насыщенный изумрудный: мятный на светлом фоне почти не виден
            shadows: [
              Shadow(color: Color(0xCC39836F), blurRadius: 6),
              Shadow(color: Color(0x8839836F), blurRadius: 16),
            ],
                          ),
                          decoration: InputDecoration(
                            hintText: 'Поиск по объявлениям',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: IconButton(
                              tooltip: 'Очистить',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: _ctrl.clear,
                            ),
                            filled: false,
                            isDense: true,
                            // Капсула без видимой рамки, как в примере
                            contentPadding: const EdgeInsets.symmetric(vertical: 6),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(28),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(28),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(28),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        // Свечение текстового курсора (поверх поля, не перехватывает касания)
                        Positioned.fill(
                          child: CaretGlow(
                            controller: _ctrl,
                            focusNode: _focus,
                            fieldKey: _fieldKey,
                          ),
                        ),
                      ],
                    ),
                    ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Отменить'),
                  ),
                ],
              ),
            ),
            if (_history.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 4, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Вы искали',
                        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted),
                      ),
                    ),
                    TextButton(onPressed: _clear, child: const Text('Очистить')),
                  ],
                ),
              ),
            Expanded(
              child: ValueListenableBuilder<List<SavedSearch>>(
                valueListenable: SavedSearchesStore.items,
                builder: (context, value, child) => ListView.separated(
                  itemCount: _history.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 56),
                  itemBuilder: (_, i) {
                    final q = _history[i];
                    final entry = SavedSearch(title: q, query: q);
                    final isSaved = SavedSearchesStore.contains(entry);
                    return ListTile(
                      leading: const Icon(Icons.history_rounded),
                      title: Text(q),
                      trailing: IconButton(
                        tooltip: isSaved ? 'Убрать из сохранённых' : 'Сохранить поиск',
                        icon: Icon(
                          isSaved ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: isSaved ? const Color(0xFFF5A623) : AppColors.muted,
                        ),
                        onPressed: () => SavedSearchesStore.toggle(entry),
                      ),
                      onTap: () => _search(q),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
