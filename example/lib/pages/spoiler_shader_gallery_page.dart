import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// Every bundled `ShaderConfig` preset side by side, on the same content.
class SpoilerShaderGalleryPage extends StatelessWidget {
  const SpoilerShaderGalleryPage({super.key});

  static final _presets = <(String, String, ShaderConfig? Function())>[
    ('Atlas (no shader)', 'shaderConfig: null', () => null),
    ('Particles', 'ShaderConfig.particles()', ShaderConfig.particles),
    ('Bokeh cover', 'ShaderConfig.bokehCover()', ShaderConfig.bokehCover),
    ('Liquid metal', 'ShaderConfig.liquidMetal()', ShaderConfig.liquidMetal),
    (
      'Glitch stripes',
      'ShaderConfig.glitchStripes()',
      ShaderConfig.glitchStripes,
    ),
    ('Mosaic censor', 'ShaderConfig.mosaicCensor()', ShaderConfig.mosaicCensor),
    (
      'Liquid spectrum',
      'ShaderConfig.liquidSpectrum()',
      ShaderConfig.liquidSpectrum,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101014),
      appBar: AppBar(title: const Text('Shader presets')),
      body: GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.9,
        ),
        itemCount: _presets.length,
        itemBuilder: (context, i) {
          final (title, code, build) = _presets[i];
          return _PresetTile(title: title, code: code, shaderConfig: build());
        },
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.title,
    required this.code,
    required this.shaderConfig,
  });

  final String title;
  final String code;
  final ShaderConfig? shaderConfig;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SpoilerOverlay(
              config: WidgetSpoilerConfig(
                isEnabled: true,
                enableGestureReveal: true,
                imageFilter: ImageFilter.blur(
                  sigmaX: 18,
                  sigmaY: 18,
                  tileMode: TileMode.clamp,
                ),
                particleConfig: const ParticleConfig(
                  density: 0.05,
                  color: Colors.white,
                  maxParticleSize: 1.6,
                ),
                shaderConfig: shaderConfig,
              ),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF7B2FF7),
                      Color(0xFFF107A3),
                      Color(0xFFFFB347),
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(Icons.landscape, size: 64, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          code,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}
