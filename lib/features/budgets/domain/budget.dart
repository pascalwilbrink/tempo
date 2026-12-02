/// A yearly budget, such as R&D or working from home. Its balance resets
/// every calendar year; unused money doesn't carry over. A budget without a
/// limit (e.g. mobile phone costs, reimbursed directly) only groups its
/// expenses and totals what was spent.
class Budget {
  const Budget({
    required this.id,
    required this.name,
    this.description,
    required this.amounts,
    this.hasLimit = true,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;

  /// Amount in euro cents per year it was set for (unused without a limit).
  final Map<int, int> amounts;

  /// Whether the budget has a yearly amount to stay within.
  final bool hasLimit;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The amount for [year]: the one set for that year, otherwise the most
  /// recent earlier year's ("same as last year"), otherwise the earliest
  /// one. `null` only when no amount was ever set.
  int? amountFor(int year) {
    if (amounts.isEmpty) return null;
    final exact = amounts[year];
    if (exact != null) return exact;
    final years = amounts.keys.toList()..sort();
    final earlier = years.where((y) => y < year);
    return amounts[earlier.isEmpty ? years.first : earlier.last];
  }

  /// Whether [year]'s amount was set for that year itself, rather than
  /// taken from another year.
  bool hasAmountFor(int year) => amounts.containsKey(year);
}
