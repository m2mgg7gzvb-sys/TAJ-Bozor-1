import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Яндекс-карта на Android недоступна. Для просмотра объявления показываем OpenStreetMap (только просмотр, без взаимодействия);
/// для выбора адреса сообщаем об ошибке, чтобы открылся экран выбора на OpenStreetMap.
class YandexMap extends StatefulWidget {
  const YandexMap({
    super.key,
    required this.center,
    this.zoom = 13,
    this.picker = false,
    this.onReady,
    this.onCenter,
    this.onAddress,
    this.onError,
  });

  final LatLng center;
  final double zoom;
  final bool picker;
  final ValueChanged<YandexMapHandle>? onReady;
  final ValueChanged<LatLng>? onCenter;
  final ValueChanged<String>? onAddress;
  final VoidCallback? onError;

  @override
  State<YandexMap> createState() => _YandexMapStubState();
}

/// Команды карте из Flutter (в заглушке ничего не делают).
class YandexMapHandle {
  const YandexMapHandle();

  void move(LatLng point, {double zoom = 16}) {}
}

class _YandexMapStubState extends State<YandexMap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.picker) widget.onError?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.picker) return const SizedBox.shrink();
    final point = widget.center;
    return FlutterMap(
      options: MapOptions(
        initialCenter: point,
        initialZoom: widget.zoom,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.tajbozor.app',
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: point,
              width: 40,
              height: 40,
              child: const Icon(Icons.location_on, color: Color(0xFFD62D4A), size: 40),
            ),
          ],
        ),
      ],
    );
  }
}
