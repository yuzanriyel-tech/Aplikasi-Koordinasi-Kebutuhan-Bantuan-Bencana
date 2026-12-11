import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/api_service.dart';

/// Menampilkan foto: file lokal bila masih ada di HP, jika tidak memakai URL
/// server (`/uploads/...`, dimuat dengan Bearer token), jika tidak ada → [fallback].
class AppPhoto extends StatelessWidget {
  const AppPhoto({
    super.key,
    this.localPath,
    this.remoteUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    required this.fallback,
  });

  final String? localPath;
  final String? remoteUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget fallback;

  bool get _localExists {
    final path = localPath;
    if (kIsWeb || path == null || path.isEmpty) return false;
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_localExists) {
      return Image.file(
        File(localPath!),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _network(),
      );
    }
    return _network();
  }

  Widget _network() {
    final url = remoteUrl;
    if (url == null || url.isEmpty) return fallback;
    final api = ApiService.instance;
    return Image.network(
      api.absoluteUrl(url),
      headers: api.imageHeaders,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}
