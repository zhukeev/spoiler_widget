import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// Live parameter playground: every ParticleConfig + FadeConfig knob in one
/// place, with the preview rebuilding on each change. Exists so tuning
/// questions ("is the fade too fast?", "what ripple width reads right?")
/// can be answered on-device in seconds instead of edit-rebuild cycles.
class SpoilerDebugPage extends StatefulWidget {
  const SpoilerDebugPage({super.key});

  @override
  State<SpoilerDebugPage> createState() => _SpoilerDebugPageState();
}

class _SpoilerDebugPageState extends State<SpoilerDebugPage> {
  // particle params
  double _density = 0.07;
  double _maxParticleSize = 1.6;
  double _maxDriftSpeed = 10.0;
  double _lifetime = 1.0;
  double _rippleSpeed = 320.0;
  double _rippleWidth = 14.0;
  double _rippleStrength = 1.0;
  double _rippleInterval = 2.5;
  double _rippleCount = 1;
  double _maxConcurrentRipples = 3;

  // fade params
  bool _fadeEnabled = true;
  double _fadeDurationMs = 550;
  double _fadePadding = 8;
  double _fadeEdgeThickness = 20;

  SpoilerTransitionShape _fadeShape = SpoilerTransitionShape.circle;
  SpoilerRevealGesture _gesture = SpoilerRevealGesture.tap;
  ParticlePathPreset? _shape;
  ParticleRenderBackend _backend = ParticleRenderBackend.atlas;
  int _rebuildGeneration = 0;

  @override
  void initState() {
    super.initState();
    _applyBackend(_backend);
  }

  @override
  void dispose() {
    debugForcedParticleBackend = null;
    super.dispose();
  }

  void _applyBackend(ParticleRenderBackend backend) {
    _backend = backend;
    debugForcedParticleBackend = backend == ParticleRenderBackend.shader
        ? null
        : backend;
  }

  bool get _shapeMode => _shape != null;

  // Shape specks are clamped to 4-12px — at the dust density they spawn
  // several particles per speck-width and overlap into a noise wall where
  // no glyph can read. Normalizing density by the squared size ratio
  // keeps the coverage fraction constant, so shapes stay individually
  // readable at any size.
  double get _effectiveDensity {
    if (!_shapeMode) return _density;
    final size = _maxParticleSize.clamp(4.0, 12.0);
    const dustReference = 1.6;
    return _density * (dustReference * dustReference) / (size * size);
  }

  ParticleConfig get _particleConfig => ParticleConfig(
    // Dollar-bill green for the $ preset — sells the glyph at a glance.
    color: _shape == ParticlePathPreset.dollar
        ? const Color(0xFF85BB65)
        : Colors.white,
    density: _effectiveDensity,
    maxParticleSize: _shapeMode
        ? _maxParticleSize.clamp(4.0, 12.0)
        : _maxParticleSize,
    maxDriftSpeed: _maxDriftSpeed,
    lifetime: _lifetime,
    rippleSpeed: _rippleSpeed,
    rippleWidth: _rippleWidth,
    rippleStrength: _rippleStrength,
    rippleInterval: _rippleInterval,
    rippleCount: _rippleCount.round(),
    maxConcurrentRipples: _maxConcurrentRipples.round(),
    shapePreset: _shape,
  );

  // null fadeConfig IS the fade kill-switch — the 1.x
  // `enableFadeAnimation: false` equivalent. copyWith can't null a field,
  // so configs that need no-fade must be built fresh like this.
  FadeConfig? get _fadeConfig => _fadeEnabled
      ? FadeConfig(
          padding: _fadePadding,
          edgeThickness: _fadeEdgeThickness,
          duration: Duration(milliseconds: _fadeDurationMs.round()),
          shape: _fadeShape,
        )
      : null;

