import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyplan_app/core/constants/app_colors.dart';

void main() {
  group('AppColors Tests', () {
    test('should parse 6-character hex strings correctly', () {
      final color = AppColors.parseHex('#0F766E');
      expect(color.toARGB32(), const Color(0xFF0F766E).toARGB32());
    });

    test('should return default color when hex is null or empty', () {
      final colorNull = AppColors.parseHex(null);
      final colorEmpty = AppColors.parseHex('');
      expect(colorNull, AppColors.primary);
      expect(colorEmpty, AppColors.primary);
    });

    test('should handle invalid hex strings gracefully without throwing', () {
      final colorInvalid = AppColors.parseHex('not-a-hex');
      expect(colorInvalid, AppColors.primary);
    });

    test('should convert Color to uppercase Hex string', () {
      const color = Color(0xFF0F766E);
      final hex = AppColors.toHex(color);
      expect(hex, '#0F766E');
    });

    test('subject color palette should contain unique and valid colors', () {
      expect(AppColors.subjectColorPalette.isNotEmpty, true);
      final set = Set.from(AppColors.subjectColorPalette);
      expect(set.length, AppColors.subjectColorPalette.length, reason: 'Все цвета должны быть уникальными');
      for (final hex in AppColors.subjectColorPalette) {
        expect(hex.startsWith('#'), true);
        expect(hex.length, 7);
      }
    });
  });
}
