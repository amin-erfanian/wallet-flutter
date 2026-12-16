// Port of the isAdjustmentCategory function exported by
// constants/adjustment-categories.js (js2dart skips functions, so it lives
// here, next to the generated adjustment_categories.dart).
import 'adjustment_categories.dart';

/// Recorded only by balance adjustments, never picked or managed by the user.
bool isAdjustmentCategory(Object? categoryId) =>
    ADJUSTMENT_CATEGORY_IDS.values.contains(categoryId);
