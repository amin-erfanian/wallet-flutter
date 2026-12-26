// Port of views/add-resource/add-non-bank-resource.vue: a full-height sheet
// to add (or, with an existing resource, edit) a non-bank wallet: appearance
// (icon + colour), name, balance and any currency.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_sheet_header.dart';
import '../../components/common/base/base_text_input_new.dart';
import '../../components/shared/currencies_bottom_sheet_component.dart';
import '../../components/shared/icon_palette_bottom_sheet_component.dart';
import '../../composables/use_resource_form.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import 'resource_form_parts.dart';

/// Opens the form; [form] keeps its state between openings (see
/// add_resource_view). Without one, a fresh form is made.
Future<ResourceFormResult?> showAddNonBankResource(
  BuildContext context, {
  ResourceForm? form,
  Map<String, dynamic>? existingResource,
}) {
  return showResourceFormSheet(
    context,
    (_) => AddNonBankResource(form: form, existingResource: existingResource),
  );
}

class AddNonBankResource extends ConsumerStatefulWidget {
  const AddNonBankResource({super.key, this.form, this.existingResource});

  final ResourceForm? form;

  /// When given, the form edits this resource instead of adding one.
  final Map<String, dynamic>? existingResource;

  @override
  ConsumerState<AddNonBankResource> createState() => _AddNonBankResourceState();
}

class _AddNonBankResourceState extends ConsumerState<AddNonBankResource> {
  late final bool _ownsForm = widget.form == null;
  late final ResourceForm _form = widget.form ??
      ResourceForm.of(ref, 'cash', icon: 'wallet', existingResource: widget.existingResource);

  String _nameError = '';

  @override
  void initState() {
    super.initState();
    _form.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _form.removeListener(_rebuild);
    if (_ownsForm) _form.dispose();
    super.dispose();
  }

  void _setName(String name) {
    _nameError = '';
    _form.update({'name': name});
  }

  void _clearZeroBalance() {
    if (_form.currentBalance == '0') _form.update({'currentBalance': ''});
  }

  bool _validate() {
    if (_form.name.trim().isEmpty) {
      setState(() => _nameError = 'نام کیف پول الزامی است.');
    }
    return _nameError.isEmpty;
  }

  Future<void> _openAppearance() => showIconPaletteBottomSheet(
        context,
        selectedIcon: '${_form.resource['icon']}',
        selectedColor: '${_form.resource['color']}',
        onIcon: (icon) => _form.update({'icon': icon}),
        onColor: (color) => _form.update({'color': color}),
      );

  Future<void> _openCurrencies() async {
    final currency = await showCurrenciesBottomSheet(context);
    if (currency != null) _form.handleSelectCurrency(currency);
  }

  // SMS reading is bank-only
  Future<void> _saveResource() async {
    if (_form.buttonLoading || !_validate()) return;

    final balance = _form.currentBalance;
    final payload = <String, dynamic>{
      ..._form.resource,
      'name': _form.name.trim(),
      'currentBalance': balance.isEmpty ? '0' : balance,
      'smsReadingEnabled': false,
      'smsPhoneNumbers': <String>[],
    };
    final navigator = Navigator.of(context);
    await submitResourceWithConfirmation(
      context,
      ref,
      _form,
      payload,
      onDone: () => navigator.pop(_form.isEditing ? ResourceFormResult.updated : ResourceFormResult.added),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final form = _form;

    return ResourceFormScaffold(
      header: BaseSheetHeader(
        title: form.isEditing ? 'ویرایش کیف پول غیربانکی' : 'افزودن کیف پول غیربانکی',
        onBack: () => Navigator.of(context).pop(),
      ),
      fields: [
        _appearance(p),
        BaseTextInputNew(
          name: 'resourceName',
          label: 'نام کیف پول',
          required: true,
          clearable: true,
          placeholder: 'نام کیف پول',
          value: form.name,
          isError: _nameError.isNotEmpty,
          hint: _nameError,
          hintIcon: true,
          onChanged: _setName,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: BaseTextInputNew(
                name: 'balance',
                label: balanceLabel(form),
                direction: TextDirection.ltr,
                keyboardType: TextInputType.number,
                placeholder: '0',
                disabled: !isBalanceEditable(form),
                value: form.currentBalance,
                onChanged: form.setCurrentBalanceValue,
                onFocus: _clearZeroBalance,
              ),
            ),
            SizedBox(width: space(2)),
            // non-bank wallets can be in any currency
            InputSideBox(
              key: const ValueKey('resource-currency'),
              semanticLabel: 'واحد پولی',
              onTap: _openCurrencies,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(form.shownCurrency, style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text'])),
                  const PickerChevron(),
                ],
              ),
            ),
          ],
        ),
      ],
      actions: ResourceFormActions(
        form: form,
        onSave: _saveResource,
        onDeleted: () => Navigator.of(context).pop(ResourceFormResult.deleted),
      ),
    );
  }

  // the wallet's icon on its colour; the pen badge marks it as editable
  Widget _appearance(PoolatoColors p) {
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'تغییر آیکون و رنگ',
          child: GestureDetector(
            key: const ValueKey('resource-appearance'),
            onTap: _openAppearance,
            child: SizedBox(
              width: 80,
              height: 80,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.icon('${_form.resource['color']}'),
                      ),
                      child: BaseIcon(
                        '${_form.resource['icon']}',
                        key: ValueKey(_form.resource['icon']),
                        size: 40,
                        color: const Color(0xFFFAFAFA),
                      ),
                    ),
                  ),
                  // right: 0 in the RTL page
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: p.primary),
                        color: p.surfaceContainer,
                      ),
                      child: BaseIcon('pen', size: 16, color: p.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: space(2)),
        Text('تغییر آیکون و رنگ', style: PoolatoTypography.vLabelMedium.copyWith(color: p.onSurfaceVariant)),
      ],
    );
  }
}
