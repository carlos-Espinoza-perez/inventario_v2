import 'package:flutter/material.dart';
import 'ds_tone.dart';

/// Ícono dentro de un mosaico redondeado (Figma: Icon tile).
class DsIconTile extends StatelessWidget {
  const DsIconTile(
    this.icon, {
    super.key,
    this.tone = DsTone.brand,
    this.size = 40,
    this.background,
    this.color,
  });

  final IconData icon;
  final DsTone tone;
  final double size;
  final Color? background;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? tone.background,
        borderRadius: BorderRadius.circular(size >= 48 ? 14 : 10),
      ),
      child: Icon(icon, size: size * 0.5, color: color ?? tone.icon),
    );
  }
}
