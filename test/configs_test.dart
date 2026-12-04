import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/text_spoiler_configs.dart';
import 'package:spoiler_widget/src/models/widget_spoiler_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SpoilerConfig defaults resolve particle and fade configs', () {
    final config = SpoilerConfig(isEnabled: true, enableGestureReveal: false);

    expect(config.particleConfig, ParticleConfig.defaultConfig());
    expect(config.fadeConfig, isNotNull);
  });

  test('SpoilerConfig copyWith replaces particle config', () {
    final config = SpoilerConfig(isEnabled: true, enableGestureReveal: false);

    const replacement = ParticleConfig(density: 0.5);
    final next = config.copyWith(particleConfig: replacement);

    expect(next.particleConfig, replacement);
    expect(next.isEnabled, config.isEnabled);
  });

  test('TextSpoilerConfig copyWith updates text fields', () {
    const baseSelection = TextSelection(baseOffset: 0, extentOffset: 4);
    const nextSelection = TextSelection(baseOffset: 1, extentOffset: 3);
    final base = TextSpoilerConfig(
      textStyle: const TextStyle(color: Colors.blue),
      textSelection: baseSelection,
      textAlign: TextAlign.left,
      maxLines: 2,
      isEllipsis: true,
      isEnabled: true,
      enableGestureReveal: true,
      particleConfig: const ParticleConfig(
        density: 0.1,
        color: Colors.green,
        maxParticleSize: 1.0,
      ),
      fadeConfig: const FadeConfig(padding: 2.0, edgeThickness: 3.0),
    );

    final next = base.copyWith(
      textAlign: TextAlign.center,
      textSelection: nextSelection,
    );

    expect(next.textAlign, TextAlign.center);
    expect(next.textSelection, nextSelection);
    expect(next.textStyle, base.textStyle);
    expect(next.particleConfig, base.particleConfig);
    expect(next.fadeConfig, base.fadeConfig);
  });

  test('TextSpoilerConfig defaults to dense text particles', () {
    final config = TextSpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
    );

    expect(config.particleConfig.density, 0.3);
    expect(config.particleConfig.color, Colors.white70);
  });

  test('WidgetSpoilerConfig copyWith updates image filter', () {
    final config = WidgetSpoilerConfig(
      imageFilter: ImageFilter.blur(sigmaX: 1.0, sigmaY: 2.0),
    );

    final next = config.copyWith(
      imageFilter: ImageFilter.blur(sigmaX: 3.0, sigmaY: 4.0),
    );

    expect(identical(next.imageFilter, config.imageFilter), isFalse);
  });
  fadeClearingTests();
}

// Sentinel copyWith semantics — appended regression coverage
void fadeClearingTests() {
  group('fade clearing', () {
    test('copyWith can clear fadeConfig with explicit null', () {
      final config = SpoilerConfig.defaultConfig();
      expect(config.fadeConfig, isNotNull);

      final cleared = config.copyWith(fadeConfig: null);
      expect(cleared.fadeConfig, isNull);

      // omitting keeps the current value
      final kept = config.copyWith(isEnabled: false);
      expect(kept.fadeConfig, isNotNull);
    });

    test('widget config copyWith clears fadeConfig too', () {
      final config = WidgetSpoilerConfig.defaultConfig();
      expect(config.copyWith(fadeConfig: null).fadeConfig, isNull);
      expect(config.copyWith().fadeConfig, isNotNull);
    });

    test('constructor default is non-null but explicit null wins', () {
      expect(
        SpoilerConfig(isEnabled: true, enableGestureReveal: false).fadeConfig,
        isNotNull,
      );
      expect(
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: false,
          fadeConfig: null,
        ).fadeConfig,
        isNull,
      );
    });
  });
}
