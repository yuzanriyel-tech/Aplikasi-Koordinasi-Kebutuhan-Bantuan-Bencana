import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/posko_location.dart';
import '../services/location_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_osm_map.dart';
import '../widgets/posko_widgets.dart';

enum _LocationSource { initial, picked, gps }

/// Halaman Lokasi Posko: peta OpenStreetMap interaktif (ketuk/geser, zoom, & GPS via "Lokasi saya").
class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key, this.initial = PoskoLocation.fallback});
  final PoskoLocation initial;

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final _mapController = MapController();
  late LatLng _selected;
  _LocationSource _source = _LocationSource.initial;
  bool _locLoading = false;

  @override
  void initState() {
    super.initState();
    _selected = LatLng(widget.initial.latitude, widget.initial.longitude);
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  PoskoLocation get _location =>
      PoskoLocation(_selected.latitude, _selected.longitude);

  Future<void> _fetchMyLocation() async {
    if (_locLoading) return;
    setState(() => _locLoading = true);

    final result = await LocationService.getCurrent();
    if (!mounted) return;

    setState(() => _locLoading = false);

    if (result.hasLocation) {
      final gpsPoint = LatLng(result.latitude!, result.longitude!);
      setState(() {
        _selected = gpsPoint;
        _source = _LocationSource.gps;
      });
      _mapController.move(gpsPoint, 16);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Lokasi GPS terdeteksi'),
            duration: Duration(seconds: 2),
          ),
        );
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.message ?? 'Gagal mendeteksi GPS. Ketuk peta untuk memilih manual.',
            ),
            backgroundColor: AppColors.danger,
            duration: const Duration(seconds: 3),
          ),
        );
    }
  }

  void _onTapMap(LatLng point) {
    setState(() {
      _selected = point;
      _source = _LocationSource.picked;
    });
  }

  @override
  Widget build(BuildContext context) {
    final coords =
        '${_selected.latitude.toStringAsFixed(4)}, ${_selected.longitude.toStringAsFixed(4)}';

    final statusTitle = switch (_source) {
      _LocationSource.gps => 'Terdeteksi via GPS',
      _LocationSource.picked => 'Lokasi dipilih di peta',
      _LocationSource.initial => 'Koordinat awal posko',
    };

    return Scaffold(
      appBar: const PoskoAppBar(title: 'Lokasi Posko', showBack: true),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimens.screenPadding,
            8,
            AppDimens.screenPadding,
            20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: PoskoOsmMap(
                  latitude: _selected.latitude,
                  longitude: _selected.longitude,
                  initialZoom: 15,
                  mapController: _mapController,
                  onTapLocation: _onTapMap,
                  topRightOverlay: Material(
                    color: AppColors.surface,
                    elevation: 2,
                    shadowColor: const Color(0x33000000),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: _locLoading ? null : _fetchMyLocation,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_locLoading)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primaryDark,
                                ),
                              )
                            else
                              const Icon(
                                Icons.my_location_rounded,
                                size: 17,
                                color: AppColors.primaryDark,
                              ),
                            const SizedBox(width: 6),
                            Text(
                              _locLoading ? 'Mencari GPS...' : 'Lokasi saya',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              PoskoBanner(
                icon: Icons.location_on_outlined,
                title: statusTitle,
                subtitle: '$coords · ketuk peta untuk memindahkan pin',
                tinted: true,
              ),
              const SizedBox(height: 14),
              PoskoPrimaryButton(
                label: 'Simpan Lokasi',
                onPressed: () {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text('Lokasi disimpan'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  Navigator.pop(context, _location);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
