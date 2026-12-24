import 'package:flutter/material.dart';

import 'fallback_photo.dart';

/// Галерея объявления как в Авито: одинаковая высота, ширина по реальным пропорциям каждого фото.
/// Фото идут подряд с небольшим промежутком и листаются свободно. Счётчик «N из M» — слева сверху.
class PhotoStrip extends StatefulWidget {
  const PhotoStrip({
    super.key,
    required this.item,
    required this.photos,
    required this.onOpen,
    this.height = 300,
  });

  final Map<String, dynamic> item;
  final List<String> photos;
  final ValueChanged<int> onOpen;
  final double height;

  @override
  State<PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends State<PhotoStrip> {
  static const _gap = 6.0;
  static const _pad = 16.0;
  static const _vPad = 8.0;

  final _scroll = ScrollController();
  final Map<int, double> _aspects = {};
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updatePage);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Ширина карточки: высота × пропорции фото (в разумных пределах, чтобы не было слишком узких или широких).
  /// Первое фото шире остальных: занимает большую часть экрана (если по пропорциям оно уже, растягиваем).
  double _widthOf(int i) {
    final a = (_aspects[i] ?? 4 / 3).clamp(0.5, 2.2).toDouble();
    final natural = (widget.height - _vPad * 2) * a;
    if (i == 0 && _available > 0) {
      final wide = (_available - _pad * 2) * 0.82;
      return natural > wide ? natural : wide;
    }
    return natural;
  }

  double _available = 0;

  void _onLoaded(int i, double aspect) {
    if (!mounted || _aspects[i] == aspect) return;
    setState(() => _aspects[i] = aspect);
  }

  /// Текущее фото — то, что находится в центре экрана.
  void _updatePage() {
    if (!_scroll.hasClients || widget.photos.isEmpty) return;
    final center = _scroll.offset + _scroll.position.viewportDimension / 2;
    var x = _pad;
    var idx = 0;
    for (var i = 0; i < widget.photos.length; i++) {
      final w = _widthOf(i);
      idx = i;
      if (center < x + w) break;
      x += w + _gap;
    }
    if (idx != _page) setState(() => _page = idx);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _available = constraints.maxWidth;
        return _buildStack();
      },
    );
  }

  Widget _buildStack() {
    return Stack(
      children: [
        ListView.separated(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: _pad, vertical: _vPad),
          itemCount: widget.photos.length,
          separatorBuilder: (_, __) => const SizedBox(width: _gap),
          itemBuilder: (_, i) => SizedBox(
            width: _widthOf(i),
            height: widget.height - _vPad * 2,
            child: _PhotoCell(
              key: ValueKey(widget.photos[i]),
              url: widget.photos[i],
              item: widget.item,
              onLoaded: (a) => _onLoaded(i, a),
              onTap: () => widget.onOpen(i),
            ),
          ),
        ),
        if (widget.photos.length > 1)
          Positioned(
            left: 28,
            top: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: ShapeDecoration(color: Colors.black54, shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: Text(
                '${_page + 1} из ${widget.photos.length}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }
}

/// Одна фотография: сообщает свои пропорции, когда загрузилась.
class _PhotoCell extends StatefulWidget {
  const _PhotoCell({
    super.key,
    required this.url,
    required this.item,
    required this.onLoaded,
    required this.onTap,
  });

  final String url;
  final Map<String, dynamic> item;
  final ValueChanged<double> onLoaded;
  final VoidCallback onTap;

  @override
  State<_PhotoCell> createState() => _PhotoCellState();
}

class _PhotoCellState extends State<_PhotoCell> {
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream != null) return;
    final stream = NetworkImage(widget.url).resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener(
      (info, _) {
        final w = info.image.width;
        final h = info.image.height;
        if (h > 0) widget.onLoaded(w / h);
      },
      onError: (_, __) {},
    );
    stream.addListener(_listener!);
    _stream = stream;
  }

  @override
  void dispose() {
    if (_listener != null) _stream?.removeListener(_listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: ClipPath(clipper: ShapeBorderClipper(shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(12))), child: Image.network(
          widget.url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => FallbackPhoto(item: widget.item),
        )),
    );
  }
}
