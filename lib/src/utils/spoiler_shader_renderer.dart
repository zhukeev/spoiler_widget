import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Renders a custom shader effect for the spoiler.
///
/// This class handles loading a user-provided fragment shader and drawing it
/// to the canvas. It writes no uniforms of its own: [render] uploads the
/// float list it is given, in order, from index 0 — the caller (normally
/// `ShaderConfig.onGetShaderUniforms`) builds every value the shader
/// declares, uResolution/uTime/uRect/uSeed included.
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

  /// Programs loaded so far, by asset path, kept for the app's lifetime.
  ///
  /// The engine's own cache holds programs weakly, and loading one is
  /// asynchronous even when it is cached: a spoiler that waited for it
  /// drew a frame or two with the particle fallback before its shader
  /// took over. With the program held here, every spoiler after the first
  /// starts on its shader.
  static final Map<String, ui.FragmentProgram> _programs = {};

  /// Loads in progress, so spoilers mounted together share one load.
  static final Map<String, Future<ui.FragmentProgram?>> _loads = {};

  /// Loads the program at [assetPath], or returns the one already loaded.
  ///
  /// Returns `null` if the shader asset cannot be found or loaded; a later
  /// call tries again.
  static Future<ui.FragmentProgram?> loadProgram(String assetPath) {
    final loaded = _programs[assetPath];
    if (loaded != null) return SynchronousFuture(loaded);
    return _loads[assetPath] ??= _load(assetPath);
  }

  static Future<ui.FragmentProgram?> _load(String assetPath) async {
    try {
      final program = await ui.FragmentProgram.fromAsset(assetPath);
      _programs[assetPath] = program;
      return program;
    } catch (e) {
      debugPrint(
        'SpoilerShaderRenderer: Failed to load shader "$assetPath". Error: $e',
      );
      return null;
    } finally {
      _loads.remove(assetPath);
    }
  }

  /// A renderer for [assetPath] if its program is already loaded, else
  /// `null`.
  static SpoilerShaderRenderer? createIfLoaded(String assetPath) {
    final program = _programs[assetPath];
    return program == null ? null : _fromProgram(program, assetPath);
  }

  /// Creates a new [SpoilerShaderRenderer] by loading the shader from the given path.
  ///
  /// Returns `null` if the shader asset cannot be found or loaded.
  static Future<SpoilerShaderRenderer?> create(String assetPath) async {
    final program = await loadProgram(assetPath);
    return program == null ? null : _fromProgram(program, assetPath);
  }

  /// A renderer over [program], or `null` if the engine refuses its shader
  /// — debug builds reject a shader with an unbound sampler (the sprite
  /// variant of the dust shader) as soon as it is put on a paint.
  static SpoilerShaderRenderer? _fromProgram(
    ui.FragmentProgram program,
    String assetPath,
  ) {
    try {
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

  /// Loads the program at [assetPath] and draws it once off screen, so the
  /// GPU compiles it now rather than in the first frame that shows it.
  ///
  /// [usesSampler] binds a blank image to the shader's first sampler — a
  /// shader with an unbound sampler cannot be drawn. Returns whether the
  /// program loaded.
  static Future<bool> warmUp(
    String assetPath, {
    bool usesSampler = false,
  }) async {
    final program = await loadProgram(assetPath);
    if (program == null) return false;
    final shader = program.fragmentShader();
    ui.Image? blank;
    try {
      if (usesSampler) {
        final recorder = ui.PictureRecorder();
        Canvas(recorder);
        final picture = recorder.endRecording();
        blank = picture.toImageSync(1, 1);
        picture.dispose();
        shader.setImageSampler(0, blank);
      }
      final recorder = ui.PictureRecorder();
      Canvas(
        recorder,
      ).drawRect(const Rect.fromLTWH(0, 0, 4, 4), Paint()..shader = shader);
      final picture = recorder.endRecording();
      picture.toImageSync(4, 4).dispose();
      picture.dispose();
    } catch (e) {
      // Loaded but not drawable here; spoilers will report it themselves.
      debugPrint(
        'SpoilerShaderRenderer: Could not warm up "$assetPath". Error: $e',
      );
    } finally {
      shader.dispose();
      blank?.dispose();
    }
    return true;
  }

  /// Forgets every loaded program — for tests.
  @visibleForTesting
  static void debugClearPrograms() {
    _programs.clear();
    _loads.clear();
  }

  /// Renders the shader effect for a specific [rect].
  ///
  /// [slot] is the index of this draw within the frame. Draws that differ
  /// in uniforms within one frame must use different slots (see [_slots]);
  /// the same slot may be reused on the next frame.
  void render(
    Canvas canvas,
    Rect rect, {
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