  /// The current knobs as paste-ready Dart — only values that differ
  /// from the library defaults are emitted.
  String get _configCode {
    final p = _particleConfig;
    const d = ParticleConfig();
    final particle = <String>[
      if (p.density != d.density) 'density: ${_num(p.density)}',
      if (p.color != d.color)
        'color: const Color(0x${p.color.toARGB32().toRadixString(16).toUpperCase()})',
      if (p.maxParticleSize != d.maxParticleSize)
        'maxParticleSize: ${_num(p.maxParticleSize)}',
      if (p.maxDriftSpeed != d.maxDriftSpeed)
        'maxDriftSpeed: ${_num(p.maxDriftSpeed)}',
      if (p.lifetime != d.lifetime) 'lifetime: ${_num(p.lifetime)}',
      if (p.rippleSpeed != d.rippleSpeed) 'rippleSpeed: ${_num(p.rippleSpeed)}',
      if (p.rippleWidth != d.rippleWidth) 'rippleWidth: ${_num(p.rippleWidth)}',
      if (p.rippleStrength != d.rippleStrength)
        'rippleStrength: ${_num(p.rippleStrength)}',
      if (p.rippleInterval != d.rippleInterval)
        'rippleInterval: ${_num(p.rippleInterval)}',
      if (p.rippleCount != d.rippleCount) 'rippleCount: ${p.rippleCount}',
      if (p.maxConcurrentRipples != d.maxConcurrentRipples)
        'maxConcurrentRipples: ${p.maxConcurrentRipples}',
      if (_shape != null) 'shapePreset: ${_shapeCode(_shape!)}',
    ];
    final fade = _fadeConfig;
    final lines = <String>[
      'WidgetSpoilerConfig(',
      '  imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),',
      '  enableGestureReveal: true,',
      if (particle.isNotEmpty) ...[
        '  particleConfig: const ParticleConfig(',
        for (final line in particle) '    $line,',
        '  ),',
      ],
      if (fade == null)
        '  fadeConfig: null,'
      else ...[
        '  fadeConfig: const FadeConfig(',
        '    padding: ${_num(fade.padding)},',
        '    edgeThickness: ${_num(fade.edgeThickness)},',
        '    duration: Duration(milliseconds: ${fade.duration!.inMilliseconds}),',
        if (fade.shape != SpoilerTransitionShape.circle)
          '    shape: SpoilerTransitionShape.${fade.shape.name},',
        '  ),',
      ],
      if (_shaderConfig != null) '  shaderConfig: ShaderConfig.particles(),',
      if (_gesture != SpoilerRevealGesture.tap) ...[
        '  behavior: const SpoilerBehavior(',
        '    revealGesture: SpoilerRevealGesture.${_gesture.name},',
        '  ),',
      ],
      ')',
    ];
    return lines.join('\n');
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(1) : v.toStringAsFixed(2);

  static String _shapeCode(ParticlePathPreset shape) {
    if (shape == ParticlePathPreset.circle) return 'ParticlePathPreset.circle';
    if (shape == ParticlePathPreset.star) return 'ParticlePathPreset.star';
    if (shape == ParticlePathPreset.snowflake) {
      return 'ParticlePathPreset.snowflake';
    }
    return 'ParticlePathPreset.dollar';
  }

  Future<void> _copyConfig() async {
    final code = _configCode;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Copied to clipboard'),
        content: SingleChildScrollView(
          child: SelectableText(
            code,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  ShaderConfig? get _shaderConfig =>
      _backend == ParticleRenderBackend.shader && !_shapeMode
      ? ShaderConfig.particles()
      : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Playground'),
        actions: [
          TextButton.icon(
            onPressed: _copyConfig,
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copy config'),
          ),
        ],
      ),
      backgroundColor: const Color(0xFF101014),
      body: Column(
        children: [
          // preview
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SpoilerOverlay(
                key: ValueKey('preview-$_rebuildGeneration'),
                // Constructed fresh, not copyWith: only an explicit
                // constructor null can clear fadeConfig (copyWith treats
                // null as keep-current).
                config: WidgetSpoilerConfig(
                  imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                  isEnabled: true,
                  enableGestureReveal: true,
                  particleConfig: _particleConfig,
                  fadeConfig: _fadeConfig,
                  shaderConfig: _shaderConfig,
                  behavior: SpoilerBehavior(revealGesture: _gesture),
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF7C4DFF), Color(0xFF2196F3)],
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      'TAP ME',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // controls
          Expanded(
            flex: 6,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _section('Render'),
                _shapeBackendRow(),
                _section('Emission'),
                _slider(
                  'density',
                  _density,
                  0.01,
                  0.4,
                  (v) => _density = v,
                  digits: 2,
                ),
                _slider(
                  'particle size',
                  _maxParticleSize,
                  0.5,
                  12,
                  (v) => _maxParticleSize = v,
                  digits: 1,
                ),
                _slider(
                  'drift speed',
                  _maxDriftSpeed,
                  0,
                  50,
                  (v) => _maxDriftSpeed = v,
                  digits: 0,
                ),
                _slider(
                  'lifetime s',
                  _lifetime,
                  0.3,
                  5,
                  (v) => _lifetime = v,
                  digits: 1,
                ),
                _section('Waves / shockwaves'),
                _slider(
                  'ripple speed',
                  _rippleSpeed,
                  0,
                  800,
                  (v) => _rippleSpeed = v,
                  digits: 0,
                ),
                _slider(
                  'ripple width',
                  _rippleWidth,
                  1,
                  60,
                  (v) => _rippleWidth = v,
                  digits: 0,
                ),
                _slider(
                  'ripple strength',
                  _rippleStrength,
                  0,
                  3,
                  (v) => _rippleStrength = v,
                  digits: 1,
                ),
                _slider(
                  'wave count/round',
                  _rippleCount,
                  1,
                  8,
                  (v) => _rippleCount = v,
                  digits: 0,
                ),
                _slider(
                  'max concurrent',
                  _maxConcurrentRipples,
                  0,
                  8,
                  (v) => _maxConcurrentRipples = v,
                  digits: 0,
                ),
                _slider(
                  'ripple interval s',
                  _rippleInterval,
                  0,
                  8,
                  (v) => _rippleInterval = v,
                  digits: 1,
                ),
                _section('Reveal gesture'),
                _enumRow<SpoilerRevealGesture>(
                  SpoilerRevealGesture.values,
                  _gesture,
                  (v) => _gesture = v,
                  Colors.pinkAccent,
                ),
                _section('Fade'),
                _fadeRow(),
                if (_fadeEnabled) ...[
                  _enumRow<SpoilerTransitionShape>(
                    SpoilerTransitionShape.values,
                    _fadeShape,
                    (v) => _fadeShape = v,
                    Colors.lightGreenAccent,
                  ),
                  _slider(
                    'fade duration ms',
                    _fadeDurationMs,
                    100,
                    1500,
                    (v) => _fadeDurationMs = v,
                    digits: 0,
                  ),
                  _slider(
                    'fade padding',
                    _fadePadding,
                    0,
                    40,
                    (v) => _fadePadding = v,
                    digits: 0,
                  ),
                  _slider(
                    'fade edge thickness',
                    _fadeEdgeThickness,
                    0,
                    60,
                    (v) => _fadeEdgeThickness = v,
                    digits: 0,
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _shapeBackendRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<int>(
          style: _segStyle(Colors.amber),
          segments: const [
            ButtonSegment(value: 0, label: Text('Dust')),
            ButtonSegment(value: 1, label: Text('Circle')),
            ButtonSegment(value: 2, label: Text('Star')),
            ButtonSegment(value: 3, label: Text('Snow')),
            ButtonSegment(value: 4, label: Text(r'$')),
          ],
          selected: {
            _shape == null
                ? 0
                : _shape == ParticlePathPreset.circle
                ? 1
                : _shape == ParticlePathPreset.star
                ? 2
                : _shape == ParticlePathPreset.snowflake
                ? 3
                : 4,
          },
          onSelectionChanged: (sel) => _rebuild(() {
            _shape = switch (sel.first) {
              1 => ParticlePathPreset.circle,
              2 => ParticlePathPreset.star,
              3 => ParticlePathPreset.snowflake,
              4 => ParticlePathPreset.dollar,
              _ => null,
            };
            // Entering shape mode at dust sizes renders glyphs too small
            // to read — jump the slider to a legible default once.
            if (_shapeMode && _maxParticleSize < 6.0) {
              _maxParticleSize = 8.0;
            }
            if (_shapeMode &&
                (_backend == ParticleRenderBackend.vertices ||
                    _backend == ParticleRenderBackend.shader)) {
              _applyBackend(ParticleRenderBackend.atlas);
            }
          }),
        ),
        const SizedBox(height: 8),
        SegmentedButton<ParticleRenderBackend>(
          style: _segStyle(Colors.cyanAccent),
          segments: [
            const ButtonSegment(
              value: ParticleRenderBackend.atlas,
              label: Text('Atlas'),
            ),
            ButtonSegment(
              value: ParticleRenderBackend.vertices,
              label: const Text('Mesh'),
              enabled: !_shapeMode,
            ),
            const ButtonSegment(
              value: ParticleRenderBackend.vector,
              label: Text('Vector'),
            ),
            const ButtonSegment(
              value: ParticleRenderBackend.shader,
              label: Text('Shader'),
            ),
          ],
          selected: {_backend},
          onSelectionChanged: (sel) => _rebuild(() => _applyBackend(sel.first)),
        ),
      ],
    );
  }

  Widget _enumRow<T extends Enum>(
    List<T> values,
    T selected,
    void Function(T) set,
    Color accent,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<T>(
          style: _segStyle(accent),
          showSelectedIcon: false,
          segments: [
            for (final value in values)
              ButtonSegment(value: value, label: Text(value.name)),
          ],
          selected: {selected},
          onSelectionChanged: (sel) => _rebuild(() => set(sel.first)),
        ),
      ),
    );
  }

  Widget _fadeRow() {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          const Text(
            'fade animation',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const Spacer(),
          Switch(
            value: _fadeEnabled,
            onChanged: (v) => _rebuild(() => _fadeEnabled = v),
          ),
        ],
      ),
    );
  }

  ButtonStyle _segStyle(Color accent) {
    return SegmentedButton.styleFrom(
      backgroundColor: const Color(0xFF1E1E1E),
      foregroundColor: Colors.white54,
      selectedBackgroundColor: accent.withValues(alpha: 0.2),
      selectedForegroundColor: accent,
      textStyle: const TextStyle(fontSize: 11),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 2),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: Colors.white38,
          fontSize: 10,
          letterSpacing: 1.6,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    void Function(double) set, {
    required int digits,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: (v) => setState(() => set(v)),
            onChangeEnd: (_) => _rebuild(() {}),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            value.toStringAsFixed(digits),
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ),
      ],
    );
  }

  // Particle emission only re-initializes when the config identity changes
  // — a fresh config is built every frame anyway, but the key bump forces
  // the whole overlay to reconstruct so no stale drawer survives.
  void _rebuild(VoidCallback mutate) {
    setState(() {
      mutate();
      _rebuildGeneration++;
    });
  }
}
