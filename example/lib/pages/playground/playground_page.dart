import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

import '../../widgets/demo_photo.dart';
import 'playground_controls.dart';
import 'playground_model.dart';

/// One place to try any combination the package offers: pick what to
/// hide (Content), what covers it (Effect) and how it reacts (Behavior),
/// then copy the result as Dart.
class PlaygroundPage extends StatefulWidget {
  const PlaygroundPage({super.key, this.initialEffect});

  /// Name of a [PlaygroundEffect] to start with, e.g. from the web demo's
  /// `?demo=playground&effect=sequins` link. Unknown names are ignored.
  final String? initialEffect;

  @override
  State<PlaygroundPage> createState() => _PlaygroundPageState();
}

class _PlaygroundPageState extends State<PlaygroundPage> {
  static const _fieldMarkup = 'pin: ||4921|| · card: ||5536 0921||';
  static const _maxLogLines = 40;

  late var _s = _initialState();

  PlaygroundState _initialState() {
    final state = PlaygroundState();
    final effect = PlaygroundEffect.values.asNameMap()[widget.initialEffect];
    if (effect != null) {
      state.effect = effect;
      // Same as picking it in the Cover chips: shapes need atlas or vector.
      if (effect == PlaygroundEffect.shapes &&
          state.backend != ParticleRenderBackend.vector) {
        state.backend = ParticleRenderBackend.atlas;
      }
    }
    return state;
  }

  late final TextEditingController _markup = TextEditingController(
    text: _s.markup,
  );
  late SpoilerEditingController _field = _newField(_fieldMarkup);

  SpoilerEditingController _newField(String markup) =>
      SpoilerEditingController.fromMarkup(
        markup,
        convertTypedMarkup: _s.convertTypedMarkup,
      );

