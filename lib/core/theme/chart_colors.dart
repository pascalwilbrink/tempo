import 'package:flutter/material.dart';
import 'tempo_palette.dart';

/// Chart colors, validated with the dataviz palette checker against white.
///
/// The categorical slots passed lightness, chroma, colorblind separation
/// (worst adjacent ΔE 11.8) and normal-vision checks. Four sit below 3:1
/// contrast with white, so charts using them must also show visible labels
/// (a legend with values, or a table view).
abstract final class ChartColors {
  static Color get logged => themed(const Color(0xFF5A4BE5));
  static Color get leave => themed(const Color(0xFF34A36B));
  static Color get expectedTrack => themed(const Color(0xFFE8EAF1));
  static Color get expectedLine => themed(const Color(0xFF9AA0AE));
  static Color get grid => themed(const Color(0xFFEEF0F4));
  static Color get other => themed(const Color(0xFFB5B9C6));

  /// Fixed order; assign by entity (e.g. sorted client id), never by rank.
  static List<Color> get categorical => [
    themed(const Color(0xFF5A4BE5)),
    themed(const Color(0xFFF47230)),
    themed(const Color(0xFF00B894)),
    themed(const Color(0xFFF2A600)),
    themed(const Color(0xFFEE7FAC)),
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
