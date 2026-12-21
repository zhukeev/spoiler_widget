import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// What the playground hides.
enum PlaygroundContent {
  line('Text line'),
  paragraph('Paragraph'),
  field('Text field'),
  photo('Photo'),
  fullScreen('Full screen');

  const PlaygroundContent(this.label);

  final String label;

  /// Text content goes through the text wrappers, media through
  /// [SpoilerOverlay] — they take different configs and defaults.
  bool get isText => this == line || this == paragraph || this == field;
}

/// What covers it.
enum PlaygroundEffect {
  dust('Dust'),
  shapes('Shapes'),
  sequins('Sequins'),
  bokeh('Bokeh'),
  liquidMetal('Liquid metal'),
  glitch('Glitch'),
  mosaic('Mosaic'),
  spectrum('Spectrum');

  const PlaygroundEffect(this.label);

  final String label;

  /// The full-cover shader presets: one procedural surface instead of
  /// particles, so only color, density and size reach them.
  bool get isCover =>
      this == bokeh ||
      this == liquidMetal ||
      this == glitch ||
      this == mosaic ||
      this == spectrum;
}

enum PlaygroundShape {
  circle('Circle'),
  star('Star'),
  snowflake('Snow'),
  dollar(r'$');

  const PlaygroundShape(this.label);

  final String label;

  ParticlePathPreset get preset => switch (this) {
    circle => ParticlePathPreset.circle,
    star => ParticlePathPreset.star,
    snowflake => ParticlePathPreset.snowflake,
    dollar => ParticlePathPreset.dollar,
  };
}

/// Particle color choices. [matchText] follows the hidden text's own
/// color and is offered for text content only.
enum PlaygroundColor {
  white('White', Colors.white),
  gold('Gold', Color(0xFFFFC94D)),
  ink('Ink', Color(0xFF20242C)),
  green('Green', Color(0xFF85BB65)),
  matchText('Match text', Colors.white);

  const PlaygroundColor(this.label, this.color);

  final String label;
  final Color color;
}

/// The three states of [SpoilerBehavior.reduceMotion].
enum PlaygroundReduceMotion {
  system('System'),
  on('On'),
  off('Off');

  const PlaygroundReduceMotion(this.label);

  final String label;

  bool? get value => switch (this) {
    system => null,
    on => true,
    off => false,
  };
}

/// Every knob of the playground, and the two things derived from them:
/// the config the preview runs on and the Dart code that reproduces it.
class PlaygroundState {
  // ---- content -----------------------------------------------------------
  PlaygroundContent content = PlaygroundContent.paragraph;
  bool dark = true;
  double fontSize = 22;
  double blurSigma = 30;

  /// Line and paragraph only: a `SelectableText` child, to try
  /// [disableSelection] on.
  bool selectable = false;

  /// Text field only: `||bars||` typed into the field become a spoiler
  /// as they close ([SpoilerEditingController.convertTypedMarkup]).
  bool convertTypedMarkup = true;

  /// The paragraph, as markup — edited in the Content tab.
  String markup =
      'The killer is ||the butler||. He hid ||the letter|| under '
      '||the lighthouse stairs|| before anyone woke up.';

  // ---- effect ------------------------------------------------------------
  PlaygroundEffect effect = PlaygroundEffect.dust;
  // Text starts with particles in its own color: they read on a dark
  // and on a light backdrop alike.
  PlaygroundColor color = PlaygroundColor.matchText;

  // dust
  ParticleRenderBackend backend = ParticleRenderBackend.atlas;
  double dustDensity = 0.3;
  double dustSize = 1.6;
  double dustDrift = 10;
  double dustLifetime = 1;
  double rippleInterval = 2.5;
  double rippleStrength = 1;
  double rippleSpeed = 320;
  double rippleWidth = 14;

  // shapes
  PlaygroundShape shape = PlaygroundShape.star;
  double shapeDensity = 0.3;
  double shapeSize = 8;

  // sequins
  double sequinDensity = 0.12;
  double sequinSize = 12;
  double sequinSpeed = 40;

  // cover shaders
  double coverDensity = 0.5;
  double coverSize = 1.6;

