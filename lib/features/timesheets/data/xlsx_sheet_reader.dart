import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Minimal, read-only view of one worksheet in an `.xlsx` file.
///
/// Values are `String`, `num` or `bool`. Formula cells yield their cached
/// value. Styles, dates and merged cells are not interpreted: a merged range
/// holds its value in the top-left cell.
class XlsxSheet {
  XlsxSheet._(this.name, this._cells);

  /// Reads the first worksheet of the workbook in [bytes].
  ///
  /// Throws [FormatException] if [bytes] is not a readable `.xlsx` file.
  factory XlsxSheet.firstSheet(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('Not an .xlsx (zip) file.');
    }
    final (name, path) = _firstSheetPath(archive);
    final sheetXml = _readXml(archive, path);
    if (sheetXml == null) {
      throw const FormatException('The workbook contains no worksheets.');
    }
    final sharedStrings = _sharedStrings(archive);
    final cells = <(int, int), Object>{};
    for (final cell in sheetXml.findAllElements('c')) {
      final ref = cell.getAttribute('r');
      if (ref == null) continue;
      final position = parseCellRef(ref);
      final value = _cellValue(cell, sharedStrings);
      if (position != null && value != null) cells[position] = value;
    }
    return XlsxSheet._(name, cells);
  }

  final String name;
  final Map<(int, int), Object> _cells;

  /// Value at 1-based [row] and [column], or `null` when empty.
  Object? valueAt(int row, int column) => _cells[(row, column)];

  /// Value at an A1-style reference, or `null` when empty.
  Object? value(String ref) {
    final position = parseCellRef(ref);
    return position == null ? null : _cells[position];
  }

  /// All non-empty cells as (row, column, value), sorted by row then column.
  Iterable<(int, int, Object)> get cells {
    final keys = _cells.keys.toList()
      ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return keys.map((key) => (key.$1, key.$2, _cells[key]!));
  }

  /// Parses `B12` into (row 12, column 2). Returns `null` if invalid.
  static (int, int)? parseCellRef(String ref) {
    final match = RegExp(r'^\$?([A-Za-z]+)\$?(\d+)$').firstMatch(ref.trim());
    if (match == null) return null;
    var column = 0;
    for (final unit in match.group(1)!.toUpperCase().codeUnits) {
      column = column * 26 + (unit - 64);
    }
    return (int.parse(match.group(2)!), column);
  }

  static (String, String) _firstSheetPath(Archive archive) {
    final workbook = _readXml(archive, 'xl/workbook.xml');
    final rels = _readXml(archive, 'xl/_rels/workbook.xml.rels');
    final sheet = workbook?.findAllElements('sheet').firstOrNull;
    if (sheet != null && rels != null) {
      final relId = sheet.attributes
          .where((a) => a.name.local == 'id')
          .map((a) => a.value)
          .firstOrNull;
      final target = rels
          .findAllElements('Relationship')
          .where((r) => r.getAttribute('Id') == relId)
          .map((r) => r.getAttribute('Target'))
          .firstOrNull;
      if (target != null) {
        final path = target.startsWith('/')
            ? target.substring(1)
            : 'xl/$target';
        return (sheet.getAttribute('name') ?? 'Sheet1', path);
      }
    }
    return ('Sheet1', 'xl/worksheets/sheet1.xml');
  }

  static XmlDocument? _readXml(Archive archive, String path) {
    final file = archive.findFile(path);
    if (file == null) return null;
    try {
      return XmlDocument.parse(utf8.decode(file.content));
    } catch (_) {
      throw FormatException('Could not read $path.');
    }
  }

  static List<String> _sharedStrings(Archive archive) {
    final document = _readXml(archive, 'xl/sharedStrings.xml');
    if (document == null) return const [];
    return document
        .findAllElements('si')
        .map((si) => si.findAllElements('t').map((t) => t.innerText).join())
        .toList();
  }

  static Object? _cellValue(XmlElement cell, List<String> sharedStrings) {
    final type = cell.getAttribute('t');
    if (type == 'inlineStr') {
      final text = cell.findAllElements('t').map((t) => t.innerText).join();
      return text.isEmpty ? null : text;
    }
    final raw = cell.getElement('v')?.innerText;
    if (raw == null || raw.isEmpty) return null;
    switch (type) {
      case 's':
        final index = int.tryParse(raw);
        return index != null && index < sharedStrings.length
            ? sharedStrings[index]
            : null;
      case 'str':
        return raw;
      case 'b':
        return raw == '1';
      case 'e':
        return null;
      default:
        return num.tryParse(raw) ?? raw;
    }
  }
}
