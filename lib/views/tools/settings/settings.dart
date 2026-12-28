// Port of views/tools/settings/settings.vue: sectioned rows. SMS, app lock,
// categories and people, the transaction defaults (pick / clear), the daily
// reminders and the list of all of them, the main currency, the
// remaining-balance toggle, the palette, sync / backup / import and deleting
// the data. The about links are on the account page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_toggle.dart';
import '../../../components/shared/category_bottom_sheet_component.dart';
import '../../../components/shared/currencies_bottom_sheet_component.dart';
import '../../../components/shared/resource_bottom_sheet_component.dart';
import '../../../components/view_component/reminder/reminders_field.dart';
import '../../../components/view_component/tools/profile/delete_data.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/shared/shared_notifier.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  Future<void> _openMainCurrencySelection() async {
    final currency = await showCurrenciesBottomSheet(context, mainOnly: true, title: 'انتخاب واحد پولی اصلی');
    if (currency != null) ref.read(userProvider.notifier).setCurrency(currency);
  }

  Future<void> _openResourceSelection() async {
    final picked = await showResourceBottomSheet(
      context,
      title: 'کیف پول پیش‌فرض',
      selectedResource: ref.read(defaultResourceProvider),
    );
    if (picked != null) ref.read(userProvider.notifier).setDefaults('resource', picked['id']);
  }

  Future<void> _openCategorySelection(String categoryType) async {
    final isIncome = categoryType == 'income';
    final picked = await showCategoryBottomSheet(
      context,
      type: categoryType,
      title: isIncome ? 'دسته‌بندی پیش‌فرض درآمد' : 'دسته‌بندی پیش‌فرض هزینه',
      selectedCategory: ref.read(isIncome ? defaultIncomeCategoryProvider : defaultExpenseCategoryProvider),
    );
    if (picked != null) ref.read(userProvider.notifier).setDefaults(categoryType, picked['id']);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    final notifier = ref.read(userProvider.notifier);

    String? nameOf(Map<String, dynamic>? item) {
      final name = item?['name'];
      return name is String && name.isNotEmpty ? name : null;
    }

    final defaultRows = [
      (
        key: 'resource',
        icon: 'wallet.outline',
        title: 'کیف پول',
        value: nameOf(ref.watch(defaultResourceProvider)),
        onTap: _openResourceSelection,
      ),
      (
        key: 'expense',
        icon: 'money-send.outline',
        title: 'دسته‌بندی هزینه',
        value: nameOf(ref.watch(defaultExpenseCategoryProvider)),
        onTap: () => _openCategorySelection('expense'),
      ),
      (
        key: 'income',
        icon: 'money-receive.outline',
        title: 'دسته‌بندی درآمد',
        value: nameOf(ref.watch(defaultIncomeCategoryProvider)),
        onTap: () => _openCategorySelection('income'),
      ),
    ];

    const manageRows = [
      (key: 'categories', icon: 'category.outline', title: 'دسته‌بندی‌ها', route: RouteNames.categories),
      (key: 'contacts', icon: 'people.outline', title: 'افراد', route: RouteNames.contacts),
    ];

    const dataRows = [
      (key: 'sync', icon: 'document-sync.outline', title: 'همگام‌سازی داده‌ها', route: RouteNames.sync),
      (key: 'local', icon: 'document-cloud.outline', title: 'پشتیبان‌گیری داده‌ها', route: RouteNames.local),
      (key: 'import', icon: 'document-download.outline', title: 'انتقال تراکنش‌ها به پولاتو', route: RouteNames.importTx),
    ];

    final valueStyle = TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 16 / 12, color: p.onSurfaceVariant);

    Widget section(String text) => Padding(
          padding: EdgeInsets.fromLTRB(space(1), space(3), space(1), 0),
          child: Text(text, style: valueStyle),
        );

    Widget value(String text) => ConstrainedBox(
          // max-width: 40% of the row
          constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width.clamp(0, kMaxWidth) - space(8)) * 0.4),
          child: Text(text, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: valueStyle),
        );

    final chevron = BaseIcon('chevron-left', size: 18, color: p.onSurfaceVariant);

    final children = <Widget>[
      section('ورود خودکار داده‌ها'),
      SettingsRow(
        key: const ValueKey('settings-tx-messages'),
        icon: 'message-text.outline',
        title: 'پیامک‌های بانکی',
        sub: 'ثبت خودکار تراکنش از پیامک',
        trailing: chevron,
        onTap: () => context.pushNamed(RouteNames.txMessages),
      ),
      section('امنیت'),
      SettingsRow(
        key: const ValueKey('settings-passcode'),
        icon: 'app-lock.outline',
        title: 'قفل برنامه',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          value(user.passcode != null && user.passcode!.isNotEmpty ? 'فعال' : 'غیرفعال'),
          SizedBox(width: space(3)),
          chevron,
        ]),
        onTap: () => context.pushNamed(RouteNames.passcode),
      ),
      section('مدیریت'),
      for (final row in manageRows)
        SettingsRow(
          key: ValueKey('settings-${row.key}'),
          icon: row.icon,
          title: row.title,
          trailing: chevron,
          onTap: () => context.pushNamed(row.route),
        ),
      section('مقادیر پیش‌فرض تراکنش'),
      for (final row in defaultRows)
        _splitRow(
          p,
          key: row.key,
          icon: row.icon,
          title: row.title,
          value: row.value,
          valueWidget: value(row.value ?? 'انتخاب کنید'),
          onTap: row.onTap,
          onClear: () => notifier.setDefaults(row.key, null),
          chevron: chevron,
        ),
      section('یادآوری‌ها و اعلان‌ها'),
      const DailyRemindersCard(),
      SettingsRow(
        key: const ValueKey('settings-reminders'),
        icon: 'notification.outline',
        title: 'همه یادآورها',
        sub: 'قسط، چک، بدهی و یادداشت، هرکدام یادآور خودشان را دارند و از صفحه خودشان تنظیم می‌شوند.',
        trailing: chevron,
        twoLines: true,
        onTap: () => context.pushNamed(RouteNames.reminders),
      ),
      section('شخصی‌سازی و ظاهر'),
      SettingsRow(
        key: const ValueKey('settings-main-currency'),
        icon: 'money.outline',
        title: 'واحد پولی اصلی',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          value(nameOf(user.currency) ?? 'انتخاب کنید'),
          SizedBox(width: space(3)),
          chevron,
        ]),
        onTap: _openMainCurrencySelection,
      ),
      SettingsRow(
        icon: 'receipt.outline',
        title: 'نمایش باقی‌مانده بعد از تراکنش',
        trailing: BaseToggle(
          key: const ValueKey('settings-remaining-balance'),
          checked: user.data['showTransactionRemainingBalance'] == true,
          onChanged: notifier.setShowTransactionRemainingBalance,
        ),
      ),
      SettingsRow(
        key: const ValueKey('settings-palette'),
        icon: 'palette.outline',
        title: 'ظاهر و پوسته برنامه',
        trailing: chevron,
        onTap: () => context.pushNamed(RouteNames.palette),
      ),
      section('داده‌ها و پشتیبان‌گیری'),
      for (final row in dataRows)
        SettingsRow(
          key: ValueKey('settings-${row.key}'),
          icon: row.icon,
          title: row.title,
          trailing: chevron,
          onTap: () => context.pushNamed(row.route),
        ),
      Padding(
        padding: EdgeInsets.only(top: space(2)),
        child: SettingsRow(
          key: const ValueKey('settings-delete-data'),
          icon: 'trash.outline',
          title: 'پاک کردن داده‌ها',
          danger: true,
          onTap: () => showDeleteData(context, ref),
        ),
      ),
    ];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          const BaseReturnHeader(title: 'تنظیمات', returnPath: '/tools'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(space(4), 0, space(4), space(8)),
                    itemCount: children.length,
                    separatorBuilder: (_, _) => SizedBox(height: space(2)),
                    itemBuilder: (_, i) => children[i],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// .settings__row--split: the row picks a default; with one picked, a round
  /// clear button replaces the chevron.
  Widget _splitRow(
    PoolatoColors p, {
    required String key,
    required String icon,
    required String title,
    required String? value,
    required Widget valueWidget,
    required VoidCallback onTap,
    required VoidCallback onClear,
    required Widget chevron,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsetsDirectional.only(start: space(4), end: space(2)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              key: ValueKey('settings-default-$key'),
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: [
                    BaseIcon(icon, size: 22, color: p.primary),
                    SizedBox(width: space(3)),
                    Expanded(child: Text(title, style: settingsRowTextStyle(p))),
                    SizedBox(width: space(3)),
                    valueWidget,
                  ],
                ),
              ),
            ),
          ),
          SizedBox(width: space(3)),
          if (value != null)
            Semantics(
              button: true,
              label: 'حذف $title پیش‌فرض',
              child: GestureDetector(
                key: ValueKey('settings-clear-$key'),
                onTap: onClear,
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceContainerHigh),
                  child: BaseIcon('close', size: 14, color: p.onSurfaceVariant),
                ),
              ),
            )
          else
            Padding(padding: EdgeInsetsDirectional.only(end: space(2)), child: chevron),
        ],
      ),
    );
  }
}

TextStyle settingsRowTextStyle(PoolatoColors p, {bool danger = false}) => TextStyle(
      fontFamily: kFontFamily,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w500,
      color: danger ? p.error : p.onSurface,
    );

/// .settings__row: 56px, a primary icon, the title (+ [sub]) and [trailing].
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.twoLines = false,
  });

  final String icon;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  /// .settings__row--two-lines: vertical padding around a long [sub]
  final bool twoLines;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsets.symmetric(horizontal: space(4), vertical: twoLines ? space(3) : 0),
      decoration: BoxDecoration(
        color: danger ? p['error-container'] : p.surfaceContainer,
        borderRadius: BorderRadius.circular(space(4)),
      ),
      child: Row(
        children: [
          BaseIcon(icon, size: 22, color: danger ? p.error : p.primary),
          SizedBox(width: space(3)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: settingsRowTextStyle(p, danger: danger)),
                if (sub != null)
                  Text(
                    sub!,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 18 / 12, color: p.onSurfaceVariant),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[SizedBox(width: space(3)), trailing!],
        ],
      ),
    );
    if (onTap == null) return row;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row);
  }
}
