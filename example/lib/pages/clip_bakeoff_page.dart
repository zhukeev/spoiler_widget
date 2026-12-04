import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Bake-off: candidate reveal-clipping strategies, all driven by ONE
/// auto-cycling animation. Video the screen — the row that keeps
/// surround text visible AND reveals the masked word cleanly wins.
class ClipBakeoffPage extends StatefulWidget {
  const ClipBakeoffPage({super.key});
  @override
  State<ClipBakeoffPage> createState() => _ClipBakeoffPageState();
}

class _ClipBakeoffPageState extends State<ClipBakeoffPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Bakeoff')),
      body: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value; // 0=covered .. 1=revealed
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final row in [
                ('edit-inverse-nested', _EditRow(t: t, mode: 0)),
                ('edit-diff-multi', _EditRow(t: t, mode: 1)),
                ('edit-rectN', _EditRow(t: t, mode: 2)),
                ('edit-forward', _EditRow(t: t, mode: 3)),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.$1,
                        style: const TextStyle(
                          color: Colors.yellow,
                          fontSize: 11,
                        ),
                      ),
                      SizedBox(height: 56, child: row.$2),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Shared fake text line: visible surround + "masked" middle word.
/// [maskAlpha] controls the masked word's own transparency in the base
/// pass (variants use it differently).
Widget _line({required double maskAlpha}) {
  Widget w(String s, double a) => Text(
    s,
    style: TextStyle(color: Colors.white.withValues(alpha: a), fontSize: 26),
  );
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [w('This is a ', 1), w('spoiler', maskAlpha), w('! Tap here', 1)],
  );
}

/// t→spot radius in px for a 260px-wide line.
double _radius(double t) => t * 320;

// 1) BASELINE: nested inverse boolean clip — expected to corrupt.
class _BaselineRow extends StatelessWidget {
  const _BaselineRow({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _BaselineClipper(t),
      child: _line(maskAlpha: 1), // spans visible = worst case for inverse clip
    );
  }
}

class _BaselineClipper extends CustomClipper<Path> {
  const _BaselineClipper(this.t);
  final double t;
  @override
  Path getClip(Size size) {
    final hole = Rect.fromLTWH(82, 8, 96, 40); // over the word 'spoiler'
    final holePath = Path()..addRect(hole);
    final spot = Path()
      ..addOval(Rect.fromCircle(center: hole.center, radius: _radius(t)));
    final hidden = Path.combine(PathOperation.difference, holePath, spot);
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      hidden,
    );
  }

  @override
  bool shouldReclip(_BaselineClipper old) => true;
}

// 2) RECT4: surround = 4 disjoint plain rects, forward addRect only,
//    nonZero — zero boolean ops, zero evenOdd. Masked word relies on
//    span alpha for the hidden part; reveal paints word in forward oval.
class _Rect4Row extends StatelessWidget {
  const _Rect4Row({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final size = Size(cons.maxWidth, 56);
        final hole = Rect.fromLTWH(82, 8, 96, 40);
        final surround = Path()
          ..addRect(Rect.fromLTRB(0, 0, size.width, hole.top))
          ..addRect(Rect.fromLTRB(0, hole.bottom, size.width, size.height))
          ..addRect(Rect.fromLTRB(0, hole.top, hole.left, hole.bottom))
          ..addRect(
            Rect.fromLTRB(hole.right, hole.top, size.width, hole.bottom),
          );
        return Stack(
          children: [
            // surround text, clipped forward-only to 4 disjoint rects
            ClipPath(
              clipper: _FixedClipper(surround),
              child: _line(maskAlpha: 1),
            ),
            // revealed portion of the masked word: forward oval clip only
            ClipPath(
              clipper: _OvalClipper(hole.center, _radius(t)),
              child: _line(maskAlpha: 1),
            ),
          ],
        );
      },
    );
  }
}

class _FixedClipper extends CustomClipper<Path> {
  const _FixedClipper(this.p);
  final Path p;
  @override
  Path getClip(Size size) => p;
  @override
  bool shouldReclip(_FixedClipper old) => true;
}

class _OvalClipper extends CustomClipper<Path> {
  const _OvalClipper(this.c, this.r);
  final Offset c;
  final double r;
  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: c, radius: math.max(r, 0.01)));
  @override
  bool shouldReclip(_OvalClipper old) => true;
}

// 3) FORWARD-SPOT: NO clip on the base line at all. The masked word is
//    transparent in the base pass; the reveal is a pure forward oval
//    clip repainting the word. Nothing inverse anywhere.
class _ForwardRow extends StatelessWidget {
  const _ForwardRow({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) {
    final hole = Rect.fromLTWH(82, 8, 96, 40);
    return Stack(
      children: [
        _line(maskAlpha: 0), // masked word fully transparent in base pass
        ClipPath(
          clipper: _OvalClipper(hole.center, _radius(t)),
          child: _line(maskAlpha: 1),
        ),
      ],
    );
  }
}

// 4) COVER-RECT: no clips at all — opaque black box covers the masked
//    word and shrinks/fades with t. Crude but unbreakable.
class _CoverRow extends StatelessWidget {
  const _CoverRow({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _line(maskAlpha: 1),
        Positioned(
          left: 82,
          top: 8,
          width: 96,
          height: 40,
          child: Opacity(
            opacity: 1 - t,
            child: Container(color: Colors.black),
          ),
        ),
      ],
    );
  }
}

/// Multi-rect overlapping hole mimicking real word boxes: three
/// adjacent overlapping boxes covering the masked word area.
List<Rect> multiHole() => const [
  Rect.fromLTWH(82, 8, 50, 40),
  Rect.fromLTWH(115, 8, 50, 40),
  Rect.fromLTWH(148, 8, 32, 40),
];

