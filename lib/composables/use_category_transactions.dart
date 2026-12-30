// Port of composables/useCategoryTransactions.composable.js: which
// transactions belong to a category of the statistics. A category there is a
// head category with its subcategories, or one of the transfer ones.
import '../constants/transfer_categories.dart';
import '../utilities/js_values.dart';
import '../utilities/rec.dart';
import '../utilities/transaction_balance_utilities.dart';

/// The amount a transaction adds to a category of the statistics, or null
/// when it isn't in it.
num? getAmountInCategory(
  Rec transaction,
  Map<String, Rec> categoryMap, {
  required String id,
  required Object? name,
  required String type,
}) {
  if (transaction['type'] == 'transfer') {
    return getTransferParts(transaction).where((part) => part.category['id'] == id).firstOrNull?.amount;
  }
  if (transaction['type'] != type || TRANSFER_CATEGORIES.any((c) => c['id'] == id)) return null;
  final category = transaction['category'] as Map? ?? const {};
  // the statistics group a subcategory's transactions under its parent
  final headName = categoryMap['${category['parentId']}']?['name'] ?? category['name'];
  return headName == name ? jsNumber(transaction['amount']) : null;
}

/// A contact is what a transfer category has instead of subcategories.
bool isInSubCategory(Rec transaction, Object? subId) {
  final sub = transaction['type'] == 'transfer' ? getTransferContact(transaction) : transaction['category'] as Map?;
  return sub?['id'] == subId;
}
