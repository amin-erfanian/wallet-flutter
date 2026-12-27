// The dashboard's widgetMap (dashboard-view.vue): which component each widget
// key shows, and the actions its dots open. Widgets whose feature isn't
// ported yet show [PendingDashboardWidget]; each phase adds its widget to
// [dashboardWidgetBuilders] (tx-messages 13).
import 'package:flutter/material.dart';

import '../../components/general/action_bottom_sheet.dart';
import '../../components/view_component/dashboard/widgets/debts.dart';
import '../../components/view_component/dashboard/widgets/due.dart';
import '../../components/view_component/dashboard/widgets/favorite_currencies.dart';
import '../../components/view_component/dashboard/widgets/goals.dart';
import '../../components/view_component/dashboard/widgets/latest_transactions.dart';
import '../../components/view_component/dashboard/widgets/most_spent_categories.dart';
import '../../components/view_component/dashboard/widgets/my_assets.dart';
import '../../components/view_component/dashboard/widgets/my_budgets.dart';
import '../../components/view_component/dashboard/widgets/my_installments.dart';
import '../../components/view_component/dashboard/widgets/notes.dart';
import '../../components/view_component/dashboard/widgets/quick_access.dart';
import '../../components/view_component/dashboard/widgets/widget_card.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

typedef DashboardWidgetBuilder = Widget Function(ValueChanged<String> onOpenActions);

final Map<String, DashboardWidgetBuilder> dashboardWidgetBuilders = {
  'latest-transactions': (onOpenActions) => LatestTransactionsWidget(onOpenActions: onOpenActions),
  'most-spent-categories': (onOpenActions) => MostSpentCategoriesWidget(onOpenActions: onOpenActions),
  'goals': (onOpenActions) => GoalsWidget(onOpenActions: onOpenActions),
  'my-budgets': (onOpenActions) => MyBudgetsWidget(onOpenActions: onOpenActions),
  'my-installments': (onOpenActions) => MyInstallmentsWidget(onOpenActions: onOpenActions),
  'quick-access': (onOpenActions) => QuickAccessWidget(onOpenActions: onOpenActions),
  'debts': (onOpenActions) => DebtsWidget(onOpenActions: onOpenActions),
  'notes': (onOpenActions) => NotesWidget(onOpenActions: onOpenActions),
  'due': (onOpenActions) => DueWidget(onOpenActions: onOpenActions),
  'my-assets': (onOpenActions) => MyAssetsWidget(onOpenActions: onOpenActions),
  'favorite-currencies': (onOpenActions) => FavoriteCurrenciesWidget(onOpenActions: onOpenActions),
};

const List<ActionSheetItem> _baseActions = [
  ActionSheetItem(label: 'تغییر ترتیب ویجت‌ها', emit: 'edit', color: Color(0xFF3FA9FF)),
  ActionSheetItem(label: 'حذف ویجت', emit: 'delete', color: Color(0xFFF1414C)),
];

/// widgetMap[key].items
List<ActionSheetItem> dashboardWidgetActions(String key) => key == 'quick-access'
    ? const [ActionSheetItem(label: 'تنظیمات ویجت', emit: 'setting', color: Color(0xFF3FA9FF)), ..._baseActions]
    : _baseActions;

/// A widget whose feature comes with a later phase: its frame and name, with
/// the coming-soon line, so it can still be reordered or removed.
class PendingDashboardWidget extends StatelessWidget {
  const PendingDashboardWidget({super.key, required this.widgetKey, required this.name, this.onOpenActions});

  final String widgetKey;
  final String name;
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return WidgetCard(
      widgetKey: widgetKey,
      title: name,
      onOpenActions: onOpenActions,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: space(4)),
        child: Text(
          'به زودی اضافه میشه! 😉',
          textAlign: TextAlign.center,
          style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain30),
        ),
      ),
    );
  }
}
