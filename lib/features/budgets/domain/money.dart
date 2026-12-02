import 'package:intl/intl.dart';

/// Formats euro cents, e.g. `€1,234.50` (`€1,234` for whole euros).
String formatEuros(int cents, {bool forceDecimals = false}) {
  final whole = cents % 100 == 0 && !forceDecimals;
  return NumberFormat.currency(
    locale: 'en_IE',
    symbol: '€',
    decimalDigits: whole ? 0 : 2,
  ).format(cents / 100);
}

/// Parses an amount typed in euros (`1234.5`, `1.234,50`, `€ 12`) into
/// cents, or `null` when it isn't an amount with at most two decimals.
int? parseEuros(String input) {
  var text = input.replaceAll(RegExp(r'[€\s]'), '');
  if (text.isEmpty) return null;
  final lastComma = text.lastIndexOf(',');
  final lastDot = text.lastIndexOf('.');
  // The last separator followed by 1-2 digits is the decimal one; any
  // others group thousands.
  final decimalAt = lastComma > lastDot ? lastComma : lastDot;
  String whole = text;
  String fraction = '';
  if (decimalAt >= 0 && text.length - decimalAt - 1 <= 2) {
    whole = text.substring(0, decimalAt);
    fraction = text.substring(decimalAt + 1);
  }
  whole = whole.replaceAll(RegExp(r'[.,]'), '');
  if (!RegExp(r'^\d+$').hasMatch(whole) ||
      !RegExp(r'^\d{0,2}$').hasMatch(fraction)) {
    return null;
  }
  return int.parse(whole) * 100 + int.parse(fraction.padRight(2, '0'));
}
