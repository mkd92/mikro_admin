import 'package:flutter/material.dart';
import 'utils/constants.dart';

class AppColors {
  static const primaryRed = Color(0xFFE8312A);
  static const successGreen = Color(0xFF3A7D44);
  static const background = Color(0xFFF8F9FA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE5E7EB);
  static const textPrimary = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF6B7280);
}

class StatusColors {
  static const Map<ChequeStatus, Color> background = {
    ChequeStatus.received: Color(0xFFF3F4F6),
    ChequeStatus.deposited: Color(0xFFFEF3C7),
    ChequeStatus.cleared: Color(0xFFD1FAE5),
    ChequeStatus.bounced: Color(0xFFFEE2E2),
    ChequeStatus.rePresented: Color(0xFFDBEAFE),
    ChequeStatus.replaced: Color(0xFFF3F4F6),
  };

  static const Map<ChequeStatus, Color> text = {
    ChequeStatus.received: Color(0xFF374151),
    ChequeStatus.deposited: Color(0xFF92400E),
    ChequeStatus.cleared: Color(0xFF065F46),
    ChequeStatus.bounced: Color(0xFF991B1B),
    ChequeStatus.rePresented: Color(0xFF1E40AF),
    ChequeStatus.replaced: Color(0xFF374151),
  };
}

ThemeData buildAppTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.primaryRed,
    primary: AppColors.primaryRed,
    surface: AppColors.surface,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: 'Inter',
    cardTheme: CardThemeData(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primaryRed,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}
