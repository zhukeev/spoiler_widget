import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:spoiler_widget/src/utils/spoiler_shader_renderer.dart';

/// Parameters of the fluted (reeded) glass cover, and the loader of its
/// refraction shader.
///
/// On Impeller, where [ui.ImageFilter.isShaderFilterSupported] is true,
/// the covered content is refracted through vertical ribs by
/// `fluted_glass.frag`. Elsewhere (Skia, web) the cover falls back to
/// [fallbackFilter], a blur, with the rib lighting drawn on top.
///
/// Used through `WidgetSpoilerConfig.flutedGlass`.
@immutable
class FlutedGlass {
  const FlutedGlass({
    this.ribWidth = 14,
    this.refraction = 0.6,
    this.frost = 6,
    this.fallbackBlur = 12,
  });

  /// Width of one rib, in logical pixels.
  final double ribWidth;

  /// How strongly each rib squeezes and shifts the content, 0..1.
  final double refraction;

  /// Radius of the frost that softens the refracted content, in logical
  /// pixels.
  final double frost;

  /// Blur sigma used where shader filters are unsupported.
  final double fallbackBlur;

  static const String _assetPath =
      'packages/spoiler_widget/shaders/fluted_glass.frag';

  /// The blur used where shader filters are unsupported, and while the
  /// refraction shader loads.
  ui.ImageFilter get fallbackFilter => ui.ImageFilter.blur(
    sigmaX: fallbackBlur,
    sigmaY: fallbackBlur,
    // Clamp keeps transparent pixels from bleeding in at the edges.
    tileMode: TileMode.clamp,
  );

  /// Overrides [isSupported] — for tests.
  @visibleForTesting
  static bool? debugSupportedOverride;

  /// Whether this backend can run the refraction shader as an image
  /// filter (Impeller). Never construct one where this is false: it
  /// throws on Skia and the web.
  static bool get isSupported =>
      debugSupportedOverride ?? ui.ImageFilter.isShaderFilterSupported;

  /// Whether Impeller draws with Metal here. Its other backends are Vulkan
  /// and OpenGL ES, and the shader has to know the latter (see
  /// `fluted_glass.frag`).
  static bool get _drawsWithMetal =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  static bool _debugLoaded = false;

  /// Whether the refraction shader is loaded and warmed up.
  static bool get isLoaded => _program != null || _debugLoaded;

  /// Stands in for the refraction filter — for tests, which cannot run
  /// shaders. Used by [shaderFilter] once loaded.
  @visibleForTesting
  static ui.ImageFilter Function(
    FlutedGlass glass,
    Size size,
    Offset origin,
    double devicePixelRatio,
  )?
  debugShaderFilterBuilder;

  /// Marks the shader loaded without loading it — for tests.
  @visibleForTesting
  static void debugMarkLoaded() => _debugLoaded = true;

  /// Replaces the shader load in [precache] — for tests.
  @visibleForTesting
  static Future<void> Function()? debugLoader;

  /// Undoes [debugMarkLoaded] and [debugLoader] — for tests.
  @visibleForTesting
  static void debugReset() {
    _debugLoaded = false;
    debugLoader = null;
  }

  /// Loads the refraction shader and compiles it ahead of its first use.
  ///
  /// Call it at startup or before a screen with fluted glass, so the
  /// glass shows refraction from its first frame instead of the blur
  /// fallback. A no-op where [isSupported] is false.
  static Future<void> precache() {
    if (!isSupported || isLoaded) return SynchronousFuture(null);
    return _loading ??= (debugLoader ?? _load)().whenComplete(
      () => _loading = null,
    );
  }

  static Future<void> _load() async {
    final program = await SpoilerShaderRenderer.loadProgram(_assetPath);
    if (program == null) return;
    try {
      await _warmUp(program);
    } catch (e) {
      debugPrint('FlutedGlass: could not warm up the shader. Error: $e');
      return;
    }
    _program = program;
  }

  /// Draws the filter once off screen. Impeller compiles a runtime effect
  /// on first use, and a shader filter used before then draws nothing in
  /// that frame — with nothing to repaint it, a still cover would stay
  /// blank.
  static Future<void> _warmUp(ui.FragmentProgram program) async {
    final shader = program.fragmentShader();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas
      ..saveLayer(null, Paint()..imageFilter = ui.ImageFilter.shader(shader))
      ..drawRect(
        const Rect.fromLTWH(0, 0, 8, 8),
        Paint()..color = const Color(0xFF808080),
      )
      ..restore();
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(8, 8);
      image.dispose();
    } finally {
      picture.dispose();
      shader.dispose();
    }
  }

  /// The refraction filter for a widget of [size] whose top-left is at
  /// [origin] in global logical coordinates, or `null` where shader
  /// filters are unsupported or the shader is not loaded yet.
  ///
  /// The shader works in screen pixels, so the filter has to be rebuilt
  /// when the widget moves.
  ui.ImageFilter? shaderFilter({
    required Size size,
    required Offset origin,
    required double devicePixelRatio,
  }) {
    if (!isSupported || !isLoaded) return null;
    final builder = debugShaderFilterBuilder;
    if (builder != null) {
      return builder(this, size, origin, devicePixelRatio);
    }
    final program = _program;
    if (program == null) return null;
    final dpr = devicePixelRatio;
    final shader = program.fragmentShader()
      // uSize — the engine fills it with the input size; set for clarity.
      ..setFloat(0, size.width * dpr)
      ..setFloat(1, size.height * dpr)
      // uOrigin — widget top-left in physical px
      ..setFloat(2, origin.dx * dpr)
      ..setFloat(3, origin.dy * dpr)
      // uRibWidth, uRefraction, uFrost
      ..setFloat(4, ribWidth * dpr)
      ..setFloat(5, refraction.clamp(0.0, 1.0))
      ..setFloat(6, frost * dpr)
      // uNotMetal
      ..setFloat(7, _drawsWithMetal ? 0 : 1);
    return ui.ImageFilter.shader(shader);
  }

  @override
  int get hashCode => Object.hash(ribWidth, refraction, frost, fallbackBlur);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FlutedGlass &&
          ribWidth == other.ribWidth &&
          refraction == other.refraction &&
          frost == other.frost &&
          fallbackBlur == other.fallbackBlur;
}