  // ---- behavior ----------------------------------------------------------
  SpoilerRevealGesture gesture = SpoilerRevealGesture.tap;
  SpoilerRevealMode revealMode = SpoilerRevealMode.individual;
  bool fade = true;
  SpoilerTransitionShape fadeShape = SpoilerTransitionShape.circle;
  double fadeDurationMs = 550;
  double fadePadding = 3;
  double fadeEdge = 20;
  bool autoHide = false;
  double autoHideSeconds = 3;
  bool hideOnAppBackground = false;
  PlaygroundReduceMotion reduceMotion = PlaygroundReduceMotion.off;
  bool freeze = false;
  double freezeSeconds = 10;
  bool pauseWhenOffscreen = false;
  bool haptics = false;
  bool keyboardReveal = false;
  bool disableSelection = false;

  // ---- derived -----------------------------------------------------------

  /// Dust and shapes run on the CPU backends unless the shader renderer
  /// is picked; a shape preset always routes away from the shader.
  static const _dustDefaults = ParticleConfig();

  /// Text reads best under much denser dust than a photo does — the
  /// library's own defaults differ the same way.
  double get _defaultDustDensity => content.isText ? 0.3 : 0.07;

  /// Call after [content] changes between text and media.
  void adoptContentDefaults() {
    dustDensity = _defaultDustDensity;
    shapeDensity = _defaultDustDensity;
    if (content.isText) {
      if (color == PlaygroundColor.white) color = PlaygroundColor.matchText;
    } else {
      if (color == PlaygroundColor.matchText) color = PlaygroundColor.white;
    }
  }

  /// Scratch needs a cover the render pipeline can erase — only
  /// [SpoilerOverlay] has one. On text it would fall back to a tap.
  SpoilerRevealGesture get effectiveGesture =>
      content.isText && gesture == SpoilerRevealGesture.scratch
      ? SpoilerRevealGesture.tap
      : gesture;

  bool get matchTextColor =>
      content.isText && color == PlaygroundColor.matchText;

  /// The backend to force for the preview, or null to let the library
  /// choose (shader effects pick their own).
  ParticleRenderBackend? get forcedBackend => switch (effect) {
    PlaygroundEffect.dust =>
      backend == ParticleRenderBackend.shader ? null : backend,
    PlaygroundEffect.shapes =>
      backend == ParticleRenderBackend.vector
          ? ParticleRenderBackend.vector
          : ParticleRenderBackend.atlas,
    _ => null,
  };

  // Shape specks are several pixels across. At a dust density they would
  // overlap into a noise wall, so the density is rescaled by the squared
  // size ratio: the slider keeps meaning "how full", at any shape size.
  double get _shapeEffectiveDensity =>
      shapeDensity *
      (_dustDefaults.maxParticleSize * _dustDefaults.maxParticleSize) /
      (shapeSize * shapeSize);

  ParticleConfig get particleConfig => switch (effect) {
    PlaygroundEffect.dust => ParticleConfig(
      density: dustDensity,
      color: color.color,
      maxParticleSize: dustSize,
      maxDriftSpeed: dustDrift,
      lifetime: dustLifetime,
      rippleInterval: rippleInterval,
      rippleStrength: rippleStrength,
      rippleSpeed: rippleSpeed,
      rippleWidth: rippleWidth,
    ),
    PlaygroundEffect.shapes => ParticleConfig(
      density: _shapeEffectiveDensity,
      color: color.color,
      maxParticleSize: shapeSize,
      maxDriftSpeed: dustDrift,
      lifetime: dustLifetime,
      rippleInterval: rippleInterval,
      rippleStrength: rippleStrength,
      rippleSpeed: rippleSpeed,
      rippleWidth: rippleWidth,
      shapePreset: shape.preset,
    ),
    PlaygroundEffect.sequins => ParticleConfig.sequins(
      density: sequinDensity,
      color: color.color,
      maxParticleSize: sequinSize,
      maxDriftSpeed: sequinSpeed,
    ),
    _ => ParticleConfig(
      density: coverDensity,
      color: color.color,
      maxParticleSize: coverSize,
    ),
  };

  ShaderConfig? get shaderConfig => switch (effect) {
    PlaygroundEffect.dust =>
      backend == ParticleRenderBackend.shader ? ShaderConfig.particles() : null,
    PlaygroundEffect.shapes => null,
    PlaygroundEffect.sequins => ShaderConfig.sequins(),
    PlaygroundEffect.bokeh => ShaderConfig.bokehCover(),
    PlaygroundEffect.liquidMetal => ShaderConfig.liquidMetal(),
    PlaygroundEffect.glitch => ShaderConfig.glitchStripes(),
    PlaygroundEffect.mosaic => ShaderConfig.mosaicCensor(),
    PlaygroundEffect.spectrum => ShaderConfig.liquidSpectrum(),
  };

