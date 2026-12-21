import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/drawer_host.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

// Float layout of ShaderConfig.particles: core (11) + density 11, size 12,
// speed 13, fade center 14-15, fade radius 16, isFading 17, edge 18,
// lifetime 19, useSprite 20, attractor 21-24, ripple config 25-27,
// ripple slots 28-39.
const _density = 11;
const _useSprite = 20;
const _attractor = 21;

SpoilerConfig _config({ShaderConfig? shader, double edgeThickness = 20}) =>
    SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      fadeConfig: FadeConfig(padding: 0, edgeThickness: edgeThickness),
      shaderConfig: shader,
    );

List<double> _uniforms(SpoilerConfig config, {Rect? rect}) =>
    config.shaderConfig!.onGetShaderUniforms!(
      rect ?? const Rect.fromLTWH(0, 0, 100, 26),
      0.0,
      0.0,
      Offset.zero,
      false,
      0.0,
      config,
    );

SpoilerContext _context(
  SpoilerConfig config, {
  Rect bounds = const Rect.fromLTWH(0, 0, 400, 260),
  List<Rect> rects = const [],
  ParticleAttractor? attractor,
}) => SpoilerContext(
  isFading: false,
  fadeRadius: 0,
  fadeCenter: Offset.zero,
  spoilerBounds: bounds,
  spoilerRects: rects,
  config: config,
  revealProgress: 0.5,
  attractor: attractor,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('cover shaders', () {
    final covers = {
      'bokehCover': ShaderConfig.bokehCover(),
      'liquidMetal': ShaderConfig.liquidMetal(),
      'glitchStripes': ShaderConfig.glitchStripes(),
      'mosaicCensor': ShaderConfig.mosaicCensor(),
      'liquidSpectrum': ShaderConfig.liquidSpectrum(),
    };
    for (final MapEntry(:key, :value) in covers.entries) {
      // ×10 sent 200 px for the default 20, fading a 26 px word box to ~1 %
      test('$key gets uEdgeThickness unscaled', () {
        final config = _config(shader: value, edgeThickness: 20);
        expect(_uniforms(config).last, 20.0);
      });
    }
  });

  group('uUseSprite', () {
    test('honours usesSpriteSampler on a renamed particle shader', () {
      final config = _config(
        shader: ShaderConfig.particles(
          customShaderPath: 'shaders/my_dust.frag',
          usesSpriteSampler: true,
        ),
      );
      expect(_uniforms(config)[_useSprite], 1.0);
    });

    test('usesSpriteSampler: false wins over the particles.frag name', () {
      final config = _config(
        shader: ShaderConfig.particles(
          customShaderPath: 'shaders/particles.frag',
          usesSpriteSampler: false,
        ),
      );
      expect(_uniforms(config)[_useSprite], 0.0);
    });

    test('falls back to the file name', () {
      final sprite = _config(
        shader: ShaderConfig.particles(
          customShaderPath: 'packages/spoiler_widget/shaders/particles.frag',
        ),
      );
      final nosprite = _config(
        shader: ShaderConfig.particles(
          customShaderPath:
              'packages/spoiler_widget/shaders/particles_nosprite.frag',
        ),
      );
      expect(_uniforms(sprite)[_useSprite], 1.0);
      expect(_uniforms(nosprite)[_useSprite], 0.0);
    });
  });

  group('dust uniform patching', () {
    const attractor = ParticleAttractor(
      center: Offset(40, 12),
      radius: 90,
      stiffness: 1,
    );

    test('a renamed particle shader still gets the attractor patched', () {
      final config = _config(
        shader: ShaderConfig.particles(customShaderPath: 'shaders/my.frag'),
      );
      expect(config.shaderConfig!.usesParticleUniforms, isTrue);
      final patched = ShaderSpoilerDrawer.debugParamsForShader(
        _uniforms(config),
        config,
        _context(config, attractor: attractor),
      );
      expect(patched.sublist(_attractor, _attractor + 4), [
        40.0,
        12.0,
        0.5,
        90.0,
      ]);
    });

    test('a foreign shader is left untouched', () {
      final config = _config(
        shader: ShaderConfig(
          customShaderPath: 'shaders/foreign.frag',
          onGetShaderUniforms: (_, _, _, _, _, _, _) => List.filled(40, 0.0),
        ),
      );
      expect(config.shaderConfig!.usesParticleUniforms, isFalse);
      final params = _uniforms(config);
      final patched = ShaderSpoilerDrawer.debugParamsForShader(
        params,
        config,
        _context(config, attractor: attractor),
      );
      expect(identical(patched, params), isTrue);
    });

    // The emission constants in particles.frag are tuned with the density
    // divided by the rects' share of the bounds (clamped at 0.15).
    test('density is scaled by the inverse rect coverage', () {
      final config = _config(shader: ShaderConfig.particles());
      final params = _uniforms(config);
      double densityFor(List<Rect> rects) =>
          ShaderSpoilerDrawer.debugParamsForShader(
            params,
            config,
            _context(
              config,
              bounds: const Rect.fromLTWH(0, 0, 100, 100),
              rects: rects,
            ),
          )[_density];
      final d = config.particleConfig.density;
      // Half the bounds covered: twice the density.
      expect(
        densityFor(const [Rect.fromLTWH(0, 0, 100, 50)]),
        closeTo(d * 2, 1e-9),
      );
      // Fully covered: unchanged.
      expect(
        densityFor(const [Rect.fromLTWH(0, 0, 100, 100)]),
        closeTo(d, 1e-9),
      );
      // A sliver: capped at 1 / 0.15.
      expect(
        densityFor(const [Rect.fromLTWH(0, 0, 10, 10)]),
        closeTo(d / 0.15, 1e-9),
      );
    });
  });

  test('adoptStateFrom carries the shape preset over', () {
    ParticleSpoilerDrawer.debugRandomSeed = 3;
    addTearDown(() => ParticleSpoilerDrawer.debugRandomSeed = null);
    final source = VectorSpoilerDrawer();
    addTearDown(source.dispose);
    source.initializeParticles(
      paths: [Path()..addRect(const Rect.fromLTWH(0, 0, 120, 40))],
      config: SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: false,
        particleConfig: ParticleConfig(
          density: 0.2,
          maxParticleSize: 6,
          maxDriftSpeed: 10,
          lifetime: 1,
          shapePreset: ParticlePathPreset.star,
        ),
      ),
    );

    final fallback = VectorSpoilerDrawer()..adoptStateFrom(source);
    addTearDown(fallback.dispose);
    expect(fallback.shapePreset, same(ParticlePathPreset.star));
    expect(fallback.particles, hasLength(source.particles.length));
    // respawns after the swap keep working off the adopted pools
    for (var i = 0; i < 120; i++) {
      fallback.update(1 / 60);
    }
    expect(fallback.particles, hasLength(source.particles.length));
  });

  // Shape presets only run on a sprite shader; usesSpriteSampler marks a
  // renamed copy as one, so the host must still try to load it.
  test('shape mode keeps a renamed shader marked usesSpriteSampler', () async {
    final logs = <String>[];
    final previous = debugSpoilerLogger;
    debugSpoilerLogger = logs.add;
    addTearDown(() => debugSpoilerLogger = previous);

    Future<List<String>> attempt({bool? usesSpriteSampler}) async {
      logs.clear();
      const rect = Rect.fromLTWH(0, 0, 100, 40);
      final host = SpoilerDrawerHost();
      host.syncGeometry(
        subPaths: [Path()..addRect(rect)],
        rects: const [rect],
        config: SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: false,
          particleConfig: ParticleConfig(
            density: 0.1,
            maxParticleSize: 6,
            maxDriftSpeed: 10,
            lifetime: 1,
            shapePreset: ParticlePathPreset.star,
          ),
          shaderConfig: ShaderConfig.particles(
            customShaderPath: 'shaders/missing_dust.frag',
            usesSpriteSampler: usesSpriteSampler,
          ),
        ),
      );
      host.initShaderIfNeeded();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      host.dispose();
      return List.of(logs);
    }

    expect(
      await attempt(usesSpriteSampler: true),
      contains(contains('Failed to load shader')),
    );
    expect(await attempt(), isNot(contains(contains('Failed to load shader'))));
  });
}
