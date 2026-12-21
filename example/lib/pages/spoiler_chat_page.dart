import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// A messenger-style thread: messages are stored as markup
/// (`||hidden||`), each spoiler in a bubble reveals on its own, and the
/// compose box turns typed `||bars||` into spoilers on the spot, marks
/// them from the selection menu too, and sends markup.
class SpoilerChatPage extends StatefulWidget {
  const SpoilerChatPage({super.key});

  @override
  State<SpoilerChatPage> createState() => _SpoilerChatPageState();
}

class _SpoilerChatPageState extends State<SpoilerChatPage> {
  final _messages = <(String markup, bool mine)>[
    ('Did you finish the finale?', false),
    ('Yes! I can\'t believe ||the butler did it|| 😱', true),
    (
      'Wait, so ||the letter|| was fake and ||the lighthouse keeper|| '
          'knew all along?',
      false,
    ),
    ('Exactly. Code for the party is ||4921||, don\'t share it.', true),
  ];

  final _compose = SpoilerEditingController.fromMarkup(
    r'Type \|\|bars\|\| around a spoiler, or pick ||Spoiler|| from the menu',
    // ||bars|| typed into the field turn into a spoiler as they close
    convertTypedMarkup: true,
  );
  bool _dark = true;

  @override
  void dispose() {
    _compose.dispose();
    super.dispose();
  }

  void _send() {
    if (_compose.text.trim().isEmpty) return;
    setState(() {
      _messages.add((_compose.toMarkup(), true));
      _compose
        ..mask = const SpoilerRangeSet.empty()
        ..clear();
    });
  }

  /// Enter sends, Shift+Enter starts a new line — the hardware keyboard
  /// convention of messengers. Enter that confirms an IME composition is
  /// left to the IME.
  KeyEventResult _onComposeKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    if (_compose.value.composing.isValid) return KeyEventResult.ignored;
    _send();
    return KeyEventResult.handled;
  }

  /// Soft keyboards get a Send key. Desktop keeps the newline action so
  /// Shift+Enter still inserts a line break; Enter is caught above.
  static bool get _softKeyboard =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      brightness: _dark ? Brightness.dark : Brightness.light,
      colorSchemeSeed: Colors.indigo,
    );
    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Chat — markup + per-spoiler reveal'),
          actions: [
            IconButton(
              tooltip: 'Toggle theme',
              icon: Icon(_dark ? Icons.light_mode : Icons.dark_mode),
              onPressed: () => setState(() => _dark = !_dark),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final (markup, mine) = _messages[index];
                  return _Bubble(
                    key: ValueKey('$index:$markup'),
                    markup: markup,
                    mine: mine,
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: SpoilerTextFieldWrapper(
                        controller: _compose,
                        config: SpoilerConfig(
                          isEnabled: true,
                          enableGestureReveal: true,
                          particleConfig: ParticleConfig(
                            density: 0.3,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        builder: (context, contextMenuBuilder) => Focus(
                          canRequestFocus: false,
                          skipTraversal: true,
                          onKeyEvent: _onComposeKey,
                          child: TextField(
                            controller: _compose,
                            contextMenuBuilder: contextMenuBuilder,
                            minLines: 1,
                            maxLines: 4,
                            keyboardType: TextInputType.multiline,
                            textInputAction: _softKeyboard
                                ? TextInputAction.send
                                : TextInputAction.newline,
                            decoration: const InputDecoration(
                              hintText: 'Message',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            // keep the keyboard up between messages
                            onEditingComplete: () {},
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Send',
                      icon: const Icon(Icons.send),
                      onPressed: _send,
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

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.markup, required this.mine});

  final String markup;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parsed = SpoilerMarkup.parse(markup);
    final foreground = mine ? scheme.onPrimary : scheme.onSurface;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: mine ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: SpoilerTextWrapper(
          semanticsLabel: parsed.mask.isEmpty ? null : 'Message with spoilers',
          config: TextSpoilerConfig(
            // An empty list masks nothing — plain messages stay plain.
            textRanges: parsed.mask.ranges,
            revealMode: SpoilerRevealMode.individual,
            enableGestureReveal: true,
            // Particles take the bubble's text color, in either theme.
            matchTextColor: true,
            behavior: const SpoilerBehavior(
              hapticFeedback: true,
              // Long threads: stop animating spoilers nobody touches.
              freezeAfter: Duration(seconds: 20),
            ),
          ),
          child: Text(
            parsed.text,
            style: TextStyle(color: foreground, fontSize: 16, height: 1.3),
          ),
        ),
      ),
    );
  }
}
