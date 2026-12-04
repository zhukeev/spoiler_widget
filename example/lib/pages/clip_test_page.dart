import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Matrix repro: path-construction methods x clip-application methods.
/// Every cell draws white content; a correct donut clip punches a black
/// hole in the center. Compare what each rasterization path produces.
class ClipTestPage extends StatelessWidget {
  const ClipTestPage({super.key});

  static Rect holeOf(Rect r) => Rect.fromLTWH(
    r.left + r.width / 2 - 40,
    r.top + r.height / 2 - 20,
    80,
    40,
  );

  static Path evenOdd(Rect r) => (Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(r)
    ..addRect(holeOf(r)));

  static Path nonZero(Rect r) => (Path()
    ..fillType = PathFillType.nonZero
    ..addRect(r)
    ..addRect(holeOf(r)));

  static Path boolDiff(Rect r) => Path.combine(
    PathOperation.difference,
    Path()..addRect(r),
    Path()..addRect(holeOf(r)),
  );

  static Path boolRevDiff(Rect r) => Path.combine(
    PathOperation.reverseDifference,
    Path()..addRect(holeOf(r)),
    Path()..addRect(r),
  );

  static Path boolIntersect(Rect r) => Path.combine(
    PathOperation.intersect,
    Path()..addRect(r),
    Path()..addRect(holeOf(r)),
  );

  @override
  Widget build(BuildContext context) {
    final constructors = <String, Path Function(Rect)>{
      'evenOdd': evenOdd,
      'nonZero': nonZero,
      'boolDiff': boolDiff,
      'boolRevDiff': boolRevDiff,
      'boolIntersect': boolIntersect,
    };
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text("ClipTest")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in constructors.entries)
              Row(
                children: [
                  SizedBox(
                    width: 90,
                    child: Text(
                      e.key,
                      style: const TextStyle(
                        color: Colors.yellow,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  _layerClipCell(e.key, e.value),
                  const SizedBox(width: 12),
                  _canvasClipCell(e.key, e.value),
                ],
              ),
            const Row(
              children: [
                SizedBox(width: 90),
                Text(
                  'layerClip',
                  style: TextStyle(color: Colors.cyan, fontSize: 11),
                ),
                SizedBox(width: 100),
                Text(
                  'canvasClip',
                  style: TextStyle(color: Colors.cyan, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _layerClipCell(String tag, Path Function(Rect) make) => ClipPath(
    clipper: _FnClipper(make),
    child: Container(
      key: ValueKey('layer_$tag'),
      width: 170,
      height: 70,
      color: Colors.white,
      alignment: Alignment.center,
      child: const Text(
        'CLIP',
        style: TextStyle(color: Colors.red, fontSize: 30),
      ),
    ),
  );

  Widget _canvasClipCell(String tag, Path Function(Rect) make) => CustomPaint(
    key: ValueKey('canvas_$tag'),
    size: const Size(170, 70),
    painter: _ClipPainter(make),
  );
}

class _FnClipper extends CustomClipper<Path> {
  const _FnClipper(this.make);
  final Path Function(Rect) make;
  @override
  Path getClip(Size size) => make(Offset.zero & size);
  @override
  bool shouldReclip(_FnClipper old) => true;
}

class _ClipPainter extends CustomPainter {
  const _ClipPainter(this.make);
  final Path Function(Rect) make;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.save();
    canvas.clipPath(make(r));
    canvas.drawRect(r, Paint()..color = Colors.white);
    canvas.drawRect(
      r,
      Paint()
        ..color = Colors.red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ClipPainter old) => true;
}
