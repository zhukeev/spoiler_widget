import 'package:flutter/material.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

import '../widgets/demo_photo.dart';

/// A feed of posts with sensitive media, the way a social app would use
/// the package: `WidgetSpoilerConfig.media()` per photo, a different
/// reveal gesture per kind of post, and covers that stop animating once
/// they scroll out of view.
class MediaFeedPage extends StatelessWidget {
  const MediaFeedPage({super.key});

  static const _posts = <_Post>[
    _Post(
      author: 'Mira',
      caption: 'Finale spoilers inside — tap when you have watched it.',
      gesture: SpoilerRevealGesture.tapOnce,
      note: 'tapOnce · stays revealed',
    ),
    _Post(
      author: 'Jonas',
      caption: 'Not sure this is safe for the office. Hold to peek.',
      gesture: SpoilerRevealGesture.hold,
      note: 'hold · shown only while pressed',
    ),
    _Post(
      author: 'Lottery bot',
      caption: 'Your ticket for this week. Scratch to find out.',
      gesture: SpoilerRevealGesture.scratch,
      note: 'scratch · rub the cover off',
    ),
    _Post(
      author: 'Aiko',
      caption: 'The answer hides itself again after four seconds.',
      gesture: SpoilerRevealGesture.tap,
      autoHide: Duration(seconds: 4),
      note: 'tap · autoHideAfter: 4s',
    ),
    _Post(
      author: 'Desk',
      caption: 'Hover with a mouse to look, move away to cover.',
      gesture: SpoilerRevealGesture.hover,
      note: 'hover · desktop and web',
    ),
    _Post(
      author: 'Sam',
      caption: 'Another one, far down the list.',
      gesture: SpoilerRevealGesture.tap,
      note: 'tap · toggles',
    ),
    _Post(
      author: 'Noor',
      caption:
          'Covers below the fold keep ticking unless pauseWhenOffscreen is on.',
      gesture: SpoilerRevealGesture.tapOnce,
      note: 'pauseWhenOffscreen is off by default',
    ),
    _Post(
      author: 'Theo',
      caption: 'Last one.',
      gesture: SpoilerRevealGesture.hold,
      note: 'hold',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.indigo,
      ),
      child: Scaffold(
        appBar: AppBar(title: const Text('Media feed')),
        body: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _posts.length,
          itemBuilder: (context, index) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: _PostCard(post: _posts[index], index: index),
            ),
          ),
        ),
      ),
    );
  }
}

class _Post {
  const _Post({
    required this.author,
    required this.caption,
    required this.gesture,
    required this.note,
    this.autoHide,
  });

  final String author;
  final String caption;
  final SpoilerRevealGesture gesture;
  final String note;
  final Duration? autoHide;
}

class _PostCard extends StatefulWidget {
  const _PostCard({required this.post, required this.index});

  final _Post post;
  final int index;

  @override
  State<_PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<_PostCard> {
  SpoilerPhase _phase = SpoilerPhase.hidden;

  // Built once: the phase callback rebuilds this card, and the cover
  // should not see a new config every time it does.
  late final WidgetSpoilerConfig _config = WidgetSpoilerConfig.media(
    revealGesture: widget.post.gesture,
    autoHideAfter: widget.post.autoHide,
    onPhaseChanged: (phase) {
      if (mounted) setState(() => _phase = phase);
    },
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final post = widget.post;
    final palette =
        DemoPhoto.palettes[widget.index % DemoPhoto.palettes.length];
    final icon = DemoPhoto.icons[widget.index % DemoPhoto.icons.length];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: CircleAvatar(child: Text(post.author[0])),
            title: Text(post.author),
            subtitle: Text(post.caption),
          ),
          AspectRatio(
            aspectRatio: 16 / 10,
            child: SpoilerOverlay(
              semanticsLabel: 'Sensitive photo from ${post.author}',
              config: _config,
              child: DemoPhoto(colors: palette, icon: icon),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    post.note,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                Text(
                  _phase.name,
                  style: TextStyle(
                    color: _phase == SpoilerPhase.hidden
                        ? scheme.onSurfaceVariant
                        : scheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