  /// The option is fixed per controller, so flipping it swaps the
  /// controller — keeping what was typed.
  void _swapField(VoidCallback mutate) {
    final previous = _field;
    _set(() {
      mutate();
      _field = _newField(previous.toMarkup());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  final _log = <String>[];

  // The preview is rebuilt from scratch on every discrete change, so no
  // drawer or reveal state of the previous setup survives into the next.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    debugForcedParticleBackend = _s.forcedBackend;
  }

  @override
  void dispose() {
    debugForcedParticleBackend = null;
    _markup.dispose();
    _field.dispose();
    super.dispose();
  }

  /// A discrete change: apply it and restart the preview.
  void _set(VoidCallback mutate) {
    setState(() {
      mutate();
      debugForcedParticleBackend = _s.forcedBackend;
      _generation++;
    });
  }

  /// A slider being dragged: the preview follows live and restarts once
  /// the drag ends ([_restart]).
  void _drag(VoidCallback mutate) => setState(mutate);

  void _restart() => setState(() => _generation++);

  void _reset() {
    final previousField = _field;
    setState(() {
      _s = PlaygroundState();
      _markup.text = _s.markup;
      _field = _newField(_fieldMarkup);
      _log.clear();
      debugForcedParticleBackend = _s.forcedBackend;
      _generation++;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => previousField.dispose(),
    );
  }

  // Method tear-offs, not closures: they compare equal across rebuilds,
  // so logging an event does not hand the spoiler a "new" config.
  void _onPhase(SpoilerPhase phase) => _logEvent('phase → ${phase.name}');

  void _onRange(int index, bool hidden) =>
      _logEvent('range $index → ${hidden ? 'hidden' : 'revealed'}');

  void _logEvent(String message) {
    if (!mounted) return;
    setState(() {
      _log.add(message);
      if (_log.length > _maxLogLines) _log.removeAt(0);
    });
  }

  Future<void> _copyCode() async {
    final code = _s.code;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Copied to clipboard'),
        content: SingleChildScrollView(
          child: SelectableText(
            code,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.indigo,
      ),
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Playground'),
            actions: [
              IconButton(
                tooltip: 'Reset',
                icon: const Icon(Icons.restart_alt),
                onPressed: _reset,
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilledButton.tonalIcon(
                  onPressed: _copyCode,
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy code'),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final preview = Column(
                  children: [
                    Expanded(child: _stage()),
                    _EventLog(lines: _log),
                  ],
                );
                final controls = _controls();
                if (constraints.maxWidth >= 900) {
                  return Row(
                    children: [
                      Expanded(child: preview),
                      const VerticalDivider(width: 1),
                      SizedBox(width: 420, child: controls),
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(flex: 5, child: preview),
                    const Divider(height: 1),
                    Expanded(flex: 6, child: controls),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ---- preview -------------------------------------------------------------

  Color get _backdrop =>
      _s.dark ? const Color(0xFF16161C) : const Color(0xFFF4F5F7);

  Color get _ink => _s.dark ? Colors.white : const Color(0xFF20242C);

  Widget _stage() {
    final full = _s.content == PlaygroundContent.fullScreen;
    return ColoredBox(
      color: _backdrop,
      child: KeyedSubtree(
        key: ValueKey(_generation),
        child: full
            ? _mediaPreview()
            : Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: _s.content.isText
                        ? _textPreview()
                        : AspectRatio(
                            aspectRatio: 4 / 3,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: _mediaPreview(),
                            ),
                          ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _textPreview() {
    final style = TextStyle(color: _ink, fontSize: _s.fontSize, height: 1.35);

    Widget text(String data) => _s.selectable
        ? SelectableText(data, style: style)
        : Text(data, style: style);

    switch (_s.content) {
      case PlaygroundContent.line:
        return Center(
          child: SpoilerTextWrapper(
            semanticsLabel: 'Hidden text',
            config: _s.textConfig(onPhaseChanged: _onPhase),
            child: text('Tap to reveal the ending'),
          ),
        );
      case PlaygroundContent.paragraph:
        final parsed = SpoilerMarkup.parse(_s.markup);
        return SpoilerTextWrapper(
          semanticsLabel: 'Text with spoilers',
          config: _s.textConfig(
            ranges: parsed.mask.ranges,
            onPhaseChanged: _onPhase,
            onRangeVisibilityChanged: _onRange,
          ),
          child: text(parsed.text),
        );
      default:
        return SpoilerTextFieldWrapper(
          controller: _field,
          config: _s.fieldConfig(onPhaseChanged: _onPhase),
          builder: (context, contextMenuBuilder) => TextField(
            controller: _field,
            contextMenuBuilder: contextMenuBuilder,
            minLines: 1,
            maxLines: 4,
            style: style,
            cursorColor: _ink,
            decoration: InputDecoration(
              hintText: 'Type ||bars|| or select and pick Spoiler',
              hintStyle: TextStyle(color: _ink.withValues(alpha: 0.4)),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: _ink.withValues(alpha: 0.3)),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: _ink),
              ),
            ),
          ),
        );
    }
  }

  Widget _mediaPreview() {
    return SpoilerOverlay(
      semanticsLabel: 'Hidden media',
      config: _s.widgetConfig(onPhaseChanged: _onPhase),
      child: _s.content == PlaygroundContent.fullScreen
          ? _FakeScreen(ink: _ink, backdrop: _backdrop)
          : const DemoPhoto(),
    );
  }

  // ---- controls ------------------------------------------------------------

  Widget _controls() {
    return Column(
      children: [
        const TabBar(
          tabs: [
            Tab(text: 'Content'),
            Tab(text: 'Effect'),
            Tab(text: 'Behavior'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              _tab(_contentControls()),
              _tab(_effectControls()),
              _tab(_behaviorControls()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tab(List<Widget> children) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    children: children,
  );

  PlaygroundSlider _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> set, {
    int digits = 0,
    String unit = '',
  }) => PlaygroundSlider(
    label: label,
    value: value,
    min: min,
    max: max,
    digits: digits,
    unit: unit,
    onChanged: (v) => _drag(() => set(v)),
    onChangeEnd: _restart,
  );

  List<Widget> _contentControls() => [
    const PlaygroundSection('What to hide'),
    PlaygroundChoice<PlaygroundContent>(
      values: PlaygroundContent.values,
      selected: _s.content,
      labelOf: (v) => v.label,
      onSelected: (v) => _set(() {
        final wasText = _s.content.isText;
        _s.content = v;
        if (wasText != v.isText) _s.adoptContentDefaults();
      }),
    ),
    PlaygroundHint(switch (_s.content) {
      PlaygroundContent.line =>
        'SpoilerTextWrapper around one Text, hidden whole.',
      PlaygroundContent.paragraph =>
        'SpoilerTextWrapper with textRanges parsed from markup.',
      PlaygroundContent.field =>
        'SpoilerTextFieldWrapper: type ||bars|| around a part, or '
            'select it and pick Spoiler from the menu.',
      PlaygroundContent.photo => 'SpoilerOverlay over a widget, with a blur.',
      PlaygroundContent.fullScreen =>
        'SpoilerOverlay over a whole screen of content.',
    }),
    if (_s.content == PlaygroundContent.paragraph) ...[
      const PlaygroundSection(
        'Markup',
        hint: 'Wrap the hidden parts in ||double bars||.',
      ),
      TextField(
        controller: _markup,
        minLines: 2,
        maxLines: 5,
        style: const TextStyle(fontSize: 14),
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: (value) => _set(() => _s.markup = value),
      ),
    ],
    if (_s.content == PlaygroundContent.field)
      PlaygroundSwitch(
        label: 'Convert typed ||markup||',
        hint:
            'convertTypedMarkup: a pair turns into a spoiler as it '
            'closes. Off, bars are ordinary characters.',
        value: _s.convertTypedMarkup,
        onChanged: (v) => _swapField(() => _s.convertTypedMarkup = v),
      ),
    const PlaygroundSection('Appearance'),
    PlaygroundSwitch(
      label: 'Dark backdrop',
      value: _s.dark,
      onChanged: (v) => _set(() => _s.dark = v),
    ),
    if (_s.content.isText)
      _slider('Font size', _s.fontSize, 12, 48, (v) => _s.fontSize = v),
    if (_s.content == PlaygroundContent.line ||
        _s.content == PlaygroundContent.paragraph)
      PlaygroundSwitch(
        label: 'Selectable text',
        hint: 'Uses SelectableText — see "Block selection" in Behavior.',
        value: _s.selectable,
        onChanged: (v) => _set(() => _s.selectable = v),
      ),
    if (!_s.content.isText)
      _slider('Blur', _s.blurSigma, 0, 60, (v) => _s.blurSigma = v),
  ];

  List<Widget> _effectControls() => [
    const PlaygroundSection('Cover'),
    PlaygroundChoice<PlaygroundEffect>(
      values: PlaygroundEffect.values,
      selected: _s.effect,
      labelOf: (v) => v.label,
      onSelected: (v) => _set(() {
        _s.effect = v;
        // Mesh draws dust only; shapes need the atlas or vector path.
        if (v == PlaygroundEffect.shapes &&
            _s.backend != ParticleRenderBackend.vector) {
          _s.backend = ParticleRenderBackend.atlas;
        }
      }),
    ),
    const PlaygroundSection('Color'),
    PlaygroundChoice<PlaygroundColor>(
      values: PlaygroundColor.values,
      selected: _s.color,
      labelOf: (v) => v.label,
      enabledOf: (v) => v != PlaygroundColor.matchText || _s.content.isText,
      onSelected: (v) => _set(() => _s.color = v),
    ),
    if (_s.color == PlaygroundColor.matchText)
      const Padding(
        padding: EdgeInsets.only(top: 6),
        child: PlaygroundHint(
          'matchTextColor: particles take the color of the text they '
          'hide — flip "Dark backdrop" to see them follow.',
        ),
      ),
    ...switch (_s.effect) {
      PlaygroundEffect.dust => _dustControls(),
      PlaygroundEffect.shapes => _shapeControls(),
      PlaygroundEffect.sequins => _sequinControls(),
      _ => _coverControls(),
    },
  ];

  List<Widget> _dustControls() => [
    const PlaygroundSection('Renderer'),
    PlaygroundChoice<ParticleRenderBackend>(
      values: const [
        ParticleRenderBackend.atlas,
        ParticleRenderBackend.vertices,
        ParticleRenderBackend.vector,
        ParticleRenderBackend.shader,
      ],
      selected: _s.backend,
      labelOf: (v) => switch (v) {
        ParticleRenderBackend.atlas => 'Atlas',
        ParticleRenderBackend.vertices => 'Mesh',
        ParticleRenderBackend.vector => 'Vector',
        _ => 'Shader',
      },
      onSelected: (v) => _set(() => _s.backend = v),
    ),
    const PlaygroundSection('Particles'),
    _slider(
      'Density',
      _s.dustDensity,
      0.01,
      0.6,
      (v) => _s.dustDensity = v,
      digits: 2,
    ),
    _slider('Size', _s.dustSize, 0.5, 6, (v) => _s.dustSize = v, digits: 1),
    ..._motionControls(),
  ];

  List<Widget> _shapeControls() => [
    const PlaygroundSection('Shape'),
    PlaygroundChoice<PlaygroundShape>(
      values: PlaygroundShape.values,
      selected: _s.shape,
      labelOf: (v) => v.label,
      onSelected: (v) => _set(() => _s.shape = v),
    ),
    const PlaygroundSection('Renderer'),
    PlaygroundChoice<ParticleRenderBackend>(
      values: const [ParticleRenderBackend.atlas, ParticleRenderBackend.vector],
      selected: _s.backend == ParticleRenderBackend.vector
          ? ParticleRenderBackend.vector
          : ParticleRenderBackend.atlas,
      labelOf: (v) => v == ParticleRenderBackend.atlas ? 'Atlas' : 'Vector',
      onSelected: (v) => _set(() => _s.backend = v),
    ),
    const PlaygroundSection('Particles'),
    _slider(
      'Density',
      _s.shapeDensity,
      0.05,
      1,
      (v) => _s.shapeDensity = v,
      digits: 2,
    ),
    _slider('Size', _s.shapeSize, 4, 12, (v) => _s.shapeSize = v, digits: 1),
    ..._motionControls(),
  ];

  List<Widget> _motionControls() => [
    _slider('Drift speed', _s.dustDrift, 0, 50, (v) => _s.dustDrift = v),
    _slider(
      'Lifetime',
      _s.dustLifetime,
      0.3,
      5,
      (v) => _s.dustLifetime = v,
      digits: 1,
      unit: 's',
    ),
    const PlaygroundSection(
      'Ripples',
      hint:
          'Shockwaves that push the specks: one from each tap, and '
          'ambient ones on an interval (0 turns those off).',
    ),
    _slider(
      'Interval',
      _s.rippleInterval,
      0,
      8,
      (v) => _s.rippleInterval = v,
      digits: 1,
      unit: 's',
    ),
    _slider(
      'Strength',
      _s.rippleStrength,
      0,
      3,
      (v) => _s.rippleStrength = v,
      digits: 1,
    ),
    _slider('Speed', _s.rippleSpeed, 0, 800, (v) => _s.rippleSpeed = v),
    _slider('Width', _s.rippleWidth, 1, 60, (v) => _s.rippleWidth = v),
  ];

  List<Widget> _sequinControls() => [
    const PlaygroundSection(
      'Sequins',
      hint:
          'In a text line the discs shrink to fit the line height — '
          'Size is then an upper bound.',
    ),
    _slider(
      'Density',
      _s.sequinDensity,
      0.02,
      1,
      (v) => _s.sequinDensity = v,
      digits: 2,
    ),
    _slider('Disc size', _s.sequinSize, 4, 24, (v) => _s.sequinSize = v),
    _slider('Fall speed', _s.sequinSpeed, 0, 120, (v) => _s.sequinSpeed = v),
  ];

  List<Widget> _coverControls() => [
    const PlaygroundSection(
      'Cover preset',
      hint:
          'One procedural surface instead of particles. Only color, '
          'density and size reach it, and each preset reads them its '
          'own way.',
    ),
    _slider(
      'Density',
      _s.coverDensity,
      0,
      1,
      (v) => _s.coverDensity = v,
      digits: 2,
    ),
    _slider('Size', _s.coverSize, 0.5, 5, (v) => _s.coverSize = v, digits: 1),
  ];

  List<Widget> _behaviorControls() => [
    const PlaygroundSection('Reveal gesture'),
    PlaygroundChoice<SpoilerRevealGesture>(
      values: SpoilerRevealGesture.values,
      selected: _s.effectiveGesture,
      labelOf: (v) => v.name,
      enabledOf: (v) => v != SpoilerRevealGesture.scratch || !_s.content.isText,
      onSelected: (v) => _set(() => _s.gesture = v),
    ),
    Padding(
      padding: const EdgeInsets.only(top: 6),
      child: PlaygroundHint(switch (_s.effectiveGesture) {
        SpoilerRevealGesture.tap => 'Tap toggles between hidden and shown.',
        SpoilerRevealGesture.tapOnce => 'Tap reveals for good.',
        SpoilerRevealGesture.hold => 'Shown only while pressed.',
        SpoilerRevealGesture.hover => 'Shown while the mouse is over it.',
        SpoilerRevealGesture.scratch =>
          'Rub the cover off. Photos and screens only.',
      }),
    ),
    if (_s.content == PlaygroundContent.paragraph) ...[
      const PlaygroundSection('Several spoilers'),
      PlaygroundChoice<SpoilerRevealMode>(
        values: SpoilerRevealMode.values,
        selected: _s.revealMode,
        labelOf: (v) => switch (v) {
          SpoilerRevealMode.together => 'Reveal together',
          SpoilerRevealMode.individual => 'One by one',
        },
        onSelected: (v) => _set(() => _s.revealMode = v),
      ),
    ],
    const PlaygroundSection('Transition'),
    PlaygroundSwitch(
      label: 'Animated transition',
      hint: 'Off passes fadeConfig: null — an instant switch.',
      value: _s.fade,
      onChanged: (v) => _set(() => _s.fade = v),
    ),
    if (_s.fade) ...[
      PlaygroundChoice<SpoilerTransitionShape>(
        values: SpoilerTransitionShape.values,
        selected: _s.fadeShape,
        labelOf: (v) => switch (v) {
          SpoilerTransitionShape.circle => 'Circle',
          SpoilerTransitionShape.horizontalCurtain => 'Curtain, sideways',
          SpoilerTransitionShape.verticalCurtain => 'Curtain, down',
          SpoilerTransitionShape.diamond => 'Diamond',
          SpoilerTransitionShape.square => 'Square',
        },
        onSelected: (v) => _set(() => _s.fadeShape = v),
      ),
      const SizedBox(height: 8),
      _slider(
        'Duration',
        _s.fadeDurationMs,
        100,
        1500,
        (v) => _s.fadeDurationMs = v,
        unit: 'ms',
      ),
      _slider('Padding', _s.fadePadding, 0, 40, (v) => _s.fadePadding = v),
      _slider('Edge', _s.fadeEdge, 0, 60, (v) => _s.fadeEdge = v),
    ],
    const PlaygroundSection('Lifecycle'),
    PlaygroundSwitch(
      label: 'Auto-hide',
      hint: 'Covers itself again some time after a reveal.',
      value: _s.autoHide,
      onChanged: (v) => _set(() => _s.autoHide = v),
    ),
    if (_s.autoHide)
      _slider(
        'After',
        _s.autoHideSeconds,
        1,
        10,
        (v) => _s.autoHideSeconds = v,
        digits: 1,
        unit: 's',
      ),
    PlaygroundSwitch(
      label: 'Hide when the app goes to background',
      value: _s.hideOnAppBackground,
      onChanged: (v) => _set(() => _s.hideOnAppBackground = v),
    ),
    const PlaygroundSection('Power'),
    PlaygroundSwitch(
      label: 'Freeze when idle',
      hint: 'Stops animating a spoiler nobody touches.',
      value: _s.freeze,
      onChanged: (v) => _set(() => _s.freeze = v),
    ),
    if (_s.freeze)
      _slider(
        'After',
        _s.freezeSeconds,
        1,
        30,
        (v) => _s.freezeSeconds = v,
        unit: 's',
      ),
    PlaygroundSwitch(
      label: 'Pause when scrolled offscreen',
      value: _s.pauseWhenOffscreen,
      onChanged: (v) => _set(() => _s.pauseWhenOffscreen = v),
    ),
    const PlaygroundSection('Accessibility and input'),
    const PlaygroundHint('Reduce motion: still particles, instant switch.'),
    const SizedBox(height: 6),
    PlaygroundChoice<PlaygroundReduceMotion>(
      values: PlaygroundReduceMotion.values,
      selected: _s.reduceMotion,
      labelOf: (v) => v.label,
      onSelected: (v) => _set(() => _s.reduceMotion = v),
    ),
    PlaygroundSwitch(
      label: 'Haptic feedback',
      value: _s.haptics,
      onChanged: (v) => _set(() => _s.haptics = v),
    ),
    PlaygroundSwitch(
      label: 'Keyboard reveal',
      hint: 'Focusable; Enter or Space reveals.',
      value: _s.keyboardReveal,
      onChanged: (v) => _set(() => _s.keyboardReveal = v),
    ),
    if (_s.content == PlaygroundContent.line ||
        _s.content == PlaygroundContent.paragraph)
      PlaygroundSwitch(
        label: 'Block selection while hidden',
        hint:
            'A cover is only visual: without this, hidden selectable '
            'text can still be selected and copied.',
        value: _s.disableSelection,
        onChanged: (v) => _set(() => _s.disableSelection = v),
      ),
  ];
}

/// The last few callbacks the spoiler fired.
class _EventLog extends StatelessWidget {
  const _EventLog({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final recent = lines.length > 3 ? lines.sublist(lines.length - 3) : lines;
    return Container(
      width: double.infinity,
      height: 68,
      color: scheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: recent.isEmpty
          ? Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Callbacks show up here: onPhaseChanged, '
                'onRangeVisibilityChanged.',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (final (index, line) in recent.indexed)
                  Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: index == recent.length - 1
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
    );
  }
}

/// A screenful of ordinary content for the full-screen cover.
class _FakeScreen extends StatelessWidget {
  const _FakeScreen({required this.ink, required this.backdrop});

  final Color ink;
  final Color backdrop;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: backdrop,
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Season finale recap',
            style: TextStyle(
              color: ink,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: const SizedBox(height: 180, child: DemoPhoto()),
          ),
          const SizedBox(height: 12),
          Text(
            'Everything on this screen is one widget subtree under a '
            'single SpoilerOverlay: the photo, this text, the list below.',
            style: TextStyle(color: ink, fontSize: 15, height: 1.4),
          ),
          for (final line in const [
            'The letter was a fake',
            'The lighthouse keeper knew',
            'The butler did it',
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle_outline, color: ink),
              title: Text(line, style: TextStyle(color: ink)),
            ),
        ],
      ),
    );
  }
}
