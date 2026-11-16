// Helpers that keep JS Array semantics where Dart differs.

/// `Array.prototype.sort` with a comparator: stable (Dart's List.sort is
/// not). Returns a new list.
List<T> jsSorted<T>(Iterable<T> items, int Function(T a, T b) compare) {
  final indexed = items.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final c = compare(a.value, b.value);
    return c != 0 ? c : a.key - b.key;
  });
  return [for (final e in indexed) e.value];
}

/// JS `(a, b) => a.index - b.index` for records whose `index` can be missing:
/// `undefined - n` is NaN, which V8 treats as "equal".
int compareByIndex(Map<String, dynamic> a, Map<String, dynamic> b) {
  final x = a['index'], y = b['index'];
  if (x is! num || y is! num) return 0;
  return (x - y).sign.toInt();
}
