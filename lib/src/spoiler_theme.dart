import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/text_spoiler_configs.dart';

/// Defaults for the spoilers below a [SpoilerTheme].
///
/// Each field is one group of a [SpoilerConfig]. A spoiler whose config
/// leaves a group at its default takes the theme's value for that group;
/// a group the config sets keeps its own value. Fields left null here
/// change nothing.
@immutable
class SpoilerThemeData {
  const SpoilerThemeData({
    this.behavior,
    this.particleConfig,
    this.shaderConfig,
    this.fadeConfig,
  });

  /// Replaces a config's [SpoilerConfig.behavior] when that equals
  /// `const SpoilerBehavior()`.
  final SpoilerBehavior? behavior;

  /// Replaces a config's [SpoilerConfig.particleConfig] when that equals
  /// the config's default — [TextSpoilerConfig.defaultParticleConfig] for
  /// text, `ParticleConfig()` for everything else.
  final ParticleConfig? particleConfig;

  /// Replaces a config's [SpoilerConfig.shaderConfig] when that is null.
  /// A spoiler keeps CPU particles under a themed shader with
  /// [ShaderConfig.none].
  final ShaderConfig? shaderConfig;

  /// Replaces a config's [SpoilerConfig.fadeConfig] when that equals
  /// [SpoilerConfig.defaultFadeConfig].
  final FadeConfig? fadeConfig;

  /// [config] with this theme's values in the groups it leaves at their
  /// defaults.
  T apply<T extends SpoilerConfig>(T config) {
    final defaultParticles = config is TextSpoilerConfig
        ? TextSpoilerConfig.defaultParticleConfig
        : const ParticleConfig();
    final themeBehavior =
        behavior != null && config.behavior == const SpoilerBehavior();
    final themeParticles =
        particleConfig != null && config.particleConfig == defaultParticles;
    final themeShader = shaderConfig != null && config.shaderConfig == null;
    final themeFade =
        fadeConfig != null &&
        config.fadeConfig == SpoilerConfig.defaultFadeConfig;
    if (!themeBehavior && !themeParticles && !themeShader && !themeFade) {
      return config;
    }
    return config.copyWith(
          behavior: themeBehavior ? behavior : null,
          particleConfig: themeParticles ? particleConfig : null,
          shaderConfig: themeShader ? shaderConfig : null,
          fadeConfig: themeFade ? fadeConfig : spoilerConfigUnset,
        )
        as T;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpoilerThemeData &&
          behavior == other.behavior &&
          particleConfig == other.particleConfig &&
          shaderConfig == other.shaderConfig &&
          fadeConfig == other.fadeConfig;

  @override
  int get hashCode =>
      Object.hash(behavior, particleConfig, shaderConfig, fadeConfig);
}

/// Sets defaults for every spoiler below it — `SpoilerTextWrapper`,
/// `SpoilerOverlay` and `SpoilerTextFieldWrapper` — so an app can set its
/// reveal gesture, reduce-motion handling, particle color or shader once:
///
/// ```dart
/// SpoilerTheme(
///   data: const SpoilerThemeData(
///     behavior: SpoilerBehavior(reduceMotion: null, hapticFeedback: true),
///     particleConfig: ParticleConfig(color: Colors.amber),
///   ),
///   child: MaterialApp(...),
/// )
/// ```
///
/// See [SpoilerThemeData] for how the theme and a spoiler's own config
/// combine. With no theme, spoilers behave exactly as before.
class SpoilerTheme extends InheritedWidget {
  const SpoilerTheme({super.key, required this.data, required super.child});

  final SpoilerThemeData data;

  /// The nearest theme's data, or null when there is none.
  static SpoilerThemeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SpoilerTheme>()?.data;

  /// [config] with the nearest theme applied; [config] itself when there
  /// is no theme.
  static T resolve<T extends SpoilerConfig>(BuildContext context, T config) =>
      maybeOf(context)?.apply(config) ?? config;

  @override
  bool updateShouldNotify(SpoilerTheme oldWidget) => data != oldWidget.data;
}
