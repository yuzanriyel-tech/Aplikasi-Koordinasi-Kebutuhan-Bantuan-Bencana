import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Peta vektor bergaya prototipe PoskoSync (tanpa bergantung aset eksternal).
class MapImage extends StatelessWidget {
  const MapImage({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _VectorMapPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _VectorMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Latar gradien hangat: linear-gradient(135deg, #FFE9D2, #FFD2A8)
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFE9D2), Color(0xFFFFD2A8)],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // Grid kotak tipis putih transparan
    final gridPaint = Paint()
      ..color = const Color(0x88FFFFFF)
      ..strokeWidth = 1.5;
    const step = 38.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final sx = size.width / 200.0;
    final sy = size.height / 200.0;

    // Taman hijau (#E3EFCB)
    final parkPaint = Paint()..color = const Color(0xFFE3EFCB);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(16 * sx, 26 * sy, 48 * sx, 34 * sy),
        const Radius.circular(8),
      ),
      parkPaint,
    );

    // Blok bangunan (#F9C79A)
    final blockPaint = Paint()..color = const Color(0xFFF9C79A);
    final blocks = [
      Rect.fromLTWH(82 * sx, 18 * sy, 30 * sx, 20 * sy),
      Rect.fromLTWH(142 * sx, 28 * sy, 34 * sx, 24 * sy),
      Rect.fromLTWH(146 * sx, 92 * sy, 28 * sx, 22 * sy),
      Rect.fromLTWH(26 * sx, 92 * sy, 34 * sx, 26 * sy),
      Rect.fromLTWH(84 * sx, 96 * sy, 26 * sx, 18 * sy),
    ];
    for (final b in blocks) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(b, const Radius.circular(4)),
        blockPaint,
      );
    }

    // Sungai (#CFE6F2)
    final riverPaint = Paint()
      ..color = const Color(0xFFCFE6F2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14 * ((sx + sy) / 2)
      ..strokeCap = StrokeCap.round;
    final river = Path()
      ..moveTo(-10 * sx, 152 * sy)
      ..cubicTo(
        40 * sx,
        122 * sy,
        80 * sx,
        176 * sy,
        130 * sx,
        142 * sy,
      )
      ..cubicTo(
        165 * sx,
        118 * sy,
        190 * sx,
        124 * sy,
        215 * sx,
        138 * sy,
      );
    canvas.drawPath(river, riverPaint);

    // Jalan utama putih
    final road1 = Paint()
      ..color = AppColors.surface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * ((sx + sy) / 2)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(-10 * sx, 70 * sy),
      Offset(210 * sx, 92 * sy),
      road1,
    );

    final road2 = Paint()
      ..color = AppColors.surface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5 * ((sx + sy) / 2)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(118 * sx, -10 * sy),
      Offset(136 * sx, 210 * sy),
      road2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
