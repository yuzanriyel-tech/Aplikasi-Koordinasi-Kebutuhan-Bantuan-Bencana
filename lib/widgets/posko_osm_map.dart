import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../state/app_state.dart';
import '../theme/app_colors.dart';
import 'map_image.dart';

/// Peta OpenStreetMap dengan dukungan mode offline (fallback vektor),
/// pin oranye + lingkaran radius, interaksi ketuk/geser, dan kontrol zoom in/out.
class PoskoOsmMap extends StatefulWidget {
  const PoskoOsmMap({
    super.key,
    required this.latitude,
    required this.longitude,
    this.initialZoom = 15,
    this.interactive = true,
    this.showZoomControls = true,
    this.showRadius = true,
    this.borderRadius = 16,
    this.mapController,
    this.onTapLocation,
    this.topRightOverlay,
  });

  final double latitude;
  final double longitude;
  final double initialZoom;
  final bool interactive;
  final bool showZoomControls;
  final bool showRadius;
  final double borderRadius;
  final MapController? mapController;
  final ValueChanged<LatLng>? onTapLocation;
  final Widget? topRightOverlay;

  @override
  State<PoskoOsmMap> createState() => _PoskoOsmMapState();
}

class _PoskoOsmMapState extends State<PoskoOsmMap> {
  MapController? _internalController;
  double _zoom = 15;

  MapController get _controller =>
      widget.mapController ?? (_internalController ??= MapController());

  @override
  void initState() {
    super.initState();
    _zoom = widget.initialZoom;
  }

  @override
  void didUpdateWidget(covariant PoskoOsmMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _controller.move(LatLng(widget.latitude, widget.longitude), _zoom);
        } catch (_) {}
      });
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
  }

  void _zoomBy(double delta) {
    final nextZoom = (_zoom + delta).clamp(4.0, 18.0);
    setState(() => _zoom = nextZoom);
    try {
      final center = _controller.camera.center;
      _controller.move(center, nextZoom);
    } catch (_) {
      _controller.move(LatLng(widget.latitude, widget.longitude), nextZoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final point = LatLng(widget.latitude, widget.longitude);

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final isOnline = AppState.instance.isOnline;

          return Stack(
            fit: StackFit.expand,
            children: [
              // Latar fallback vektor tetap ada di belakang saat offline atau saat tile sedang dimuat.
              const MapImage(),
              FlutterMap(
                mapController: _controller,
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: widget.initialZoom,
                  minZoom: 4,
                  maxZoom: 18,
                  backgroundColor: Colors.transparent,
                  interactionOptions: InteractionOptions(
                    flags: widget.interactive
                        ? InteractiveFlag.all & ~InteractiveFlag.rotate
                        : InteractiveFlag.none,
                  ),
                  onPositionChanged: (camera, _) {
                    _zoom = camera.zoom;
                  },
                  onTap: widget.onTapLocation == null
                      ? null
                      : (_, latLng) => widget.onTapLocation!(latLng),
                ),
                children: [
                  if (isOnline)
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.poskosync.app',
                    ),
                  if (widget.showRadius)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: point,
                          radius: 120,
                          useRadiusInMeter: true,
                          color: AppColors.primary.withValues(alpha: 0.16),
                          borderColor: AppColors.primary,
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 48,
                        height: 48,
                        alignment: Alignment.topCenter,
                        child: const Icon(
                          Icons.location_on,
                          size: 42,
                          color: AppColors.primary,
                          shadows: [
                            Shadow(
                              color: Color(0x44000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // Badge status mode peta (kiri bawah)
              Positioned(
                left: 10,
                bottom: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1F000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOnline ? Icons.public : Icons.wifi_off_rounded,
                        size: 13,
                        color: isOnline
                            ? AppColors.muted
                            : AppColors.primaryDark,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isOnline
                            ? '© OpenStreetMap'
                            : 'Mode offline · fallback',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isOnline
                              ? AppColors.muted
                              : AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Overlay kanan atas (mis. tombol Lokasi saya)
              if (widget.topRightOverlay != null)
                Positioned(
                  right: 10,
                  top: 10,
                  child: widget.topRightOverlay!,
                ),

              // Kontrol Zoom In / Zoom Out (kanan bawah)
              if (widget.showZoomControls)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ZoomButton(
                        icon: Icons.add,
                        tooltip: 'Perbesar peta',
                        onTap: () => _zoomBy(1),
                      ),
                      const SizedBox(height: 6),
                      _ZoomButton(
                        icon: Icons.remove,
                        tooltip: 'Perkecil peta',
                        onTap: () => _zoomBy(-1),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface,
        elevation: 2,
        shadowColor: const Color(0x33000000),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 20, color: AppColors.ink),
          ),
        ),
      ),
    );
  }
}
