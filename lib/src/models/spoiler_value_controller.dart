import 'package:flutter/foundation.dart';

/// Hides and reveals one or more `SpoilerValue`s — pass the same
/// controller to several to drive them together, like the eye button
/// that hides every balance in a banking app.
class SpoilerValueController extends ChangeNotifier {
  SpoilerValueController({bool hidden = true}) : _hidden = hidden;

  bool _hidden;

  /// Whether the values are hidden.
  bool get isHidden => _hidden;

  /// Shows the values.
  void reveal() => _set(false);

  /// Hides the values.
  void hide() => _set(true);

  /// Reveals when hidden, hides when revealed.
  void toggle() => _set(!_hidden);

  void _set(bool hidden) {
    if (_hidden == hidden) return;
    _hidden = hidden;
    notifyListeners();
  }
}
