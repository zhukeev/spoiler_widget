import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// Telegram-parity dust showcase: ballistic specks, tap attractor, and the
/// expanding spotlight reveal. The backend selector mirrors the benchmark
/// page so all four render paths (atlas / mesh / vector / shader) can be
/// compared on the same preset.
class SpoilerDustPage extends StatefulWidget {
  const SpoilerDustPage({super.key});

  @override
  State<SpoilerDustPage> createState() => _SpoilerDustPageState();
}

class _SpoilerDustPageState extends State<SpoilerDustPage> {
  ParticleRenderBackend _backend = ParticleRenderBackend.atlas;

  @override
  void initState() {
    super.initState();
    _applyBackend(_backend);
  }

  @override
  void dispose() {
    // Don't leak the forced backend into the other demo pages.
    debugForcedParticleBackend = null;
    super.dispose();
  }

  void _applyBackend(ParticleRenderBackend backend) {
    _backend = backend;
    // For the shader backend the particle drawer only runs as a fallback
    // while the program loads — leave selection to the default policy.
    debugForcedParticleBackend = backend == ParticleRenderBackend.shader
        ? null
        : backend;
  }

  ParticleConfig get _particleConfig =>
      ParticleConfig.telegramDust(color: Colors.white);

  // Telegram emits text dust at 0.35 specks/px² of word-rect area — the
  // dense white-noise look over glyphs — while media spoilers read best
  // far sparser (0.05). The preset default follows media; text overrides.
  ParticleConfig get _textParticleConfig =>
      ParticleConfig.telegramDust(color: Colors.white, dustDensity: 0.3);

  ShaderConfig? get _shaderConfig =>
      _backend == ParticleRenderBackend.shader ? ShaderConfig.dust() : null;

  static const _fadeConfig = FadeConfig(padding: 8, edgeThickness: 20);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Telegram Dust')),
      backgroundColor: const Color(0xFF101014),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 8),
            const Text(
              'Tap a spoiler — specks implode toward your finger',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 16),
            // Text spoiler — the Telegram-style use case.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SpoilerTextWrapper(
                key: ValueKey('text-$_backend'),
                config: TextSpoilerConfig(
                  isEnabled: true,
                  enableGestureReveal: true,
                  particleConfig: _textParticleConfig,
                  fadeConfig: _fadeConfig,
                  shaderConfig: _shaderConfig,
                ),
                child: const Text(
                  'The cake is a lie. Or is it?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            // Widget spoiler — gradient "secret image".
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: SpoilerOverlay(
                  key: ValueKey('overlay-$_backend'),
                  config: WidgetSpoilerConfig.defaultConfig().copyWith(
                    isEnabled: true,
                    enableGestureReveal: true,
                    particleConfig: _particleConfig,
                    fadeConfig: _fadeConfig,
                    shaderConfig: _shaderConfig,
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
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.auto_awesome, color: Colors.white70),
                          SizedBox(height: 8),
                          Text(
                            'TOP SECRET',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SegmentedButton<ParticleRenderBackend>(
                style: SegmentedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E1E1E),
                  foregroundColor: Colors.white54,
                  selectedBackgroundColor: Colors.cyanAccent.withValues(
                    alpha: 0.2,
                  ),
                  selectedForegroundColor: Colors.cyanAccent,
                  textStyle: const TextStyle(fontSize: 12),
                ),
                segments: const [
                  ButtonSegment(
                    value: ParticleRenderBackend.atlas,
                    label: Text('Atlas'),
                  ),
                  ButtonSegment(
                    value: ParticleRenderBackend.vertices,
                    label: Text('Mesh'),
                  ),
                  ButtonSegment(
                    value: ParticleRenderBackend.vector,
                    label: Text('Vector'),
                  ),
                  ButtonSegment(
                    value: ParticleRenderBackend.shader,
                    label: Text('Shader'),
                  ),
                ],
                selected: {_backend},
                onSelectionChanged: (sel) =>
                    setState(() => _applyBackend(sel.first)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
