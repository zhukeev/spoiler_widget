/// Configuration models for spoiler effects (particles, shaders, masks, fades).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/utils/spoiler_shader_renderer.dart';

part 'fade_config.dart';
part 'spoiler_behavior.dart';
part 'particle_config.dart';
part 'particle_path_preset.dart';
part 'shader_config.dart';
part 'spoiler_config.dart';
part 'spoiler_mask.dart';

/// Sentinel marking "argument omitted" in copyWith methods — null is a
/// meaningful value for nullable config fields (a null fadeConfig disables
/// the fade), so the usual `?? this` pattern can never clear them.
/// Omitting the parameter keeps the current value; passing null actively
/// clears it.
const Object spoilerConfigUnset = Object();
