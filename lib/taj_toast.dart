import 'dart:async';

import 'package:flutter/material.dart';

import 'notify_store.dart';
import 'theme.dart';

OverlayEntry? _current;

/// Уведомление снизу: плавно выезжает и плавно уходит. Заменяет ScaffoldMessenger.showSnackBar.
void showTajToast(SnackBar snack) {
  final overlay = appNavigatorKey.currentState?.overlay;
  if (overlay == null) return;
  _current?.remove();
  _current = null;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TajToast(
      content: snack.content,
      duration: snack.duration,
      onDone: () {
        if (_current == entry) _current = null;
        entry.remove();
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

class _TajToast extends StatefulWidget {
  const _TajToast({required this.content, required this.duration, required this.onDone});

  final Widget content;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_TajToast> createState() => _TajToastState();
}

class _TajToastState extends State<_TajToast> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(widget.duration, _hide);
  }

  Future<void> _hide() async {
    if (!mounted) return;
    await _controller.reverse().catchError((_) {});
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom + 96;
    return Positioned(
      left: 16,
      right: 16,
      bottom: bottom,
      child: FadeTransition(
        opacity: _curve,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(_curve),
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.deep,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 4))],
              ),
              child: DefaultTextStyle(
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                child: widget.content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
