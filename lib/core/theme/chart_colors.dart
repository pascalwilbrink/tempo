import 'package:flutter/material.dart';

/// Chart colors, validated with the dataviz palette checker against white.
///
/// The categorical slots passed lightness, chroma, colorblind separation
/// (worst adjacent ΔE 11.8) and normal-vision checks. Four sit below 3:1
/// contrast with white, so charts using them must also show visible labels
/// (a legend with values, or a table view).
abstract final class ChartColors {
  static const logged = Color(0xFF5A4BE5);
  static const leave = Color(0xFF34A36B);
  static const expectedTrack = Color(0xFFE8EAF1);
  static const expectedLine = Color(0xFF9AA0AE);
  static const grid = Color(0xFFEEF0F4);
  static const other = Color(0xFFB5B9C6);

  /// Fixed order; assign by entity (e.g. sorted client id), never by rank.
  static const categorical = [
    Color(0xFF5A4BE5),
    Color(0xFFF47230),
    Color(0xFF00B894),
    Color(0xFFF2A600),
    Color(0xFFEE7FAC),
  ];

  /// Stable color for [id] among [allIds] (sorted, so adding a filter never
  /// repaints the others). Ids beyond the palette share the "other" color.
  static Color forEntity(String id, Iterable<String> allIds) {
    final sorted = allIds.toSet().toList()..sort();
    final index = sorted.indexOf(id);
    return index >= 0 && index < categorical.length
        ? categorical[index]
        : other;
  }
}
