import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppTextStyles {
  static const brand = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    color: AppColors.surface,
    shadows: [
      Shadow(
        offset: Offset(0, 2),
        blurRadius: 12,
        color: Color(0x88B4540A),
      ),
    ],
  );
  static const pageTitle = TextStyle(
    fontSize: 21,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static const sectionTitle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
  );
  static const fieldLabel = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
  );
  static const input = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    color: AppColors.ink,
  );
  static const hint = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w400,
    color: AppColors.hint,
  );
  static const button = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: AppColors.surface,
  );
  static const body = TextStyle(
    fontSize: 15.5,
    color: AppColors.text,
  );
  static const caption = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.caption,
  );
  static const chip = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
  );
  static const cardTitle = TextStyle(
    fontSize: 16.5,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static const cardQuantity = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.muted,
  );
  static const navLabel = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.navInactive,
  );
  static const navLabelActive = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: AppColors.primary,
  );
}
