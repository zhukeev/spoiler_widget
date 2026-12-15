import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages — driver extension is a dev-only debug hook
import 'package:flutter_driver/driver_extension.dart';
import 'pages/spoiler_chat_page.dart';
import 'pages/spoiler_debug_page.dart';
import 'pages/spoiler_gestures_page.dart';
import 'pages/spoiler_overlay_page.dart';
import 'pages/spoiler_sequins_page.dart';
import 'pages/spoiler_shader_gallery_page.dart';
import 'pages/spoiler_text_field_page.dart';
import 'pages/spoiler_text_page.dart';
import 'pages/spoiler_text_wrapper_page.dart';
import 'pages/spoiler_benchmark_page.dart';

const bool _benchAuto =
    String.fromEnvironment('SPOILER_BENCH_AUTO') == 'true' ||
    String.fromEnvironment('SPOILER_BENCH_AUTO') == '1';

// Text-entry emulation swaps the real platform text-input channel for a mock,
// which makes every TextField ignore the hardware/soft keyboard. It exists
// only so `flutter_driver enter_text` works; keep it opt-in via
// --dart-define=SPOILER_TEXT_EMU=true when a driver test actually needs it.
const bool _textEntryEmulation =
    String.fromEnvironment('SPOILER_TEXT_EMU') == 'true' ||
    String.fromEnvironment('SPOILER_TEXT_EMU') == '1';

void main() {
  // Enables `flutter_driver`/VM-service commands (tap, get_text, …) in
  // profile/release mode where `evaluate` is unavailable — needed to drive
  // the benchmark page on a physical device.
  enableFlutterDriverExtension(enableTextEntryEmulation: _textEntryEmulation);
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      showPerformanceOverlay: false,
      // --dart-define=SPOILER_BENCH_AUTO=true boots straight into the
      // benchmark page (profile mode has no `evaluate`, so the suite
      // auto-runs there). Read as String: bool.fromEnvironment only accepts
      // the literal 'true', so the common `=1` flag would silently boot the
      // demo list instead.
      home: _benchAuto ? SpoilerBenchmarkPage() : _DemoListPage(),
    );
  }
}

class _DemoListPage extends StatelessWidget {
  const _DemoListPage();

  @override
  Widget build(BuildContext context) {
    final demos = <_DemoEntry>[
      _DemoEntry('SpoilerText', () => const SpoilerTextPage()),
      _DemoEntry('SpoilerTextField', () => const SpoilerTextFieldPage()),
      _DemoEntry('SpoilerTextWrapper', () => const SpoilerTextWrapperPage()),
      _DemoEntry('SpoilerOverlay', () => const SpoilerOverlayPage()),
      _DemoEntry(
        'SpoilerOverlay Full',
        () => const SpoilerOverlayPage(fullPage: true),
      ),
      _DemoEntry('Sequins (3D particles)', () => const SpoilerSequinsPage()),
      _DemoEntry(
        'Chat (markup, per-spoiler reveal)',
        () => const SpoilerChatPage(),
      ),
      _DemoEntry('Media & gestures', () => const SpoilerGesturesPage()),
      _DemoEntry('Shader presets', () => const SpoilerShaderGalleryPage()),
      _DemoEntry('Playground', () => const SpoilerDebugPage()),
      _DemoEntry('Performance Benchmark', () => SpoilerBenchmarkPage()),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Spoiler Widget Demos')),
      backgroundColor: Colors.white,
      body: ListView.separated(
        itemCount: demos.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final demo = demos[index];
          return ListTile(
            title: Text(demo.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => demo.builder()));
            },
          );
        },
      ),
    );
  }
}

class _DemoEntry {
  _DemoEntry(this.title, this.builder);
  final String title;
  final Widget Function() builder;
}
