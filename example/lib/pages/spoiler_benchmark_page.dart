import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
import 'package:example/benchmark/frame_metrics.dart';
import 'package:example/benchmark/report_saver_stub.dart'
    if (dart.library.io) 'package:example/benchmark/report_saver_io.dart';

class SpoilerBenchmarkPage extends StatefulWidget {
  const SpoilerBenchmarkPage({super.key});

  @override
  State<SpoilerBenchmarkPage> createState() => _SpoilerBenchmarkPageState();
}

class _SpoilerBenchmarkPageState extends State<SpoilerBenchmarkPage>
    with TickerProviderStateMixin {
  late SpoilerSpotsController _controller;
  late Ticker _fpsTicker;

  // Configuration settings
  double _density = 0.3;
  double _speed = 0.5;
  double _maxParticleSize = 2.0;
  ParticleRenderBackend _backend = ParticleRenderBackend.atlas;
  ParticlePreset _preset = ParticlePreset.custom;
  final bool _enableWaves = true;
  final int _maxActiveWaves = 15; // Set high for stress-testing

  // FPS Counter
  double _fps = 0.0;
  int _frameCount = 0;
  DateTime _lastFpsTime = DateTime.now();

  // Frame timing + benchmark session instrumentation
  final FrameMetrics _metrics = FrameMetrics();
  late final TimingsCallback _timingsCallback;
  int _rebuilds = 0;
  int _rebuildsAtSessionStart = 0;
  int _peakWaves = 0;
  Map<String, dynamic>? _lastReport;
  String? _lastReportJson;
  bool _suiteRunning = false;
  final Map<String, Map<String, dynamic>> _suiteReports = {};

  @override
  void initState() {
    super.initState();
    _controller = SpoilerSpotsController(vsync: this);
    _initializeController();

    _timingsCallback = (timings) => _metrics.addTimings(timings);
    SchedulerBinding.instance.addTimingsCallback(_timingsCallback);

    // Start FPS counter ticker
    _fpsTicker = createTicker((_) {
      _frameCount++;
      _peakWaves = math.max(_peakWaves, _controller.activeWavesCount);
      final now = DateTime.now();
      final elapsed = now.difference(_lastFpsTime).inMilliseconds;
      if (elapsed >= 500) {
        setState(() {
          _fps = (_frameCount * 1000) / elapsed;
          _frameCount = 0;
          _lastFpsTime = now;
        });
      }
    })..start();

    // --dart-define=SPOILER_BENCH_AUTO=true: auto-run the full backend suite
    // (profile mode on physical devices — no `evaluate`, no reliable taps).
    // Read as String: bool.fromEnvironment only accepts the literal 'true',
    // so the common `=1` flag style would silently evaluate to false.
    const autoRun = String.fromEnvironment('SPOILER_BENCH_AUTO');
    if (autoRun == 'true' || autoRun == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runAllBackends());
    }
  }

  WidgetSpoilerConfig _buildConfig({required bool gestureReveal}) {
    final isDust = _preset == ParticlePreset.telegramDust;
    return WidgetSpoilerConfig(
      imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      maxActiveWaves: _maxActiveWaves,
      isEnabled: true,
      enableGestureReveal: gestureReveal,
      // ShaderConfig.particles()/dust() default to the bundled
      // sampler-free variant in debug builds (iOS debug can't bind
      // runtime-effect samplers) and the sprite variants elsewhere.
      shaderConfig: _backend == ParticleRenderBackend.shader
          ? (isDust ? ShaderConfig.dust() : ShaderConfig.particles())
          : null,
      particleConfig: isDust
          ? ParticleConfig.telegramDust(
              color: Colors.cyanAccent,
              maxParticleSize: _maxParticleSize,
            )
          : ParticleConfig(
              density: _density,
              speed: _speed,
              color: Colors.cyanAccent,
              maxParticleSize: _maxParticleSize,
              enableWaves: _enableWaves,
              maxWaveRadius: 100.0,
            ),
    );
  }

  void _initializeController() {
    // Initialize with a default 300x200 box path
    _controller.initializeParticles(
      Path()..addRect(const Rect.fromLTWH(0, 0, 320, 200)),
      _buildConfig(gestureReveal: false),
    );
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_timingsCallback);
    _fpsTicker.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _triggerStressTest() {
    if (!_controller.isEnabled) _controller.enable();
    for (int i = 0; i < 12; i++) {
      // Simulate rapid tapping at random locations inside the bounds
      final randomX = 20.0 + math.Random().nextDouble() * 280.0;
      final randomY = 20.0 + math.Random().nextDouble() * 160.0;
      _controller.toggle(Offset(randomX, randomY));
    }
  }

  /// Records a fixed-length benchmark session and produces a JSON report.
  ///
  /// Plain field writes (no `setState`) before the first `await`: this method
  /// may be invoked via `evaluate` while a build is in progress, where
  /// `setState` throws. The HUD rebuilds every frame anyway.
  Future<void> _runBenchmark() async {
    if (_metrics.recording) return;
    _rebuildsAtSessionStart = _rebuilds;
    _peakWaves = _controller.activeWavesCount;
    _lastReport = null;
    _lastReportJson = null;
    _metrics.startSession();
    _triggerStressTest();
    try {
      await Future<void>.delayed(const Duration(seconds: 10));
      final frames = _metrics.stopSession();
      final report = FrameMetrics.buildReport(
        frames: frames,
        refreshHz: FrameMetrics.effectiveRefreshHz(frames),
        context: <String, Object?>{
          'buildMode': kDebugMode
              ? 'debug'
              : (kProfileMode ? 'profile' : 'release'),
          'backend': _controller.renderBackend.toString(),
          'requestedBackend': _backend.name,
          'particleCount': _controller.particleCount,
          'peakWaves': _peakWaves,
          'widgetRebuilds': _rebuilds - _rebuildsAtSessionStart,
          'config': <String, Object?>{
            'density': _density,
            'speed': _speed,
            'maxParticleSize': _maxParticleSize,
            'maxWaveRadius': 100.0,
            'maxActiveWaves': _maxActiveWaves,
          },
        },
      );
      _lastReport = report;
      _lastReportJson = FrameMetrics.encodeReport(report);
      debugPrint('Benchmark report:\n$_lastReportJson');
      if (mounted) setState(() {});
    } finally {
      if (_metrics.recording) _metrics.stopSession();
    }
  }

  /// Switches the render backend for both the telemetry controller and the
  /// visible overlay. The overlay is keyed by backend, so it rebuilds with a
  /// fresh controller that re-initializes on first paint.
  void _applyBackend(ParticleRenderBackend backend) {
    setState(() {
      _backend = backend;
      // For the shader backend the particle drawer only runs as a fallback
      // while the program loads — leave selection to the default policy.
      debugForcedParticleBackend = backend == ParticleRenderBackend.shader
          ? null
          : backend;
      _initializeController();
    });
  }

  /// Waits until the telemetry controller resolves [expected] (the shader
  /// drawer loads asynchronously). Returns false on timeout.
  Future<bool> _waitForBackend(ParticleRenderBackend expected) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(deadline)) {
      if (_controller.renderBackend == expected) return true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return _controller.renderBackend == expected;
  }

  /// Runs the 10s benchmark once per backend (atlas → vertices → vector →
  /// shader) and combines the reports into a single suite JSON.
  Future<void> _runAllBackends() async {
    if (_metrics.recording || _suiteRunning) return;
    _suiteRunning = true;
    _suiteReports.clear();
    _lastReport = null;
    _lastReportJson = null;
    try {
      for (final backend in const [
        ParticleRenderBackend.atlas,
        ParticleRenderBackend.vertices,
        ParticleRenderBackend.vector,
        ParticleRenderBackend.shader,
      ]) {
        _applyBackend(backend);
        // Let the new overlay mount/paint and the shader program load.
        await _waitForBackend(backend);
        await _runBenchmark();
        final report = _lastReport;
        if (report != null) {
          _suiteReports[backend.name] = report;
        }
      }
      _lastReportJson = FrameMetrics.encodeReport(<String, dynamic>{
        'suite': 'backend-comparison',
        'generatedAt': DateTime.now().toIso8601String(),
        'reports': _suiteReports,
      });
      // Profile-mode runs have no `evaluate` — the JSON reaches the
      // `flutter run` console via this print instead.
      debugPrint('SUITE_JSON_BEGIN\n$_lastReportJson\nSUITE_JSON_END');
    } finally {
      _suiteRunning = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _copyReport() async {
    final json = _lastReportJson;
    if (json == null) return;
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Benchmark JSON copied to clipboard')),
    );
  }

  Widget _liveTimingsText() {
    final stats = _metrics.liveStats();
    if (stats['build']!.isEmpty) {
      return const Text(
        'Collecting frame timings…',
        style: TextStyle(color: Colors.white38, fontSize: 12),
      );
    }
    String fmt(String phase) =>
        'p90 ${stats[phase]!['p90']!.toStringAsFixed(1)}ms';
    return Text(
      'build ${fmt('build')} · raster ${fmt('raster')} · total ${fmt('total')}',
      style: const TextStyle(
        color: Colors.white60,
        fontSize: 12,
        fontFamily: 'Courier',
      ),
    );
  }

  Future<void> _saveReport() async {
    final json = _lastReportJson;
    if (json == null) return;
    final name =
        'spoiler_benchmark_${DateTime.now().millisecondsSinceEpoch}.json';
    final path = await saveBenchmarkReport(name, json);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          path == null ? 'Could not write report file' : 'Saved to $path',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int particleCount = _controller.particleCount;
    final int activeWaves = _controller.activeWavesCount;
    final String backend = _controller.renderBackend.name.toUpperCase();

    // Theoretical listener comparison
    final int oldListeners = particleCount * activeWaves;
    final int newListeners = activeWaves;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Real-time Performance Benchmark'),
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
      ),
      backgroundColor: const Color(0xFF121212),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // FPS Meter & Real-time Stats Card
            Card(
              color: const Color(0xFF1E1E1E),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Telemetry',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _fps > 55
                                ? Colors.green.withValues(alpha: 0.2)
                                : Colors.orange.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${_fps.toStringAsFixed(1)} FPS',
                            style: TextStyle(
                              color: _fps > 55
                                  ? Colors.greenAccent
                                  : Colors.orangeAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white24, height: 20),
                    _TelemetryRow('Active Particles:', '$particleCount'),
                    _TelemetryRow('Active Waves:', '$activeWaves'),
                    _TelemetryRow('Drawing Strategy:', backend),
                    _TelemetryRow('Widget Rebuilds:', '$_rebuilds'),
                    const Divider(color: Colors.white12, height: 20),
                    const Text(
                      'CONCURRENT ANIMATION LISTENERS',
                      style: TextStyle(
                        color: Colors.cyanAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _TelemetryRow(
                      'Previous Design:',
                      '$oldListeners (1 per particle per wave)',
                      labelColor: Colors.redAccent,
                    ),
                    _TelemetryRow(
                      'Optimized Design:',
                      '$newListeners (1 per wave total)',
                      labelColor: Colors.greenAccent,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Frame timing HUD + recorded benchmark sessions
            Card(
              color: const Color(0xFF1E1E1E),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Frame Timings',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _metrics.recording
                              ? 'REC ${_metrics.sessionLength}f'
                              : 'live: ${_metrics.windowLength}f',
                          style: TextStyle(
                            color: _metrics.recording
                                ? Colors.redAccent
                                : Colors.white38,
                            fontSize: 12,
                            fontFamily: 'Courier',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _liveTimingsText(),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.cyanAccent,
                            foregroundColor: Colors.black87,
                          ),
                          onPressed: (_metrics.recording || _suiteRunning)
                              ? null
                              : _runBenchmark,
                          icon: const Icon(Icons.timer, size: 18),
                          label: Text(
                            _metrics.recording
                                ? 'Recording…'
                                : 'Run 10s Benchmark',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: (_metrics.recording || _suiteRunning)
                              ? null
                              : _runAllBackends,
                          icon: const Icon(Icons.view_list, size: 16),
                          label: Text(
                            _suiteRunning ? 'Suite…' : 'All 4 Backends',
                          ),
                        ),
                        if (_lastReportJson != null) ...[
                          OutlinedButton.icon(
                            onPressed: _copyReport,
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('Copy JSON'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saveReport,
                            icon: const Icon(Icons.save, size: 16),
                            label: const Text('Save JSON'),
                          ),
                        ],
                      ],
                    ),
                    if (_lastReport != null)
                      _ReportSummary(report: _lastReport!),
                    if (_suiteReports.isNotEmpty)
                      _SuiteSummary(reports: _suiteReports),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Live Interactive Preview
            Center(
              child: Container(
                width: 320,
                height: 200,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Colors.cyanAccent.withValues(alpha: 0.5),
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    children: [
                      // Background grid
                      Positioned.fill(
                        child: GridPaper(
                          color: Colors.white.withValues(alpha: 0.05),
                          interval: 50.0,
                          divisions: 2,
                        ),
                      ),
                      // Interactive SpoilerOverlay
                      Positioned.fill(
                        child: ListenableBuilder(
                          listenable: _controller,
                          builder: (context, _) {
                            _rebuilds++;
                            return SpoilerOverlay(
                              // Fresh state (and controller) per backend so
                              // the drawer re-resolves on every switch.
                              key: ValueKey(_backend),
                              config: _buildConfig(gestureReveal: true),
                              child: Container(
                                color: Colors.blueGrey[900],
                                child: const Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.lock,
                                        size: 48,
                                        color: Colors.white54,
                                      ),
                                      SizedBox(height: 8),
                                      Text(
                                        'Interactive Spoiler',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        'Tap to trigger waves',
                                        style: TextStyle(
                                          color: Colors.white38,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Actions & Controllers Card
            Card(
              color: const Color(0xFF1E1E1E),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: _triggerStressTest,
                      icon: const Icon(Icons.flash_on),
                      label: const Text(
                        'Spawn 12 Waves Simultaneously',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Adjust Parameters',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<ParticlePreset>(
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: Colors.cyanAccent.withValues(
                          alpha: 0.2,
                        ),
                        foregroundColor: Colors.white60,
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      segments: const [
                        ButtonSegment(
                          value: ParticlePreset.custom,
                          label: Text('Custom'),
                        ),
                        ButtonSegment(
                          value: ParticlePreset.telegramDust,
                          label: Text('TG Dust'),
                        ),
                      ],
                      selected: {_preset},
                      onSelectionChanged: _suiteRunning
                          ? null
                          : (sel) {
                              setState(() {
                                _preset = sel.first;
                                _initializeController();
                              });
                            },
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<ParticleRenderBackend>(
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: Colors.cyanAccent.withValues(
                          alpha: 0.2,
                        ),
                        foregroundColor: Colors.white60,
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
                      onSelectionChanged: _suiteRunning
                          ? null
                          : (sel) => _applyBackend(sel.first),
                    ),
                    _SliderRow(
                      label: 'Particle Density',
                      value: _density,
                      min: 0.05,
                      max: 0.8,
                      onChanged: (val) {
                        setState(() {
                          _density = val;
                          _initializeController();
                        });
                      },
                    ),
                    _SliderRow(
                      label: 'Particle Size (Max)',
                      value: _maxParticleSize,
                      min: 1.0,
                      max: 8.0,
                      onChanged: (val) {
                        setState(() {
                          _maxParticleSize = val;
                          _initializeController();
                        });
                      },
                    ),
                    _SliderRow(
                      label: 'Particle Speed',
                      value: _speed,
                      min: 0.1,
                      max: 2.0,
                      onChanged: (val) {
                        setState(() {
                          _speed = val;
                          _initializeController();
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportSummary extends StatelessWidget {
  const _ReportSummary({required this.report});

  final Map<String, dynamic> report;

  static const TextStyle _mono = TextStyle(
    color: Colors.white60,
    fontSize: 12,
    fontFamily: 'Courier',
  );

  String _fmt(String phase) {
    final s = report[phase] as Map<String, dynamic>? ?? const {};
    if (s.isEmpty) return '—';
    return 'avg ${s['avg']} · p90 ${s['p90']} · p99 ${s['p99']} · max ${s['max']}ms';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Last run: ${report['frameCount']}f @ '
            '${(report['refreshHz'] as num).toStringAsFixed(1)}Hz · '
            'jank ${report['jankFrames']} · rebuilds ${report['widgetRebuilds']}',
            style: const TextStyle(
              color: Colors.cyanAccent,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text('build   ${_fmt('buildMs')}', style: _mono),
          Text('raster  ${_fmt('rasterMs')}', style: _mono),
          Text('total   ${_fmt('totalMs')}', style: _mono),
        ],
      ),
    );
  }
}

class _SuiteSummary extends StatelessWidget {
  const _SuiteSummary({required this.reports});

  final Map<String, Map<String, dynamic>> reports;

  static String _p99Of(Object? stats) =>
      stats is Map ? '${stats['p99']}ms' : '—';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Suite results',
            style: TextStyle(
              color: Colors.cyanAccent,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          for (final e in reports.entries)
            Text(
              '${e.key.padRight(6)} '
              'build p99 ${_p99Of(e.value['buildMs'])} · '
              'raster p99 ${_p99Of(e.value['rasterMs'])} · '
              'jank ${e.value['jankFrames']}/${e.value['frameCount']}',
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 12,
                fontFamily: 'Courier',
              ),
            ),
        ],
      ),
    );
  }
}

class _TelemetryRow extends StatelessWidget {
  const _TelemetryRow(this.label, this.value, {this.labelColor});
  final String label;
  final String value;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: labelColor ?? Colors.white70)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontFamily: 'Courier',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white60, fontSize: 13),
            ),
            Text(
              value.toStringAsFixed(2),
              style: const TextStyle(color: Colors.cyanAccent, fontSize: 13),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          activeColor: Colors.cyanAccent,
          inactiveColor: Colors.white12,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
