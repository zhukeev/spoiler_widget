import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// Sensitive values in a settings-style form: values that are shown only
/// while pressed, that cover themselves when the app leaves the screen,
/// and that can't be copied out from under the cover — plus a field
/// where the user chooses what to hide.
class SecretFieldPage extends StatefulWidget {
  const SecretFieldPage({super.key});

  @override
  State<SecretFieldPage> createState() => _SecretFieldPageState();
}

class _SecretFieldPageState extends State<SecretFieldPage> {
  final _note = SpoilerEditingController.fromMarkup(
    'Wi-Fi: ||correct horse battery|| · door code: ||4921||',
    convertTypedMarkup: true,
  );
  String _sent = '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        brightness: Brightness.light,
        colorSchemeSeed: Colors.indigo,
      ),
      child: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return Scaffold(
            appBar: AppBar(title: const Text('Secret fields')),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const _Heading('Account'),
                    const _SecretRow(
                      label: 'Card number',
                      value: '5536 0921 4410 7765',
                      hint:
                          'Hold to look. Covered again on release, and '
                          'when the app goes to background.',
                      gesture: SpoilerRevealGesture.hold,
                    ),
                    const _SecretRow(
                      label: 'Recovery code',
                      value: 'K7QD-22MX-9ZPL',
                      hint: 'Tap to show. Hides itself after five seconds.',
                      gesture: SpoilerRevealGesture.tap,
                      autoHide: Duration(seconds: 5),
                    ),
                    const _SecretRow(
                      label: 'API token',
                      value: 'sk_live_51Hx…c9Qe',
                      hint:
                          'Selectable text — but not while it is hidden '
                          '(disableSelectionWhileHidden).',
                      gesture: SpoilerRevealGesture.tap,
                      selectable: true,
                    ),
                    const _Heading('Shared note'),
                    Text(
                      'Type ||bars|| around a part to hide it, or select '
                      'it and pick Spoiler from the menu; the same menu '
                      'unhides it. The field stores plain text plus a '
                      'mask and hands it back as markup.',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SpoilerTextFieldWrapper(
                      controller: _note,
                      config: SpoilerConfig(
                        isEnabled: true,
                        enableGestureReveal: true,
                        particleConfig: ParticleConfig(
                          density: 0.3,
                          color: scheme.onSurface,
                        ),
                        behavior: const SpoilerBehavior(
                          hideOnAppBackground: true,
                        ),
                      ),
                      builder: (context, contextMenuBuilder) => TextField(
                        controller: _note,
                        contextMenuBuilder: contextMenuBuilder,
                        minLines: 2,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.tonal(
                        onPressed: () =>
                            setState(() => _sent = _note.toMarkup()),
                        child: const Text('Save'),
                      ),
                    ),
                    if (_sent.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'controller.toMarkup()',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _sent,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _SecretRow extends StatelessWidget {
  const _SecretRow({
    required this.label,
    required this.value,
    required this.hint,
    required this.gesture,
    this.autoHide,
    this.selectable = false,
  });

  final String label;
  final String value;
  final String hint;
  final SpoilerRevealGesture gesture;
  final Duration? autoHide;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const style = TextStyle(
      fontSize: 18,
      fontFamily: 'monospace',
      letterSpacing: 0.5,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 6),
            SpoilerTextWrapper(
              // What a screen reader says instead of the value.
              semanticsLabel: '$label, hidden',
              config: TextSpoilerConfig(
                enableGestureReveal: true,
                // The cover takes the text's own color, in any theme.
                matchTextColor: true,
                disableSelectionWhileHidden: selectable,
                behavior: SpoilerBehavior(
                  revealGesture: gesture,
                  autoHideAfter: autoHide,
                  hideOnAppBackground: true,
                  hapticFeedback: true,
                  keyboardReveal: true,
                ),
              ),
              child: selectable
                  ? SelectableText(value, style: style)
                  : Text(value, style: style),
            ),
            const SizedBox(height: 8),
            Text(
              hint,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