Path multiHolePath() {
  final p = Path();
  for (final r in multiHole()) {
    p.addRect(r);
  }
  return p;
}

// A) nested inverse difference with multi-rect hole — the faithful
// reproduction of the real pipeline's structure.
class _BaselineMultiRow extends StatelessWidget {
  const _BaselineMultiRow({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) =>
      ClipPath(clipper: _BaselineMultiClipper(t), child: _line(maskAlpha: 1));
}

class _BaselineMultiClipper extends CustomClipper<Path> {
  const _BaselineMultiClipper(this.t);
  final double t;
  @override
  Path getClip(Size size) {
    final holePath = multiHolePath();
    final spot = Path()
      ..addOval(
        Rect.fromCircle(
          center: const Rect.fromLTWH(82, 8, 96, 40).center,
          radius: _radius(t),
        ),
      );
    final hidden = Path.combine(PathOperation.difference, holePath, spot);
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      hidden,
    );
  }

  @override
  bool shouldReclip(_BaselineMultiClipper old) => true;
}

// B) SINGLE-level difference but with the multi-rect complex subtrahend
// — tests whether one op with complex input already breaks.
class _DiffMultiRow extends StatelessWidget {
  const _DiffMultiRow({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) =>
      ClipPath(clipper: _DiffMultiClipper(t), child: _line(maskAlpha: 1));
}

class _DiffMultiClipper extends CustomClipper<Path> {
  const _DiffMultiClipper(this.t);
  final double t;
  @override
  Path getClip(Size size) {
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      multiHolePath(),
    );
  }

  @override
  bool shouldReclip(_DiffMultiClipper old) => true;
}

// C) RECTN decomposition: surround computed as disjoint plain rects via
// rectangle algebra, forward addRect only — zero path ops anywhere.
class _RectNRow extends StatelessWidget {
  const _RectNRow({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final size = Size(cons.maxWidth, 56);
        final surround = Path();
        for (final r in surroundRects(Offset.zero & size, multiHole())) {
          surround.addRect(r);
        }
        final hole = const Rect.fromLTWH(82, 8, 96, 40);
        return Stack(
          children: [
            ClipPath(
              clipper: _FixedClipper(surround),
              child: _line(maskAlpha: 1),
            ),
            ClipPath(
              clipper: _OvalClipper(hole.center, _radius(t)),
              child: _line(maskAlpha: 1),
            ),
          ],
        );
      },
    );
  }
}

/// Disjoint-rect decomposition of `bounds` minus `holes` using strip
/// algebra — no path operations, output rects never overlap in area.
List<Rect> surroundRects(Rect bounds, List<Rect> holes) {
  final ys = <double>{bounds.top, bounds.bottom};
  for (final h in holes) {
    ys.add(h.top.clamp(bounds.top, bounds.bottom));
    ys.add(h.bottom.clamp(bounds.top, bounds.bottom));
  }
  final sortedY = ys.toList()..sort();
  final out = <Rect>[];
  for (var i = 0; i < sortedY.length - 1; i++) {
    final top = sortedY[i];
    final bottom = sortedY[i + 1];
    if (bottom - top <= 0.01) continue;
    final midY = (top + bottom) / 2;
    final ivs =
        holes
            .where((h) => h.top < midY && h.bottom > midY)
            .map(
              (h) => (
                h.left.clamp(bounds.left, bounds.right),
                h.right.clamp(bounds.left, bounds.right),
              ),
            )
            .toList()
          ..sort((a, b) => a.$1.compareTo(b.$1));
    var x = bounds.left;
    for (final iv in ivs) {
      if (iv.$1 > x + 0.01) {
        out.add(Rect.fromLTRB(x, top, iv.$1, bottom));
      }
      x = math.max(x, iv.$2);
    }
    if (x < bounds.right - 0.01) {
      out.add(Rect.fromLTRB(x, top, bounds.right, bottom));
    }
  }
  return out;
}

/// Real editable child inside the clip structures — the compositing
/// fidelity test.
class _EditRow extends StatefulWidget {
  const _EditRow({required this.t, required this.mode});
  final double t;
  final int mode;
  @override
  State<_EditRow> createState() => _EditRowState();
}

class _EditRowState extends State<_EditRow> {
  final _ctrl = TextEditingController(text: 'This is a spoiler! Tap here');
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget get _field => TextField(
    controller: _ctrl,
    style: const TextStyle(color: Colors.white, fontSize: 26),
    decoration: const InputDecoration(
      border: InputBorder.none,
      isDense: true,
      contentPadding: EdgeInsets.zero,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final hole = const Rect.fromLTWH(82, 8, 96, 40);
    switch (widget.mode) {
      case 0: // nested inverse
        return ClipPath(
          clipper: _BaselineMultiClipper(widget.t),
          child: _field,
        );
      case 1: // single-level multi diff
        return ClipPath(clipper: _DiffMultiClipper(widget.t), child: _field);
      case 2: // rectN decomposition + forward oval reveal
        return LayoutBuilder(
          builder: (context, cons) {
            final size = Size(cons.maxWidth, 56);
            final surround = Path();
            for (final r in surroundRects(Offset.zero & size, multiHole())) {
              surround.addRect(r);
            }
            return Stack(
              children: [
                ClipPath(clipper: _FixedClipper(surround), child: _field),
                IgnorePointer(
                  child: ClipPath(
                    clipper: _OvalClipper(hole.center, _radius(widget.t)),
                    child: _field,
                  ),
                ),
              ],
            );
          },
        );
      default: // forward: unclipped + oval repaint
        return Stack(
          children: [
            _field,
            IgnorePointer(
              child: ClipPath(
                clipper: _OvalClipper(hole.center, _radius(widget.t)),
                child: _field,
              ),
            ),
          ],
        );
    }
  }
}
