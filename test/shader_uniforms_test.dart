import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/widget_spoiler_config.dart';

/// Counts the float slots consumed by `uniform` declarations in a GLSL
/// fragment shader. `sampler2D` uniforms use a separate index space and are
/// excluded.
int _floatUniformCount(String fragSource) {
  var count = 0;
  final pattern = RegExp(r'uniform\s+(float|vec2|vec3|vec4)\s+\w+\s*;');
  for (final match in pattern.allMatches(fragSource)) {
    count += switch (match.group(1)) {
      'float' => 1,
      'vec2' => 2,
      'vec3' => 3,
      'vec4' => 4,
      _ => 0,
    };
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Each built-in ShaderConfig must emit exactly as many floats as the
  // corresponding shader declares — otherwise uniforms shift and rendering
  // breaks silently (this is how the glitch_stripes mismatch shipped).
  final cases = <String, ShaderConfig>{
    'particles.frag': ShaderConfig.particles(
      customShaderPath: 'packages/spoiler_widget/shaders/particles.frag',
    ),
    'particles_nosprite.frag': ShaderConfig.particles(
      customShaderPath:
          'packages/spoiler_widget/shaders/particles_nosprite.frag',
    ),
    'bokeh_cover.frag': ShaderConfig.bokehCover(),
    'liquid_metal.frag': ShaderConfig.liquidMetal(),
    'glitch_stripes.frag': ShaderConfig.glitchStripes(),
    'mosaic_censor.frag': ShaderConfig.mosaicCensor(),
    'liquid_spectrum.frag': ShaderConfig.liquidSpectrum(),
    'sequins.frag': ShaderConfig.sequins(),
    'fluted_ribs.frag': ShaderConfig.flutedRibs(),
  };

  final config = WidgetSpoilerConfig.defaultConfig();
  const rect = Rect.fromLTWH(0, 0, 100, 50);

  for (final entry in cases.entries) {
    test('ShaderConfig uniforms match ${entry.key}', () {
      final fragFile = File('shaders/${entry.key}');
      expect(
        fragFile.existsSync(),
        isTrue,
        reason: 'shader asset missing: ${entry.key}',
      );

      final declaredFloats = _floatUniformCount(fragFile.readAsStringSync());
      final emitted = entry.value.onGetShaderUniforms!(
        rect,
        0.0,
        0.0,
        Offset.zero,
        false,
        1.0,
        config,
      );

      expect(
        emitted.length,
        declaredFloats,
        reason:
            '${entry.key} declares $declaredFloats float uniforms but the '
            'ShaderConfig emits ${emitted.length} values',
      );
    });
  }

  test('fluted ribs uniforms end with the rib width', () {
    final ribs = ShaderConfig.flutedRibs(ribWidth: 20);
    final base = ShaderConfig.mosaicCensor().onGetShaderUniforms!(
      rect,
      0,
      0,
      Offset.zero,
      false,
      0,
      config,
    );
    final emitted = ribs.onGetShaderUniforms!(
      rect,
      0,
      0,
      Offset.zero,
      false,
      0,
      config,
    );
    expect(emitted.length, base.length + 1);
    expect(emitted.last, 20);
    expect(ribs.customShaderPath, endsWith('fluted_ribs.frag'));
  });

  test('fluted ribs configs with the same width are equal', () {
    expect(
      ShaderConfig.flutedRibs(ribWidth: 18),
      ShaderConfig.flutedRibs(ribWidth: 18),
    );
    expect(
      ShaderConfig.flutedRibs(ribWidth: 18),
      isNot(ShaderConfig.flutedRibs(ribWidth: 20)),
    );
  });
}
