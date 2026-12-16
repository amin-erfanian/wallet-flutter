// Port of views/tools/settings/settings.vue.
// Wired now: remaining-balance toggle, palette, sync/local links, about links,
// telegram confirmation, version, clearing defaults.
// Main-currency sheet wired in Phase 4, the default wallet/category pickers
// (resource-selection / category-selection) in Phase 5. Connected later
// (marked TODO(phase N)): reminder scheduling + time pickers (9).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_toggle.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/shared/currencies_bottom_sheet_component.dart';
import '../../../components/view_component/add_transaction/category_selection.dart';
import '../../../components/view_component/add_transaction/resource_selection.dart';
import '../../../stores/shared/shared_notifier.dart';
import '../../../config/app_info.dart';
import '../../../stores/user/user_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

/// Hooks filled in by later phases (kept here so settings.dart stays the single screen).
class SettingsHooks {
  static Future<bool> Function(String type, bool enabled)? toggleReminder;
}

class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  Future<void> _openMainCurrencySelection(BuildContext context, WidgetRef ref) async {
    final currency = await showCurrenciesBottomSheet(context, mainOnly: true, title: 'انتخاب واحد پولی اصلی');
    if (currency != null) ref.read(userProvider.notifier).setCurrency(currency);
  }

  Future<void> _openLink(String link) => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final user = ref.watch(userProvider);
    final notifier = ref.read(userProvider.notifier);
    final reminders = Map<String, dynamic>.from(user.data['reminders'] as Map);

    final textStyle = PoolatoTypography.titleSmall.copyWith(color: p.textOnMain20);

    Widget container(String title, List<Widget> items) => Container(
          margin: EdgeInsets.only(bottom: space(5)),
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(space(4)),
            boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: PoolatoTypography.labelMedium.copyWith(color: p.textOnMain10)),
              SizedBox(height: space(3)),
              for (var i = 0; i < items.length; i++)
                Container(
                  decoration: BoxDecoration(
                    border: i < items.length - 1 ? Border(bottom: BorderSide(color: p.border10)) : null,
                  ),
                  child: items[i],
                ),
            ],
          ),
        );

    Widget item(String label, {VoidCallback? onTap, Widget? trailing}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
            child: Row(
              children: [
                Expanded(child: Text(label, style: textStyle)),
                trailing ?? BaseIcon('arrow-left', size: 20, color: p['icon-muted']),
              ],
            ),
          ),
        );

    Widget selected(String? name, String key) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name ?? 'انتخاب کنید', style: textStyle.copyWith(color: p.textOnMain30)),
            if (name != null) ...[
              SizedBox(width: space(2)),
              GestureDetector(
                onTap: () => notifier.setDefaults(key, null),
                child: BaseIcon('close', size: 16, color: p.textOnMain30),
              ),
            ],
          ],
        );

    // defaultResource?.name / defaultExpenseCategory?.name / defaultIncomeCategory?.name
    String? defaultName(String key) {
      final item = ref.watch(switch (key) {
        'resource' => defaultResourceProvider,
        'expense' => defaultExpenseCategoryProvider,
        _ => defaultIncomeCategoryProvider,
      });
      if (item == null) return null;
      final name = '${item['name'] ?? ''}';
      return name.isEmpty ? 'انتخاب کنید' : name;
    }

    Future<void> openResourceSelection() async {
      final picked = await showResourceSelection(context, hasBack: false);
      if (picked != null) notifier.setDefaults('resource', picked['id']);
    }

    Future<void> openCategorySelection(String categoryType) async {
      final picked = await showCategorySelection(context, categoryType: categoryType, hasBack: false);
      if (picked != null) notifier.setDefaults(categoryType, picked['id']);
    }

    Future<void> toggleReminder(String type, bool enabled) async {
      final hook = SettingsHooks.toggleReminder;
      final ok = hook == null ? enabled : await hook(type, enabled);
      if (type == 'daily') {
        notifier.setDailyReminder(ok);
      } else {
        notifier.setInstallmentReminder(ok);
      }
    }

    return Column(
      children: [
        const BaseReturnHeader(title: 'تنظیمات', returnPath: '/tools'),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxWidth),
              child: ListView(
                padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
                children: [
                  container('تنظیمات', [
                    item(
                      'واحد پولی اصلی',
                      onTap: () => _openMainCurrencySelection(context, ref),
                      trailing: Text(user.currency['name']?.toString() ?? 'انتخاب کنید', style: textStyle.copyWith(color: p.textOnMain30)),
                    ),
                    item(
                      'نمایش باقیمانده بعد از تراکنش',
                      trailing: BaseToggle(
                        checked: user.data['showTransactionRemainingBalance'] == true,
                        onChanged: notifier.setShowTransactionRemainingBalance,
                      ),
                    ),
                    item('ظاهر و پوسته برنامه', onTap: () => context.push('/tools/palette')),
                  ]),
                  container('مدیریت داده‌ها', [
                    item('پشتیبان‌گیری و همگام سازی سروری', onTap: () => context.pushNamed('sync')),
                    item('پشتیبان‌گیری آفلاین (محلی)', onTap: () => context.pushNamed('local')),
                  ]),
                  container('پیش فرض‌های تراکنش', [
                    item('کیف پول',
                        onTap: openResourceSelection,
                        trailing: selected(defaultName('resource'), 'resource')),
                    item('دسته‌بندی مخارج',
                        onTap: () => openCategorySelection('expense'),
                        trailing: selected(defaultName('expense'), 'expense')),
                    item('دسته‌بندی درآمد',
                        onTap: () => openCategorySelection('income'),
                        trailing: selected(defaultName('income'), 'income')),
                  ]),
                  container('یادآور', [
                    // TODO(phase 9): time pickers below each toggle (BaseExpansion + TimePicker)
                    item('یادآوری روزانه ثبت تراکنش‌ها',
                        trailing: BaseToggle(
                          checked: reminders['daily']?['enabled'] == true,
                          onChanged: (v) => toggleReminder('daily', v),
                        )),
                    item('یادآوری قسط و وام',
                        trailing: BaseToggle(
                          checked: reminders['installment']?['enabled'] == true,
                          onChanged: (v) => toggleReminder('installment', v),
                        )),
                  ]),
                  container('درباره‌ی برنامه', [
                    item('قوانین و شرایط', onTap: () => _openLink('https://poolato-co.ir')),
                    item('حفظ حریم خصوصی', onTap: () => _openLink('https://poolato-co.ir')),
                    item('عضویت در کانال تلگرام', onTap: () async {
                      final ok = await showConfirmationModal(
                        context,
                        title: 'لطفا پیش از تایید از روشن بودن vpn خودتون مطمئن بشین.',
                        hint: 'توی کانال تلگرام پولاتو می‌تونی از آخرین تغییرات، ترفندها و همینطور تخفیف‌ها با خبر باشی!',
                        confirmText: 'بریییم!',
                        cancelText: 'بعدا میام..',
                      );
                      if (ok) _openLink('https://t.me/poolato_wallet');
                    }),
                    item('نسخه برنامه', trailing: Text(appVersion, style: textStyle)),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
