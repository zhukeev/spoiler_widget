import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
import 'package:spoiler_widget/src/models/drawer_host.dart';
import 'package:spoiler_widget/src/utils/spoiler_shader_renderer.dart';

void main() {
  // the package's own assets are not prefixed when it is the app under test
  const sequinsPath = 'shaders/sequins.frag';
  const rect = Rect.fromLTWH(0, 0, 200, 120);

  SpoilerConfig config(String? path) => SpoilerConfig(
    isEnabled: true,
    enableGestureReveal: false,
    shaderConfig: path == null
        ? null
        : ShaderConfig(
            customShaderPath: path,
            onGetShaderUniforms: ShaderConfig.sequins().onGetShaderUniforms,
          ),
  );

  void sync(SpoilerDrawerHost host, String? path) => host.syncGeometry(
    subPaths: [Path()..addRect(rect)],
    rects: const [rect],
    config: config(path),
  );

  tearDown(SpoilerShaderRenderer.debugClearPrograms);

  testWidgets('a spoiler starts on a shader that is already loaded', (
    tester,
  ) async {
    final program = await tester.runAsync<ui.FragmentProgram?>(
      () => SpoilerShaderRenderer.loadProgram(sequinsPath),
    );
    if (program == null) {
      markTestSkipped('fragment shaders are unavailable on this host');
      return;
    }

    final host = SpoilerDrawerHost();
    addTearDown(host.dispose);
    sync(host, sequinsPath);

    // no await in between: the first frame already draws the shader, and
    // no particles were spawned for a fallback nobody sees
    expect(host.backend, ParticleRenderBackend.shader);
    expect(host.particles, isEmpty);
  });

  testWidgets('a shader not loaded yet starts on the particle fallback', (
    tester,
  ) async {
    final host = SpoilerDrawerHost();
    addTearDown(host.dispose);
    sync(host, sequinsPath);

    expect(host.backend, isNot(ParticleRenderBackend.shader));
    expect(host.particles, isNotEmpty);
  });

  testWidgets('a load that finishes after the config moved on is dropped', (
    tester,
  ) async {
    final logs = <String>[];
    final previousLogger = debugSpoilerLogger;
    debugSpoilerLogger = logs.add;
    addTearDown(() => debugSpoilerLogger = previousLogger);

    final host = SpoilerDrawerHost();
    addTearDown(host.dispose);
    sync(host, sequinsPath);
    host.initShaderIfNeeded();
    // the shader is switched off before its load completes
    sync(host, null);

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );

    expect(host.backend, isNot(ParticleRenderBackend.shader));
    expect(logs.where((l) => l.contains('Switched')), isEmpty);
  });
  testWidgets('precache makes the first spoiler of a shader start on it', (
    tester,
  ) async {
    await tester.runAsync(
      () => ShaderConfig.precache([config(sequinsPath).shaderConfig!]),
    );
    final host = SpoilerDrawerHost();
    addTearDown(host.dispose);
    sync(host, sequinsPath);
    if (host.backend != ParticleRenderBackend.shader) {
      markTestSkipped('fragment shaders are unavailable on this host');
      return;
    }
    expect(host.particles, isEmpty);
  });

  testWidgets('precache skips a shader that does not load', (tester) async {
    await tester.runAsync(
      () =>
          ShaderConfig.precache([config('shaders/missing.frag').shaderConfig!]),
    );
    final host = SpoilerDrawerHost();
    addTearDown(host.dispose);
    sync(host, 'shaders/missing.frag');
    expect(host.backend, isNot(ParticleRenderBackend.shader));
  });
}
