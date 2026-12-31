import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme.dart';

/// Ссылки подписи кешируются по пути, чтобы фото не перезапрашивалось при каждой перерисовке.
final Map<String, _SignedEntry> _signedCache = {};

class _SignedEntry {
  _SignedEntry(this.url, this.at);
  final String url;
  final DateTime at;
}

/// Фото из чата. Хранится в закрытом хранилище, поэтому ссылка подписывается на час.
class ChatImage extends StatefulWidget {
  const ChatImage({super.key, required this.path});

  final String path;

  @override
  State<ChatImage> createState() => _ChatImageState();
}

class _ChatImageState extends State<ChatImage> {
  String? _url;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _sign();
  }

  @override
  void didUpdateWidget(covariant ChatImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _sign();
  }

  Future<void> _sign() async {
    final cached = _signedCache[widget.path];
    // Подпись живёт час; обновляем за 5 минут до истечения.
    if (cached != null && DateTime.now().difference(cached.at) < const Duration(minutes: 55)) {
      setState(() {
        _url = cached.url;
        _failed = false;
      });
      return;
    }
    try {
      final url = await Supabase.instance.client.storage
          .from('chat-attachments')
          .createSignedUrl(widget.path, 3600);
      _signedCache[widget.path] = _SignedEntry(url, DateTime.now());
      if (!mounted) return;
      setState(() {
        _url = url;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  /// Открывает фото на весь экран поверх чата. Закрытие: X, Escape или нажатие вне фото.
  void _openViewer(String url) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, __, ___) => _ImageViewer(url: url),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Как в Instagram Direct: компактное фото, пропорции сохраняются, углы скруглённые.
    const maxW = 270.0;
    const maxH = 340.0;
    const placeholderH = 200.0;
    final placeholder = Container(
      width: maxW,
      height: placeholderH,
      decoration: BoxDecoration(
        color: AppColors.muted.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
    );
    final failed = SizedBox(
      width: maxW,
      height: placeholderH,
      child: Center(child: Text('Не удалось загрузить фото', style: TextStyle(color: AppColors.muted))),
    );
    if (_failed) return failed;
    final url = _url;
    if (url == null) return placeholder;
    // В ленте показываем середину фото: по 15% сверху и снизу обрезаем
    return GestureDetector(
      onTap: () => _openViewer(url),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxW, maxHeight: maxH),
          child: ClipRect(
            child: Align(
              alignment: Alignment.center,
              heightFactor: 0.7,
              child: Image.network(
                url,
                width: maxW,
                fit: BoxFit.fitWidth,
                loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
                errorBuilder: (_, __, ___) => failed,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Полноэкранный просмотр фото: zoom двумя пальцами, закрытие по X, Escape и нажатию вне фото.
class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            children: [
              // Нажатие на пустое место закрывает просмотр; на фото не реагирует.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
              Center(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: GestureDetector(
                    onTap: () {},
                    child: Image.network(url, fit: BoxFit.contain),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: 'Закрыть',
                  // Тёмная подложка, чтобы крестик читался и на белых фото
                  style: IconButton.styleFrom(backgroundColor: Colors.black45),
                  icon: Icon(Icons.close_rounded, color: AppColors.primary, size: 28),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
