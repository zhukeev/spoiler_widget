import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/widgets/spoiler_render_object.dart';

/// Builds the [SpoilerRenderObjectWidget] skeleton the text wrappers
/// share: particles painted over the child, the splash-mask clip, and
/// rect-collection → particle-init wiring.
///
/// [SpoilerOverlay] doesn't use this — its after-paint/image-filter/
/// full-rect path is a genuinely different render pipeline.
Widget buildSpoilerCore({
  required SpoilerController controller,
  required SpoilerConfig config,
  required Widget child,
  TextSelection? textSelection,
  List<TextRange>? textRanges,
  List<SpoilerRangeSet>? editableMasks,
  bool matchTextColor = false,
}) {
  return SpoilerRenderObjectWidget(
    repaintListenable: controller.repaintListenable,
    textSelection: textSelection,
    textRanges: textRanges,
    editableMasks: editableMasks,
    coverLineRuns: ShaderSpoilerDrawer.coversLineRuns(config.shaderConfig),
    onPaint: (canvas, size) {
      if (controller.isEnabled) {
        controller.drawParticles(canvas);
      }
    },
    onVisibilityChanged: (visible) {
      if (!config.behavior.pauseWhenOffscreen) return;
      visible ? controller.resume() : controller.pause();
    },
    onTextColor: matchTextColor
        ? (color) => controller.matchedTextColor = color
        : null,
    onClipPath: controller.createSplashPathMaskClipper,
    onParticleClipPath: controller.particleClipPathFor,
    onInit: (rects) {
      final path = Path();
      for (final rect in rects) {
        path.addRect(rect);
      }
      controller.initializeParticles(path, config, rects: rects);
    },
    child: child,
  );
}
