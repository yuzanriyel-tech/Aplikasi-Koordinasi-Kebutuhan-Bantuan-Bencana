import 'package:flutter/material.dart';

abstract final class AppColors {
  // Brand PoskoSync (sesuai prototipe HTML)
  static const primary = Color(0xFFF26A0D);
  static const primaryDark = Color(0xFFD9550A);
  static const primaryTint = Color(0xFFFFF0E3);
  static const splashBg = Color(0xFFF9A863);
  static const warmBg = Color(0xFFFFF8F1);
  static const accent = Color(0xFF2E7D32);
  static const amber = Color(0xFFF26A0D);

  // Surface & teks
  static const surface = Color(0xFFFFFFFF);
  static const mutedSurface = Color(0xFFFFF8F1);
  static const ink = Color(0xFF1F2937);
  static const text = Color(0xFF1F2937);
  static const hint = Color(0xFF6B7280);
  static const placeholder = hint;
  static const caption = Color(0xFF6B7280);
  static const muted = Color(0xFF6B7280);
  static const navInactive = Color(0xFF9CA3AF);
  static const optional = Color(0xFF9CA3AF);

  // Garis & border
  static const border = Color(0xFFEEEEEE);
  static const borderWarm = Color(0xFFF1E3D6);
  static const borderStrong = Color(0xFFE5E7EB);
  static const olive = Color(0xFFEEEEEE);
  static const oliveSoft = Color(0xFF9CA3AF);
  static const dashed = Color(0xFFF26A0D);
  static const overlay = Color(0xAA000000);
  static const danger = Color(0xFFD32F2F);
  static const dangerTint = Color(0xFFFDECEC);

  // Indikator urgensi (sesuai tag prototipe: latar #FFF0E3)
  static const urgencyHighBg = Color(0xFFFFF0E3);
  static const urgencyHighFg = Color(0xFFD32F2F);
  static const urgencyHighBorder = Color(0xFFF26A0D);
  static const urgencyHighFill = Color(0xFFF26A0D);

  static const urgencyMidBg = Color(0xFFFFF0E3);
  static const urgencyMidFg = Color(0xFFD9550A);
  static const urgencyMidBorder = Color(0xFFF26A0D);
  static const urgencyMidFill = Color(0xFFF26A0D);

  static const urgencyLowBg = Color(0xFFFFF0E3);
  static const urgencyLowFg = Color(0xFF2E7D32);
  static const urgencyLowBorder = Color(0xFFF26A0D);
  static const urgencyLowFill = Color(0xFFF26A0D);

  // Indikator status sinkronisasi
  static const syncPending = Color(0xFFD9550A);
  static const syncPendingText = Color(0xFFD9550A);
  static const syncSent = Color(0xFF2E7D32);

  // Indikator status koneksi
  static const onlineBg = Color(0xFFF26A0D);
  static const onlineFg = Color(0xFFFFFFFF);
  static const offlineBg = Color(0xFFFFF0E3);
  static const offlineFg = Color(0xFFD9550A);
  static const waitingBg = Color(0xFFF26A0D);
  static const waitingFg = Color(0xFFFFFFFF);
}
