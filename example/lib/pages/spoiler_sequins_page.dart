import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// `ShaderConfig.sequins()` — a pseudo-3D field of tumbling discs with lit
/// and shadowed faces, glints and out-of-focus bokeh. Shown as a full-bleed
/// cover and over inline text; tap either to reveal.
class SpoilerSequinsPage extends StatefulWidget {
  const SpoilerSequinsPage({super.key});

  @override
  State<SpoilerSequinsPage> createState() => _SpoilerSequinsPageState();
}

class _Palette {
  const _Palette(this.name, this.backdrop, this.sequins, this.ink);

  final String name;
  final List<Color> backdrop;
  final Color sequins;
  final Color ink;
}

const _palettes = [
  _Palette(
    'Ruby',
    [Color(0xFFF6120F), Color(0xFFD60606)],
    Colors.white,
    Colors.white,
  ),
  _Palette(
    'Midnight',
    [Color(0xFF0A1233), Color(0xFF1C2B6E)],
    Color(0xFFFFC94D),
    Colors.white,
  ),
  // Dark sequins on a light backdrop: the shader drops its glints, which
  // would only read as gray haze here.
  _Palette(
    'Paper',
    [Color(0xFFFFFFFF), Color(0xFFE9EDF3)],
    Color(0xFF20242C),
    Color(0xFF20242C),
  ),
];

class _SpoilerSequinsPageState extends State<SpoilerSequinsPage> {
  static const _defaults = ParticleConfig.sequins();

  _Palette _palette = _palettes.first;
  double _size = _defaults.maxParticleSize;
  double _density = _defaults.density;
  double _speed = _defaults.maxDriftSpeed;

  @override
  Widget build(BuildContext context) {
    final palette = _palette;

    return Scaffold(
      appBar: AppBar(title: const Text('Sequins (3D particles)')),
      backgroundColor: palette.backdrop.last,
      body: Column(
        children: [
          Expanded(
            child: SpoilerOverlay(
              config: WidgetSpoilerConfig(
                imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                enableGestureReveal: true,
                shaderConfig: ShaderConfig.sequins(),
                particleConfig: ParticleConfig.sequins(
                  color: palette.sequins,
                  maxParticleSize: _size,
                  density: _density,
                  maxDriftSpeed: _speed,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: palette.backdrop,
                  ),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.celebration, size: 72, color: palette.ink),
                      const SizedBox(height: 12),
                      Text(
                        'Surprise!',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Material(
            color: Colors.white,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _InlineText(palette: palette),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final option in _palettes)
                          ChoiceChip(
                            label: Text(option.name),
                            selected: option == palette,
                            onSelected: (_) =>
                                setState(() => _palette = option),
                          ),
                      ],
                    ),
                    _LabeledSlider(
                      label: 'Size',
                      value: _size,
                      min: 4,
                      max: 24,
                      display: _size.toStringAsFixed(0),
                      onChanged: (value) => setState(() => _size = value),
                    ),
                    _LabeledSlider(
                      label: 'Density',
                      value: _density,
                      min: 0.0003,
                      max: 0.006,
                      display: _density.toStringAsFixed(4),
                      onChanged: (value) => setState(() => _density = value),
                    ),
                    _LabeledSlider(
                      label: 'Speed',
                      value: _speed,
                      min: 0,
                      max: 120,
                      display: _speed.toStringAsFixed(0),
                      onChanged: (value) => setState(() => _speed = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The same shader over a line of text. Inside a line box the shader keeps
/// every disc and glint within the box, so the discs are sized from the
/// font — about a quarter of the font size, at the densest setting — and
/// it reads as glitter rather than as discs.
class _InlineText extends StatelessWidget {
  const _InlineText({required this.palette});

  static const double _fontSize = 18;
  static const double _discSize = _fontSize * 0.25;

  final _Palette palette;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.backdrop.last,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: SpoilerTextWrapper(
          config: TextSpoilerConfig(
            isEnabled: true,
            enableGestureReveal: true,
            shaderConfig: ShaderConfig.sequins(),
            particleConfig: ParticleConfig.sequins(
              color: palette.sequins,
              maxParticleSize: _discSize,
              density: 0.45 / (_discSize * _discSize),
              maxDriftSpeed: 18,
            ),
          ),
          child: Text(
            'Inline text hides under glitter too',
            style: TextStyle(fontSize: _fontSize, color: palette.ink),
          ),
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 64, child: Text(label)),
        Expanded(
          child: Slider(value: value, min: min, max: max, onChanged: onChanged),
        ),
        SizedBox(width: 56, child: Text(display, textAlign: TextAlign.end)),
      ],
    );
  }
}
