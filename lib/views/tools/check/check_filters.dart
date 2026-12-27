// Port of views/tools/check/check-filters.vue: the banks, counterparties and
// statuses to show, and the archived checks. It changes a copy until «اعمال
// فیلتر»; the type tab isn't part of it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_toggle.dart';
import '../../../components/general/bank_selection.dart';
import '../../../components/general/contact_selection.dart';
import '../../../components/shared/form_fields.dart';
import '../../../constants/check.dart';
import '../../../stores/check/check_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import 'status_selection.dart';

Future<void> showCheckFilters(BuildContext context) => showPoolatoSheet<void>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => const CheckFiltersSheet(),
    );

class CheckFiltersSheet extends ConsumerStatefulWidget {
  const CheckFiltersSheet({super.key});

  @override
  ConsumerState<CheckFiltersSheet> createState() => _CheckFiltersSheetState();
}

class _CheckFiltersSheetState extends ConsumerState<CheckFiltersSheet> {
  late CheckFilters _draft = ref.read(checkProvider).filters;

  void _update(CheckFilters draft) {
    if (mounted) setState(() => _draft = draft);
  }

  void _close(CheckFilters filters) {
    ref.read(checkProvider.notifier).setFilters(filters);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    Widget field(String key, String label, String names, String all, VoidCallback onTap) => LabeledField(
          label: label,
          child: FormSelectBox(
            key: ValueKey('check-filters-$key'),
            horizontalPadding: 3.5,
            text: names.isEmpty ? all : names,
            isEmpty: names.isEmpty,
            onTap: onTap,
          ),
        );
    void toggleArchived() => _update(_draft.copyWith(showArchived: !_draft.showArchived));

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(space(5), space(4), space(5), space(6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: space(4),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('فیلتر چک‌ها', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
              ),
              SizedBox(width: space(2)),
              SheetRoundButton(icon: 'close', label: 'بستن', onTap: () => Navigator.of(context).pop()),
            ],
          ),
          field('banks', 'بانک', _draft.banks.map((b) => b['nameFA']).join('، '), 'همه بانک‌ها', () async {
            final banks = await showBankSelection(context, selectedBanks: _draft.banks, multiSelect: true);
            if (banks != null) _update(_draft.copyWith(banks: banks));
          }),
          field('contacts', 'طرف حساب', _draft.contacts.map((c) => c['name']).join('، '), 'همه طرف‌حساب‌ها',
              () async {
            final contacts =
                await showContactSelection(context, selectedContacts: _draft.contacts, multiSelect: true);
            if (contacts != null) _update(_draft.copyWith(contacts: contacts));
          }),
          field('statuses', 'وضعیت چک', _draft.statuses.map((s) => CHECK_STATUS_MAPPER[s]).join('، '),
              'همه وضعیت‌ها', () async {
            final statuses = await showStatusSelection(context, selectedStatuses: _draft.statuses);
            if (statuses != null) _update(_draft.copyWith(statuses: statuses));
          }),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: toggleArchived,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text('نمایش چک‌های آرشیو شده',
                        style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurface)),
                  ),
                  SizedBox(width: space(3)),
                  BaseToggle(
                    key: const ValueKey('check-filters-archived'),
                    checked: _draft.showArchived,
                    onChanged: (_) => toggleArchived(),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: space(1)),
            child: Row(
              children: [
                Expanded(
                  child: BaseButton(
                    key: const ValueKey('check-filters-apply'),
                    isBlock: true,
                    onPressed: () => _close(_draft.copyWith(type: ref.read(checkProvider).filters.type)),
                    child: const Text('اعمال فیلتر'),
                  ),
                ),
                SizedBox(width: space(2.5)),
                BaseButton(
                  key: const ValueKey('check-filters-clear'),
                  variant: ButtonVariant.outline,
                  onPressed: () => _close(ref.read(checkProvider).filters.cleared),
                  child: const Text('پاک کردن'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
