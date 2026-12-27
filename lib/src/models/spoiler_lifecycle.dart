import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';

/// The lifecycle duties every spoiler shares: covering again
/// [SpoilerBehavior.autoHideAfter] after a reveal, and covering at once
/// when the app leaves the foreground
/// ([SpoilerBehavior.hideOnAppBackground]).
///
/// The owner reports reveals and covers; this calls back when it is time
/// to cover.
class SpoilerLifecycle {
  SpoilerLifecycle({required this.onAutoHide, required this.onBackground});

  /// The auto-hide delay ran out.
  final VoidCallback onAutoHide;

  /// The app left the foreground — anything short of resumed may be
  /// snapshotted by the OS (app switcher), so cover without animating.
  final VoidCallback onBackground;

  Timer? _autoHide;
  _Observer? _observer;

  /// Registers (or drops) the app-lifecycle observer to match
  /// [behavior].
  void syncBehavior(SpoilerBehavior behavior) {
    final wanted = behavior.hideOnAppBackground;
    if (wanted == (_observer != null)) return;
    if (wanted) {
      _observer = _Observer(onBackground);
      WidgetsBinding.instance.addObserver(_observer!);
    } else {
      WidgetsBinding.instance.removeObserver(_observer!);
      _observer = null;
    }
  }

  /// The content was fully revealed: starts the auto-hide delay, if any.
  void revealed(Duration? autoHideAfter) {
    covered();
    if (autoHideAfter == null) return;
    _autoHide = Timer(autoHideAfter, () {
      _autoHide = null;
      onAutoHide();
    });
  }

  /// The content is no longer revealed: cancels a pending auto-hide.
  void covered() {
    _autoHide?.cancel();
    _autoHide = null;
  }

  void dispose() {
    covered();
    if (_observer != null) {
      WidgetsBinding.instance.removeObserver(_observer!);
      _observer = null;
    }
  }
}

class _Observer with WidgetsBindingObserver {
  _Observer(this.onBackground);

  final VoidCallback onBackground;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) onBackground();
  }
}
