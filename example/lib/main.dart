import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages — driver extension is a dev-only debug hook
import 'package:flutter_driver/driver_extension.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
// Each demo is a deferred import: on the web its code is a separate file
// that downloads the first time the demo is opened, so the list loads fast.
import 'pages/balance_page.dart' deferred as balance;
import 'pages/media_feed_page.dart' deferred as media_feed;
import 'pages/playground/playground_page.dart' deferred as playground;
import 'pages/secret_field_page.dart' deferred as secret_field;
import 'pages/spoiler_benchmark_page.dart' deferred as benchmark;
import 'pages/spoiler_chat_page.dart' deferred as chat;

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
  // Compile the shaders once the list is on screen, so the first demo that
  // uses one starts on it. The benchmark measures cold starts itself.
  if (!_benchAuto) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ShaderConfig.precache(),
    );
  }
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // A link such as ?demo=chat opens that demo on top of the list, so the
    // back button still leads to the other demos.
    final demo = demoFromLink(Uri.base);
    if (demo != null && !_benchAuto) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigator.currentState?.push(
          MaterialPageRoute(builder: (_) => _DeferredPage(demo)),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      showPerformanceOverlay: false,
      // --dart-define=SPOILER_BENCH_AUTO=true boots straight into the
      // benchmark page (profile mode has no `evaluate`, so the suite
      // auto-runs there). Read as String: bool.fromEnvironment only accepts
      // the literal 'true', so the common `=1` flag would silently boot the
      // demo list instead.
      home: _benchAuto
          ? const _DeferredPage(_loadBenchmark)
          : const _DemoListPage(),
    );
  }
}

class _DemoListPage extends StatelessWidget {
  const _DemoListPage();

  @override
  Widget build(BuildContext context) {
    final demos = <_DemoEntry>[
      _DemoEntry(
        'Playground',
        'Any content, any effect, any behavior — tune it and copy the '
            'code.',
        Icons.tune,
        _loadPlayground,
      ),
      _DemoEntry(
        'Chat',
        '||Markup|| messages, spoilers that reveal one by one, a compose '
            'box that marks them.',
        Icons.chat_bubble_outline,
        _loadChat,
      ),
      _DemoEntry(
        'Media feed',
        'Covered photos in a scrolling list: tap, hold, scratch, hover, '
            'auto-hide.',
        Icons.photo_library_outlined,
        _loadMediaFeed,
      ),
      _DemoEntry(
        'Balance',
        'Amounts that roll in like an odometer and hide their length, '
            'codes that decrypt into place.',
        Icons.account_balance_wallet_outlined,
        _loadBalance,
      ),
      _DemoEntry(
        'Secret fields',
        'Card numbers and codes: hold to look, hidden in background, no '
            'copying from under the cover.',
        Icons.password,
        _loadSecretFields,
      ),
      _DemoEntry(
        'Performance benchmark',
        'Frame cost of each render backend on this device.',
        Icons.speed,
        _loadBenchmark,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Spoiler Widget Demos')),
      backgroundColor: Colors.white,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView.separated(
            itemCount: demos.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final demo = demos[index];
              return ListTile(
                leading: Icon(demo.icon),
                title: Text(demo.title),
                subtitle: Text(demo.description),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => _DeferredPage(demo.builder),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DemoEntry {
  _DemoEntry(this.title, this.description, this.icon, this.builder);
  final String title;
  final String description;
  final IconData icon;
  final Future<Widget> Function() builder;
}

Future<Widget> _loadPlayground([String? effect]) async {
  await playground.loadLibrary();
  return playground.PlaygroundPage(initialEffect: effect);
}

/// The demo a web link asks for: `?demo=playground|chat|feed|secrets|balance|
/// benchmark`, plus `&effect=` and an effect name for the playground
/// (e.g. `&effect=sequins`).
/// Null when the link names none.
@visibleForTesting
Future<Widget> Function()? demoFromLink(Uri uri) {
  final params = uri.queryParameters;
  return switch (params['demo']) {
    'playground' => () => _loadPlayground(params['effect']),
    'chat' => _loadChat,
    'feed' => _loadMediaFeed,
    'secrets' => _loadSecretFields,
    'balance' => _loadBalance,
    'benchmark' => _loadBenchmark,
    _ => null,
  };
}

Future<Widget> _loadChat() async {
  await chat.loadLibrary();
  return chat.SpoilerChatPage();
}

Future<Widget> _loadMediaFeed() async {
  await media_feed.loadLibrary();
  return media_feed.MediaFeedPage();
}

Future<Widget> _loadBalance() async {
  await balance.loadLibrary();
  return balance.BalancePage();
}

Future<Widget> _loadSecretFields() async {
  await secret_field.loadLibrary();
  return secret_field.SecretFieldPage();
}

Future<Widget> _loadBenchmark() async {
  await benchmark.loadLibrary();
  return benchmark.SpoilerBenchmarkPage();
}

/// Shows a spinner until the demo's code has downloaded, then the demo.
class _DeferredPage extends StatefulWidget {
  const _DeferredPage(this.load);

  final Future<Widget> Function() load;

  @override
  State<_DeferredPage> createState() => _DeferredPageState();
}

class _DeferredPageState extends State<_DeferredPage> {
  late final Future<Widget> _page = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _page,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(child: Text('Could not load this demo.')),
          );
        }
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.data!;
      },
    );
  }
}
