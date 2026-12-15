import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// What the compose box sends: the spoilers marked from the selection
/// menu, plus any `||markup||` the user typed by hand.
///
/// [SpoilerEditingController.toMarkup] alone treats typed bars as plain
/// text and escapes them — right for a field that stores what the user
/// sees, wrong for a chat where people type markup. So unmarked text is
/// passed through as written, as long as its bars pair up; a stray `||`
/// is escaped so it can't swallow the text after it.
String composeToMarkup(SpoilerEditingController controller) {
  final text = controller.text;
  final out = StringBuffer();
  for (final (range, masked) in controller.mask.segments(
    TextRange(start: 0, end: text.length),
  )) {
    final piece = text.substring(range.start, range.end);
    if (masked) {
      out.write(
        SpoilerMarkup.format(
          piece,
          SpoilerRangeSet([TextRange(start: 0, end: piece.length)]),
        ),
      );
      continue;
    }
    final typed = SpoilerMarkup.parse(piece);
    final wellFormed = SpoilerMarkup.format(typed.text, typed.mask) == piece;
    out.write(
      wellFormed
          ? piece
          : SpoilerMarkup.format(piece, const SpoilerRangeSet.empty()),
    );
  }
  return out.toString();
}

/// A messenger-style thread: messages are stored as markup
/// (`||hidden||`), each spoiler in a bubble reveals on its own, and the
/// compose box marks spoilers from the selection menu — or takes markup
/// typed by hand — and sends markup.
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
    r'Pick ||Spoiler|| from the selection menu, or type \|\|bars\|\|',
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
      _messages.add((composeToMarkup(_compose), true));
      _compose
        ..mask = const SpoilerRangeSet.empty()
        ..clear();
    });
  }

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
                        builder: (context, contextMenuBuilder) => TextField(
                          controller: _compose,
                          contextMenuBuilder: contextMenuBuilder,
                          minLines: 1,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText: 'Message',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => _send(),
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
