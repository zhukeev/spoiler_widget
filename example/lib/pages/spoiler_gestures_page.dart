import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// Media covers and every reveal gesture side by side: tap, tap-once,
/// hold-to-peek, hover, scratch — plus auto-hide and the transition
/// shapes.
class SpoilerGesturesPage extends StatefulWidget {
  const SpoilerGesturesPage({super.key});

  @override
  State<SpoilerGesturesPage> createState() => _SpoilerGesturesPageState();
}

class _SpoilerGesturesPageState extends State<SpoilerGesturesPage> {
  SpoilerTransitionShape _shape = SpoilerTransitionShape.circle;
  bool _autoHide = false;
  bool _reduceMotion = false;
  final Map<String, SpoilerPhase> _phases = {};

  WidgetSpoilerConfig _config(String id, SpoilerRevealGesture gesture) {
    final media = WidgetSpoilerConfig.media();
    return WidgetSpoilerConfig(
      imageFilter: media.imageFilter,
      enableGestureReveal: true,
      particleConfig: media.particleConfig,
      fadeConfig: FadeConfig(padding: 3, edgeThickness: 20, shape: _shape),
      behavior: SpoilerBehavior(
        revealGesture: gesture,
        autoHideAfter: _autoHide ? const Duration(seconds: 3) : null,
        reduceMotion: _reduceMotion ? true : null,
        hapticFeedback: true,
        keyboardReveal: true,
      ),
      onPhaseChanged: (phase) => setState(() => _phases[id] = phase),
    );
  }

  @override
  Widget build(BuildContext context) {
    const tiles = <(String, SpoilerRevealGesture, String, List<Color>)>[
      (
        'tap',
        SpoilerRevealGesture.tap,
        'Tap toggles',
        [Color(0xFFFF8A65), Color(0xFFD81B60)],
      ),
      (
        'tapOnce',
        SpoilerRevealGesture.tapOnce,
        'Tap reveals for good',
        [Color(0xFF4DD0E1), Color(0xFF1565C0)],
      ),
      (
        'hold',
        SpoilerRevealGesture.hold,
        'Hold to peek',
        [Color(0xFFAED581), Color(0xFF00796B)],
      ),
      (
        'hover',
        SpoilerRevealGesture.hover,
        'Hover (mouse)',
        [Color(0xFFFFD54F), Color(0xFFEF6C00)],
      ),
      (
        'scratch',
        SpoilerRevealGesture.scratch,
        'Scratch it off',
        [Color(0xFFB39DDB), Color(0xFF4527A0)],
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Media & gestures')),
      backgroundColor: const Color(0xFF101014),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<SpoilerTransitionShape>(
                value: _shape,
                dropdownColor: const Color(0xFF1E1E1E),
                style: const TextStyle(color: Colors.white),
                items: [
                  for (final shape in SpoilerTransitionShape.values)
                    DropdownMenuItem(value: shape, child: Text(shape.name)),
                ],
                onChanged: (v) => setState(() => _shape = v!),
              ),
              FilterChip(
                label: const Text('auto-hide 3s'),
                selected: _autoHide,
                onSelected: (v) => setState(() => _autoHide = v),
              ),
              FilterChip(
                label: const Text('reduce motion'),
                selected: _reduceMotion,
                onSelected: (v) => setState(() => _reduceMotion = v),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final (id, gesture, label, colors) in tiles)
                SizedBox(
                  width: 220,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 160,
                          child: SpoilerOverlay(
                            semanticsLabel: 'Hidden media',
                            config: _config(id, gesture),
                            child: _FakePhoto(colors: colors, label: id),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$label · ${(_phases[id] ?? SpoilerPhase.hidden).name}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A stand-in for a photo so the demo needs no network.
class _FakePhoto extends StatelessWidget {
  const _FakePhoto({required this.colors, required this.label});

  final List<Color> colors;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.photo, color: Colors.white, size: 48),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
