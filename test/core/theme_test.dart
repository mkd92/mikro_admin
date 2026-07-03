// test/core/theme_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/theme.dart';
import 'package:mikro_admin/core/utils/constants.dart';

void main() {
  test('AppColors match the brand tokens', () {
    expect(AppColors.primaryRed, const Color(0xFFE8312A));
    expect(AppColors.successGreen, const Color(0xFF3A7D44));
    expect(AppColors.background, const Color(0xFFF8F9FA));
    expect(AppColors.surface, const Color(0xFFFFFFFF));
    expect(AppColors.border, const Color(0xFFE5E7EB));
    expect(AppColors.textPrimary, const Color(0xFF1A1A1A));
    expect(AppColors.textSecondary, const Color(0xFF6B7280));
  });

  test('StatusColors cover every status with correct hex', () {
    expect(StatusColors.background[ChequeStatus.received], const Color(0xFFF3F4F6));
    expect(StatusColors.text[ChequeStatus.received], const Color(0xFF374151));
    expect(StatusColors.background[ChequeStatus.deposited], const Color(0xFFFEF3C7));
    expect(StatusColors.text[ChequeStatus.deposited], const Color(0xFF92400E));
    expect(StatusColors.background[ChequeStatus.cleared], const Color(0xFFD1FAE5));
    expect(StatusColors.text[ChequeStatus.cleared], const Color(0xFF065F46));
    expect(StatusColors.background[ChequeStatus.bounced], const Color(0xFFFEE2E2));
    expect(StatusColors.text[ChequeStatus.bounced], const Color(0xFF991B1B));
    expect(StatusColors.background[ChequeStatus.rePresented], const Color(0xFFDBEAFE));
    expect(StatusColors.text[ChequeStatus.rePresented], const Color(0xFF1E40AF));
    expect(StatusColors.background[ChequeStatus.replaced], const Color(0xFFF3F4F6));
    expect(StatusColors.text[ChequeStatus.replaced], const Color(0xFF374151));
  });

  test('buildAppTheme uses brand primary and background', () {
    final theme = buildAppTheme();
    expect(theme.colorScheme.primary, AppColors.primaryRed);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
  });
}
