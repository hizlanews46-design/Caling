import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_comm/core/theme/dsaialap_theme_ext.dart';

double _relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  final r = channel(c.r);
  final g = channel(c.g);
  final b = channel(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

void main() {
  for (final entry in {
    'light': DsaialapThemeExt.light,
    'dark': DsaialapThemeExt.dark,
  }.entries) {
    final mode = entry.key;
    final t = entry.value;

    test('$mode theme meets WCAG AA contrast (>= 4.5:1 text, >= 3.0:1 non-text)', () {
      final surfaces = <String, Color>{
        'canvas': t.canvas,
        'surface': t.surface,
        'surfaceRaised': t.surfaceRaised,
      };
      final textColors = <String, Color>{
        'textPrimary': t.textPrimary,
        'textSecondary': t.textSecondary,
        'primaryAccent': t.primaryAccent,
        'success': t.success,
        'warn': t.warn,
        'danger': t.danger,
        'info': t.info,
        'mesh': t.mesh,
        'voip': t.voip,
        'gsm': t.gsm,
      };

      for (final s in surfaces.entries) {
        for (final fg in textColors.entries) {
          final ratio = _contrastRatio(fg.value, s.value);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '$mode ${fg.key} on ${s.key} was ${ratio.toStringAsFixed(2)}:1',
          );
        }
        final borderRatio = _contrastRatio(t.borderStrong, s.value);
        expect(
          borderRatio,
          greaterThanOrEqualTo(3.0),
          reason: '$mode borderStrong on ${s.key} was ${borderRatio.toStringAsFixed(2)}:1',
        );
      }

      expect(_contrastRatio(t.onPrimaryAccent, t.primaryAccent), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(t.onDanger, t.danger), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(t.onSuccess, t.success), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(t.onGsm, t.gsm), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(t.textPrimary, t.bubbleMine), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(t.textPrimary, t.bubbleOther), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(t.textSecondary, t.bubbleMine), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(t.textSecondary, t.bubbleOther), greaterThanOrEqualTo(4.5));
    });
  }

  test('spacing scale matches 4/8/12/16/24/32 and radii match 8/12/16/full', () {
    expect(DsaialapThemeExt.spaceXs, 4);
    expect(DsaialapThemeExt.spaceSm, 8);
    expect(DsaialapThemeExt.space12, 12);
    expect(DsaialapThemeExt.spaceMd, 16);
    expect(DsaialapThemeExt.spaceLg, 24);
    expect(DsaialapThemeExt.spaceXl, 32);

    expect(DsaialapThemeExt.radiusSm, 8);
    expect(DsaialapThemeExt.radiusMd, 12);
    expect(DsaialapThemeExt.radiusLg, 16);
    expect(DsaialapThemeExt.radiusFull, 999);
  });

  test('feature screens contain no raw Color(0x...) or legacy AppTokens.* references', () {
    final featuresDir = Directory('lib/features');
    expect(featuresDir.existsSync(), isTrue);
    final rawPattern = RegExp(r'Color\(0x[0-9A-Fa-f]+\)|AppTokens\.');
    final violations = <String>[];

    for (final entity in featuresDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.startsWith('//')) continue;
        if (rawPattern.hasMatch(line)) {
          violations.add('${entity.path}:${i + 1}: $line');
        }
      }
    }

    expect(violations, isEmpty, reason: 'Raw colors found:\n${violations.join('\n')}');
  });
}
