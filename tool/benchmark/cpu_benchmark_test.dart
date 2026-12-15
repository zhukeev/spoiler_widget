// CPU-side frame cost per particle backend.
//
// Not part of the test suite — run it on its own:
//
//   flutter test tool/benchmark/cpu_benchmark_test.dart
//
// Each backend drives a covered SpoilerOverlay through a fixed number of
// frames and reports the median microseconds per frame (particle update
// plus recording the draw commands; nothing is rasterized, so this says
// nothing about GPU cost). Results go to stdout as a `BENCH {json}` line
// and to build/benchmark.json.
//
// Absolute numbers depend on the machine. CI runs this on the PR's base
// and head on the same runner and compares the two (see
// tool/benchmark/compare.py).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

const _frames = 240;
const _warmupFrames = 30;
const _rounds = 5;

void main() {
  final results = <String, double>{};

  tearDownAll(() {
    final json = jsonEncode(results);
    // ignore: avoid_print
    print('BENCH $json');
    File('build/benchmark.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(json);
  });

  for (final backend in const [
    ParticleRenderBackend.atlas,
    ParticleRenderBackend.vertices,
    ParticleRenderBackend.vector,
  ]) {
    testWidgets('frame cost: ${backend.name}', (tester) async {
      debugForcedParticleBackend = backend;
      addTearDown(() => debugForcedParticleBackend = null);
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 400,
              height: 300,
              child: SpoilerOverlay(
                config: WidgetSpoilerConfig(
                  imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  // ~6000 specks: enough work to rise above timer noise.
                  particleConfig: const ParticleConfig(
                    density: 0.05,
                    maxParticleSize: 2.0,
                  ),
                ),
                child: const ColoredBox(color: Colors.indigo),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < _warmupFrames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }

      final rounds = <double>[];
      for (var round = 0; round < _rounds; round++) {
        final watch = Stopwatch()..start();
        for (var i = 0; i < _frames; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        watch.stop();
        rounds.add(watch.elapsedMicroseconds / _frames);
      }
      rounds.sort();
      results[backend.name] = rounds[rounds.length ~/ 2];
    });
  }
}
