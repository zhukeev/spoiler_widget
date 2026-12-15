import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Renders a custom shader effect for the spoiler.
///
/// This class handles loading a user-provided fragment shader and applying it
/// to the canvas. It provides standard uniforms to the shader:
/// - uResolution (vec2)
/// - uTime (float)
/// - uRect (vec4)
/// - uSeed (float)
class SpoilerShaderRenderer {
  SpoilerShaderRenderer._({
    required ui.FragmentProgram program,
    required ui.FragmentShader firstShader,
  }) : _program = program {
    _slots.add(_ShaderSlot(firstShader));
  }

  final ui.FragmentProgram _program;

  /// One shader (with its paint) per draw slot, grown on demand and kept
  /// for the renderer's lifetime.
  ///
  /// Every rect drawn in a frame needs uniform storage of its own. On
  /// Flutter web (CanvasKit) a recorded draw keeps reading its shader's
  /// live float buffer instead of a snapshot taken at `drawRect`, so
  /// rects that share one shader are all rasterized with the uniforms
  /// written last: every rect gets the last rect's `uRect`, and all but
  /// the last paint nothing.
  final List<_ShaderSlot> _slots = <_ShaderSlot>[];

  /// Creates a new [SpoilerShaderRenderer] by loading the shader from the given path.
  ///
  /// Returns `null` if the shader asset cannot be found or loaded.
  static Future<SpoilerShaderRenderer?> create(String assetPath) async {
    try {
      final program = await ui.FragmentProgram.fromAsset(assetPath);
      return SpoilerShaderRenderer._(
        program: program,
        firstShader: program.fragmentShader(),
      );
    } catch (e) {
      debugPrint(
        'SpoilerShaderRenderer: Failed to load shader "$assetPath". Error: $e',
      );
      return null;
    }
  }

  /// Renders the shader effect for a specific [rect].
  ///
  /// [slot] is the index of this draw within the frame. Draws that differ
  /// in uniforms within one frame must use different slots (see [_slots]);
  /// the same slot may be reused on the next frame.
  void render(
    Canvas canvas,
    Rect rect,
    double time, {
    required double seed,
    required List<double> params,
    List<ui.Image>? images,
    int slot = 0,
  }) {
    while (_slots.length <= slot) {
      _slots.add(_ShaderSlot(_program.fragmentShader()));
    }
    final target = _slots[slot];
    final shader = target.shader;

    // Write all provided floats to the shader in order.
    // The CALLER (SpoilerConfig callback) is responsible for providing
    // the correct number and order of floats matching the shader.
    for (int i = 0; i < params.length; i++) {
      shader.setFloat(i, params[i]);
    }
    if (images != null) {
      for (int i = 0; i < images.length; i++) {
        shader.setImageSampler(i, images[i]);
      }
    }

    canvas.drawRect(rect, target.paint);
  }

  void dispose() {
    for (final slot in _slots) {
      slot.shader.dispose();
    }
    _slots.clear();
  }
}

/// A shader instance and the paint that draws with it — reused across
/// frames; `drawRect` does not retain the paint.
class _ShaderSlot {
  _ShaderSlot(this.shader) : paint = Paint()..shader = shader;

  final ui.FragmentShader shader;
  final Paint paint;
}
