import 'package:flutter/material.dart';

/// A stand-in for a photo, so the demos need no network and no assets.
class DemoPhoto extends StatelessWidget {
  const DemoPhoto({
    super.key,
    this.colors = const [
      Color(0xFF7B2FF7),
      Color(0xFFF107A3),
      Color(0xFFFFB347),
    ],
    this.icon = Icons.landscape,
    this.label,
  });

  final List<Color> colors;
  final IconData icon;
  final String? label;

  /// A few distinct "photos" for lists and grids.
  static const palettes = <List<Color>>[
    [Color(0xFFFF8A65), Color(0xFFD81B60)],
    [Color(0xFF4DD0E1), Color(0xFF1565C0)],
    [Color(0xFFAED581), Color(0xFF00796B)],
    [Color(0xFFFFD54F), Color(0xFFEF6C00)],
    [Color(0xFFB39DDB), Color(0xFF4527A0)],
    [Color(0xFF7B2FF7), Color(0xFFF107A3), Color(0xFFFFB347)],
  ];

  static const icons = <IconData>[
    Icons.landscape,
    Icons.pets,
    Icons.local_florist,
    Icons.beach_access,
    Icons.nightlight_round,
    Icons.directions_bike,
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 56),
            if (label != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  label!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
