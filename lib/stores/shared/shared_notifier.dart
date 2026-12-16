// Port of stores/shared (state, getters, actions). The getters are derived
// providers over the resource, category and user stores.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../category/category_notifier.dart';
import '../resource/resource_notifier.dart';
import '../user/user_notifier.dart';

class SharedState {
  const SharedState({this.commissionType = 'card'});

  /// The transfer type commissions are calculated by, kept for the next
  /// transaction.
  final String commissionType;
}

final sharedProvider = NotifierProvider<SharedNotifier, SharedState>(SharedNotifier.new);

class SharedNotifier extends Notifier<SharedState> {
  @override
  SharedState build() => const SharedState();

  void setCommissionType(String type) => state = SharedState(commissionType: type);
}

Rec? _find(List<Rec> list, Object? id) {
  for (final r in list) {
    if (r['id'] == id) return r;
  }
  return null;
}

final defaultResourceProvider = Provider<Rec?>((ref) =>
    _find(ref.watch(sortedResourcesProvider), ref.watch(userProvider).data['resource']));

final defaultExpenseCategoryProvider = Provider<Rec?>((ref) =>
    _find(ref.watch(categoryProvider).sortedCategories, ref.watch(userProvider).data['expense']));

final defaultIncomeCategoryProvider = Provider<Rec?>((ref) =>
    _find(ref.watch(categoryProvider).sortedCategories, ref.watch(userProvider).data['income']));