  // A null fadeConfig is the "no transition" switch. copyWith can't null
  // a field, so the configs below are always built fresh.
  FadeConfig? get fadeConfig => fade
      ? FadeConfig(
          padding: fadePadding,
          edgeThickness: fadeEdge,
          duration: Duration(milliseconds: fadeDurationMs.round()),
          shape: fadeShape,
        )
      : null;

  SpoilerBehavior get behavior => SpoilerBehavior(
    revealGesture: effectiveGesture,
    autoHideAfter: autoHide
        ? Duration(milliseconds: (autoHideSeconds * 1000).round())
        : null,
    hideOnAppBackground: hideOnAppBackground,
    reduceMotion: reduceMotion.value,
    freezeAfter: freeze
        ? Duration(milliseconds: (freezeSeconds * 1000).round())
        : null,
    pauseWhenOffscreen: pauseWhenOffscreen,
    hapticFeedback: haptics,
    keyboardReveal: keyboardReveal,
  );

  /// Config for [SpoilerTextWrapper]. [ranges] is null for a line that is
  /// hidden whole.
  TextSpoilerConfig textConfig({
    List<TextRange>? ranges,
    ValueChanged<SpoilerPhase>? onPhaseChanged,
    void Function(int index, bool hidden)? onRangeVisibilityChanged,
  }) => TextSpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
    textRanges: ranges,
    revealMode: ranges == null ? SpoilerRevealMode.together : revealMode,
    matchTextColor: matchTextColor,
    disableSelectionWhileHidden: disableSelection,
    particleConfig: particleConfig,
    shaderConfig: shaderConfig,
    fadeConfig: fadeConfig,
    behavior: behavior,
    onPhaseChanged: onPhaseChanged,
    onRangeVisibilityChanged: onRangeVisibilityChanged,
  );

  /// Config for [SpoilerTextFieldWrapper].
  SpoilerConfig fieldConfig({ValueChanged<SpoilerPhase>? onPhaseChanged}) =>
      SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        particleConfig: particleConfig,
        shaderConfig: shaderConfig,
        fadeConfig: fadeConfig,
        behavior: behavior,
        onPhaseChanged: onPhaseChanged,
      );

  /// Config for [SpoilerOverlay].
  WidgetSpoilerConfig widgetConfig({
    ValueChanged<SpoilerPhase>? onPhaseChanged,
  }) => WidgetSpoilerConfig(
    imageFilter: ImageFilter.blur(
      sigmaX: blurSigma,
      sigmaY: blurSigma,
      // Clamp keeps the blur from pulling transparent pixels in at the
      // edges, which would show the photo's outline through the cover.
      tileMode: TileMode.clamp,
    ),
    isEnabled: true,
    enableGestureReveal: true,
    particleConfig: particleConfig,
    shaderConfig: shaderConfig,
    fadeConfig: fadeConfig,
    behavior: behavior,
    onPhaseChanged: onPhaseChanged,
  );

  // ---- code --------------------------------------------------------------

  /// The current setup as paste-ready Dart. Only values that differ from
  /// the library defaults are written out.
  String get code {
    final config = switch (content) {
      PlaygroundContent.line ||
      PlaygroundContent.paragraph => _textConfigCode(),
      PlaygroundContent.field => _fieldConfigCode(),
      PlaygroundContent.photo ||
      PlaygroundContent.fullScreen => _widgetConfigCode(),
    };
    final lines = switch (content) {
      PlaygroundContent.line => [
        'SpoilerTextWrapper(',
        ..._indent(_labelled('config', config)),
        "  child: $_textWidget('Tap to reveal the ending'),",
        ')',
      ],
      PlaygroundContent.paragraph => [
        'final parsed = SpoilerMarkup.parse(${_string(markup)});',
        '',
        'SpoilerTextWrapper(',
        ..._indent(_labelled('config', config)),
        '  child: $_textWidget(parsed.text),',
        ')',
      ],
      PlaygroundContent.field => [
        'final controller = SpoilerEditingController.fromMarkup(',
        "  'pin: ||4921||',",
        if (convertTypedMarkup) '  convertTypedMarkup: true,',
        ');',
        '',
        'SpoilerTextFieldWrapper(',
        '  controller: controller,',
        ..._indent(_labelled('config', config)),
        '  builder: (context, contextMenuBuilder) => TextField(',
        '    controller: controller,',
        '    contextMenuBuilder: contextMenuBuilder,',
        '  ),',
        ')',
      ],
      PlaygroundContent.photo || PlaygroundContent.fullScreen => [
        'SpoilerOverlay(',
        ..._indent(_labelled('config', config)),
        '  child: photo,',
        ')',
      ],
    };
    return lines.join('\n');
  }

  String get _textWidget => selectable ? 'SelectableText' : 'Text';

  List<String> _textConfigCode() => [
    'TextSpoilerConfig(',
    '  enableGestureReveal: true,',
    if (content == PlaygroundContent.paragraph) ...[
      '  textRanges: parsed.mask.ranges,',
      if (revealMode == SpoilerRevealMode.individual)
        '  revealMode: SpoilerRevealMode.individual,',
    ],
    if (matchTextColor) '  matchTextColor: true,',
    if (disableSelection) '  disableSelectionWhileHidden: true,',
    ..._indent(
      _sharedConfigCode(
        // TextSpoilerConfig's own particle default
        defaults: const ParticleConfig(density: 0.3, color: Colors.white70),
      ),
    ),
    ')',
  ];

  List<String> _fieldConfigCode() => [
    'SpoilerConfig(',
    '  isEnabled: true,',
    '  enableGestureReveal: true,',
    ..._indent(_sharedConfigCode(defaults: _dustDefaults)),
    ')',
  ];

  List<String> _widgetConfigCode() => [
    'WidgetSpoilerConfig(',
    '  imageFilter: ImageFilter.blur(',
    '    sigmaX: ${_num(blurSigma)},',
    '    sigmaY: ${_num(blurSigma)},',
    '    tileMode: TileMode.clamp,',
    '  ),',
    '  enableGestureReveal: true,',
    ..._indent(_sharedConfigCode(defaults: _dustDefaults)),
    ')',
  ];

  /// particleConfig / shaderConfig / fadeConfig / behavior — the part
  /// every config type shares.
  List<String> _sharedConfigCode({required ParticleConfig defaults}) {
    final particle = _particleCode(defaults);
    final shader = _shaderCode;
    final behaviorLines = _behaviorCode;
    return [
      ...particle,
      if (shader != null) 'shaderConfig: $shader,',
      ..._fadeCode,
      if (behaviorLines.isNotEmpty) ...[
        'behavior: const SpoilerBehavior(',
        for (final line in behaviorLines) '  $line,',
        '),',
      ],
    ];
  }

  List<String> _particleCode(ParticleConfig defaults) {
    final p = particleConfig;
    final sequins = effect == PlaygroundEffect.sequins;
    final d = sequins ? const ParticleConfig.sequins() : defaults;
    final fields = <String>[
      if (p.density != d.density) 'density: ${_num(p.density)}',
      if (!matchTextColor && p.color != d.color) 'color: ${_color(p.color)}',
      if (p.maxParticleSize != d.maxParticleSize)
        'maxParticleSize: ${_num(p.maxParticleSize)}',
      if (!effect.isCover) ...[
        if (p.maxDriftSpeed != d.maxDriftSpeed)
          'maxDriftSpeed: ${_num(p.maxDriftSpeed)}',
        if (p.lifetime != d.lifetime) 'lifetime: ${_num(p.lifetime)}',
        if (p.rippleInterval != d.rippleInterval)
          'rippleInterval: ${_num(p.rippleInterval)}',
        if (p.rippleStrength != d.rippleStrength)
          'rippleStrength: ${_num(p.rippleStrength)}',
        if (p.rippleSpeed != d.rippleSpeed)
          'rippleSpeed: ${_num(p.rippleSpeed)}',
        if (p.rippleWidth != d.rippleWidth)
          'rippleWidth: ${_num(p.rippleWidth)}',
      ],
      if (effect == PlaygroundEffect.shapes)
        'shapePreset: ParticlePathPreset.${shape.name}',
    ];
    final constructor = sequins ? 'ParticleConfig.sequins' : 'ParticleConfig';
    // Sequins always need their own config: the text default is
    // dust-scale and would shrink the discs to pin-pricks.
    if (fields.isEmpty && !sequins) return const [];
    // A shape preset is a static final, not a constant.
    final isConst = effect != PlaygroundEffect.shapes;
    if (fields.isEmpty) return ['particleConfig: const $constructor(),'];
    return [
      'particleConfig: ${isConst ? 'const ' : ''}$constructor(',
      for (final field in fields) '  $field,',
      '),',
    ];
  }

  String? get _shaderCode => switch (effect) {
    PlaygroundEffect.dust =>
      backend == ParticleRenderBackend.shader
          ? 'ShaderConfig.particles()'
          : null,
    PlaygroundEffect.shapes => null,
    PlaygroundEffect.sequins => 'ShaderConfig.sequins()',
    PlaygroundEffect.bokeh => 'ShaderConfig.bokehCover()',
    PlaygroundEffect.liquidMetal => 'ShaderConfig.liquidMetal()',
    PlaygroundEffect.glitch => 'ShaderConfig.glitchStripes()',
    PlaygroundEffect.mosaic => 'ShaderConfig.mosaicCensor()',
    PlaygroundEffect.spectrum => 'ShaderConfig.liquidSpectrum()',
  };

  List<String> get _fadeCode {
    if (!fade) return const ['fadeConfig: null,'];
    final custom =
        fadeShape != SpoilerTransitionShape.circle ||
        fadeDurationMs.round() != 550 ||
        fadePadding != 3 ||
        fadeEdge != 20;
    if (!custom) return const [];
    return [
      'fadeConfig: const FadeConfig(',
      '  padding: ${_num(fadePadding)},',
      '  edgeThickness: ${_num(fadeEdge)},',
      if (fadeDurationMs.round() != 550)
        '  duration: Duration(milliseconds: ${fadeDurationMs.round()}),',
      if (fadeShape != SpoilerTransitionShape.circle)
        '  shape: SpoilerTransitionShape.${fadeShape.name},',
      '),',
    ];
  }

  List<String> get _behaviorCode => [
    if (effectiveGesture != SpoilerRevealGesture.tap)
      'revealGesture: SpoilerRevealGesture.${effectiveGesture.name}',
    if (autoHide)
      'autoHideAfter: Duration(milliseconds: '
          '${(autoHideSeconds * 1000).round()})',
    if (hideOnAppBackground) 'hideOnAppBackground: true',
    if (reduceMotion != PlaygroundReduceMotion.off)
      'reduceMotion: ${reduceMotion.value}',
    if (freeze)
      'freezeAfter: Duration(milliseconds: ${(freezeSeconds * 1000).round()})',
    if (pauseWhenOffscreen) 'pauseWhenOffscreen: true',
    if (haptics) 'hapticFeedback: true',
    if (keyboardReveal) 'keyboardReveal: true',
  ];

  static List<String> _labelled(String label, List<String> block) => [
    '$label: ${block.first}',
    ...block.sublist(1, block.length - 1),
    '${block.last},',
  ];

  static List<String> _indent(List<String> lines) => [
    for (final line in lines) '  $line',
  ];

  /// A double literal for [value]: two decimals from 1 up, three
  /// significant digits below (a small density keeps its value), trailing
  /// zeros dropped but always one digit after the point — `3.0`, never
  /// `3.`, which would not compile.
  static String _num(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(1);
    var text = value.abs() >= 1
        ? value.toStringAsFixed(2)
        : value.toStringAsPrecision(3);
    // toStringAsPrecision goes exponential below 1e-6: valid as it is.
    if (text.contains('e')) return text;
    text = text.replaceFirst(RegExp(r'0+$'), '');
    return text.endsWith('.') ? '${text}0' : text;
  }

  static String _color(Color color) {
    final hex = color
        .toARGB32()
        .toRadixString(16)
        .toUpperCase()
        .padLeft(8, '0');
    return 'const Color(0x$hex)';
  }

  /// A single-quoted Dart literal that evaluates to exactly [value]:
  /// quotes, backslashes, `$` and control characters (the markup field is
  /// multiline) are escaped.
  static String _string(String value) {
    final out = StringBuffer("'");
    for (final rune in value.runes) {
      switch (rune) {
        case 0x5C: // \
          out.write(r'\\');
        case 0x27: // '
          out.write(r"\'");
        case 0x24: // $
          out.write(r'\$');
        case 0x0A:
          out.write(r'\n');
        case 0x0D:
          out.write(r'\r');
        case 0x09:
          out.write(r'\t');
        default:
          if (rune < 0x20 || rune == 0x7F) {
            out.write('\\u{${rune.toRadixString(16)}}');
          } else {
            out.writeCharCode(rune);
          }
      }
    }
    out.write("'");
    return out.toString();
  }
}
