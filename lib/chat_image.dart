import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    // Фото показываются в натуральных пропорциях, почти во всю ширину пузыря (как в Telegram).
    // Заглушка занимает то же место, пока картинка грузится.
    // Как в примере: фото занимает примерно 60% ширины экрана, по высоте до половины экрана
    final size = MediaQuery.sizeOf(context);
    final maxW = (size.width * 0.6).clamp(200.0, 320.0);
    final maxH = (size.height * 0.5).clamp(320.0, 560.0);
    final placeholder = Container(
      width: maxW,
      height: maxW * 0.75,
      color: AppColors.muted.withValues(alpha: 0.12),
    );
    final failed = SizedBox(
      width: maxW,
      height: maxW * 0.75,
      child: Center(child: Text('Не удалось загрузить фото', style: TextStyle(color: AppColors.muted))),
    );
    if (_failed) return failed;
    if (_url == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
        child: Image.network(
          _url!,
          width: maxW,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
          errorBuilder: (_, __, ___) => failed,
        ),
      ),
    );
  }
}
