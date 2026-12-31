// Port of views/add-resource/add-credit-resource.vue: a full-height sheet to
// add (or, with an existing one, edit) a credit wallet: its service, the
// limits of its monthly and installment credits, and the monthly debt it
// already has. The state is [CreditWalletForm]'s.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_expand.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_sheet_header.dart';
import '../../components/common/base/base_tab_switcher.dart';
import '../../components/common/base/base_text_input_new.dart';
import '../../components/common/base/base_toggle.dart';
import '../../components/general/date_picker.dart';
import '../../components/general/loading_circle_tick.dart';
import '../../components/shared/form_fields.dart' show LabeledField;
import '../../components/view_component/tools/credit/credit_provider_logo.dart';
import '../../constants/credit_wallets.dart';
import '../../modules/event_bus/event_bus.dart' show PremiumPurchaseError;
import '../../schemas/resource_schema.dart' show SchemaValidationError;
import '../../stores/resource/resource_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/get_formatted_date.dart' show formatJalaaliFullDate;
import '../../utilities/jalaali_calculations.dart' show getCurrentJalaaliDateTime;
import 'credit_form.dart';
import 'resource_form_parts.dart';

/// Opens the form; [form] keeps its state between openings (see
/// add_resource_view). Without one, a fresh form is made.
Future<ResourceFormResult?> showAddCreditResource(
  BuildContext context, {
  CreditWalletForm? form,
  Map<String, dynamic>? existingResource,
}) =>
    showResourceFormSheet(context, (_) => AddCreditResource(form: form, existingResource: existingResource));

class AddCreditResource extends ConsumerStatefulWidget {
  const AddCreditResource({super.key, this.form, this.existingResource});

  final CreditWalletForm? form;

  /// When given, the form edits this wallet instead of adding one.
  final Map<String, dynamic>? existingResource;

  @override
  ConsumerState<AddCreditResource> createState() => _AddCreditResourceState();
}

class _AddCreditResourceState extends ConsumerState<AddCreditResource> {
  late final CreditWalletForm _form =
      widget.form ?? CreditWalletForm.of(ref, existingResource: widget.existingResource);

  bool _isAddingCount = false;
  final _newCount = TextEditingController();
  final _newCountFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _form.addListener(_rebuild);
    _newCountFocus.addListener(() {
      if (!_newCountFocus.hasFocus) _addCount();
    });
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _form.removeListener(_rebuild);
    if (widget.form == null) _form.dispose();
    _newCount.dispose();
    _newCountFocus.dispose();
    super.dispose();
  }

  void _startAddingCount() {
    _newCount.clear();
    setState(() => _isAddingCount = true);
    _newCountFocus.requestFocus();
  }

  // submitting hides the input, which takes its focus: the second call has
  // nothing to do
  void _addCount() {
    if (!_isAddingCount || !mounted) return;
    setState(() => _isAddingCount = false);
    _form.addCount(_newCount.text);
  }

  Future<void> _pickMonthlyDate() async {
    final picked = await showPoolatoSheet<String>(
      context,
      builder: (sheetContext) => DatePicker(
        value: _form.monthlyDate.isEmpty ? getCurrentJalaaliDateTime() : _form.monthlyDate,
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null && mounted) _form.setMonthlyDate(picked);
  }

  Future<void> _save() async {
    if (_form.isSaving || !_form.validate()) return;
    final navigator = Navigator.of(context);
    final store = ref.read(resourceProvider.notifier);
    final resource = _form.buildResource();
    _form.setSaving(saving: true);
    try {
      await (_form.isEditing ? store.editResource(resource) : store.createResource(resource));
      _form.setSaving(saving: true, saved: true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop(_form.isEditing ? ResourceFormResult.updated : ResourceFormResult.added);
    } on PremiumPurchaseError {
      // the free plan's limit has its own sheet
    } on SchemaValidationError {
      // already shown as a toast
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to save a credit wallet'});
    } finally {
      if (mounted) _form.setSaving(saving: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final form = _form;
    final title = form.isEditing ? 'ویرایش کیف اعتباری' : 'افزودن کیف اعتباری';

    final fields = <Widget>[
      // a wallet's service can't change once it's made
      if (!form.isEditing) _providers(p),
      BaseExpand(
        isOpen: form.isCustomProvider,
        builder: () => BaseTextInputNew(
          name: 'creditProviderName',
          label: 'نام سرویس',
          required: true,
          clearable: true,
          placeholder: 'مثلا نام سرویس یا فروشگاه',
          isError: form.errorOf('name').isNotEmpty,
          hint: form.errorOf('name'),
          hintIcon: true,
          value: form.name,
          onChanged: form.setName,
        ),
      ),
      _kindSection(p, creditMonthly, 'اعتبار ماهانه', 'خرید این ماه، تسویه یکجا ماه بعد', [
        _limitInput(p, creditMonthly),
        _monthlyUsedInput(p),
        BaseExpand(isOpen: form.monthly.used.isNotEmpty, builder: () => _monthlyDue(p)),
      ]),
      _kindSection(p, creditInstallment, 'اعتبار اقساطی', 'خرید و بازپرداخت در چند ماه', [
        _limitInput(p, creditInstallment),
        _counts(p),
      ]),
      if (form.errorOf('kinds').isNotEmpty) _error(p, form.errorOf('kinds')),
    ];

    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          BaseSheetHeader(
            title: title,
            onBack: () => Navigator.of(context).pop(),
            backgroundColor: p.surfaceContainer,
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), 0),
                  sliver: SliverToBoxAdapter(child: columnWithGaps(space(4), fields)),
                ),
                // pushed to the bottom (margin-top: auto)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Container(
                    alignment: Alignment.bottomCenter,
                    padding: EdgeInsets.fromLTRB(space(4), space(8), space(4), space(8)),
                    child: BaseButton(
                      key: const ValueKey('credit-submit'),
                      isBlock: true,
                      isLoading: form.isSaving,
                      loading: LoadingCircleTick(isLoadingComplete: form.isSaved),
                      onPressed: _save,
                      child: Text(title),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _column(double gap, List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: space(gap)), children[i]],
        ],
      );

  Widget _error(PoolatoColors p, String text) =>
      Text(text, style: PoolatoTypography.bodySmall.copyWith(color: p.error));

  Widget _providers(PoolatoColors p) => _column(1.5, [
        Text('سرویس‌دهنده', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
        // scrolls over the form's side padding, to the sheet's edges
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final provider in creditProviders) ...[
                  if (provider != creditProviders.first) SizedBox(width: space(2)),
                  _provider(p, provider),
                ],
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Semantics(
            button: true,
            selected: _form.isCustomProvider,
            child: GestureDetector(
              key: const ValueKey('credit-provider-custom'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _form.selectProvider(customCreditProvider),
              child: Padding(
                padding: EdgeInsets.all(space(1)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BaseIcon('add', size: 16, color: p.primary),
                    SizedBox(width: space(1)),
                    Text('سرویس جدید',
                        style: PoolatoTypography.vLabelMedium.copyWith(
                            color: p.primary, fontWeight: _form.isCustomProvider ? FontWeight.w700 : null)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ]);

  Widget _provider(PoolatoColors p, CreditProvider provider) {
    final selected = provider.key == _form.providerKey;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: ValueKey('credit-provider-${provider.key}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _form.selectProvider(provider),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          // on a phone the last one in view is cut off, which hints at the rest
          width: 84,
          constraints: const BoxConstraints(minHeight: 76),
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(1)),
          decoration: BoxDecoration(
            color: selected ? p.surfaceContainerLow : p.surfaceContainer,
            border: Border.all(color: selected ? p.onSurface : p['surface-outline-variant']),
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CreditProviderLogo(providerKey: provider.key, size: 32),
              SizedBox(height: space(1.5)),
              Text(provider.name,
                  textAlign: TextAlign.center, style: PoolatoTypography.vLabelMedium.copyWith(color: p.onSurface)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(PoolatoColors p, List<Widget> children) => Container(
        padding: EdgeInsets.all(space(3.5)),
        decoration: BoxDecoration(
          border: Border.all(color: p['surface-outline-variant']),
          borderRadius: BorderRadius.circular(space(4)),
        ),
        child: columnWithGaps(space(3), children),
      );

  Widget _naming(PoolatoColors p, String title, String subtitle) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
          Text(subtitle, style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
        ],
      );

  Widget _kindSection(PoolatoColors p, String kind, String title, String subtitle, List<Widget> fields) {
    final isEnabled = _form.kindForm(kind).isEnabled;
    void toggle(bool value) => _form.toggleKind(kind, value);
    return _section(p, [
      Semantics(
        toggled: isEnabled,
        child: GestureDetector(
          key: ValueKey('credit-toggle-$kind'),
          behavior: HitTestBehavior.opaque,
          // the label switches it too
          onTap: () => toggle(!isEnabled),
          child: Row(
            children: [
              Expanded(child: _naming(p, title, subtitle)),
              SizedBox(width: space(3)),
              BaseToggle(checked: isEnabled, onChanged: toggle),
            ],
          ),
        ),
      ),
      BaseExpand(isOpen: isEnabled, builder: () => columnWithGaps(space(3), fields)),
    ]);
  }

  Widget _unit(PoolatoColors p) => Container(
        padding: EdgeInsets.symmetric(horizontal: space(2)),
        decoration: BoxDecoration(color: p['badge-background'], borderRadius: BorderRadius.circular(Radii.r2x)),
        child: Text(_form.shownCurrency,
            style: TextStyle(fontFamily: kFontFamily, fontSize: 12, height: 20 / 12, color: p.onSurfaceVariant)),
      );

  Widget _limitInput(PoolatoColors p, String kind) {
    final error = _form.errorOf('${kind}Limit');
    return BaseTextInputNew(
      name: 'credit-$kind-limit',
      label: 'سقف اعتبار',
      required: true,
      direction: TextDirection.ltr,
      keyboardType: TextInputType.number,
      placeholder: '0',
      isError: error.isNotEmpty,
      hint: error,
      hintIcon: true,
      value: _form.kindForm(kind).limit,
      onChanged: (value) => _form.setLimit(kind, value),
      append: _unit(p),
    );
  }

  Widget _monthlyUsedInput(PoolatoColors p) {
    final error = _form.errorOf('monthlyUsed');
    return BaseTextInputNew(
      name: 'credit-monthly-used',
      label: 'بدهی فعلی',
      direction: TextDirection.ltr,
      keyboardType: TextInputType.number,
      placeholder: '0',
      isError: error.isNotEmpty,
      hint: error.isNotEmpty ? error : 'اگر از قبل خرید کرده‌ای.',
      hintIcon: true,
      value: _form.monthly.used,
      onChanged: _form.setMonthlyUsed,
      append: _unit(p),
    );
  }

  // when the monthly debt is due: next month's 1st, or by its purchase date
  Widget _monthlyDue(PoolatoColors p) {
    final label = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final date = _form.monthlyDate;
    return columnWithGaps(space(3), [
      _column(1.5, [
        Text('سررسید بدهی فعلی', style: label),
        BaseTabSwitcher(
          tabs: [for (final e in creditDueOnLabels.entries) (key: e.key, label: e.value)],
          value: _form.monthlyDueOn,
          onChanged: _form.setMonthlyDueOn,
        ),
      ]),
      BaseExpand(
        isOpen: _form.isDueOnPurchaseDay,
        builder: () => BaseTextInputNew(
          name: 'creditMonthlyPurchaseDate',
          readOnly: true,
          onTap: _pickMonthlyDate,
          required: true,
          label: 'تاریخ خرید',
          placeholder: 'انتخاب کنید',
          isError: _form.errorOf('monthlyDate').isNotEmpty,
          hint: _form.errorOf('monthlyDate'),
          hintIcon: true,
          value: date.isEmpty ? '' : formatJalaaliFullDate(date),
          onChanged: (_) {},
        ),
      ),
      Text(_form.monthlyDueText, key: const ValueKey('credit-monthly-due'), style: label),
    ]);
  }

  Widget _counts(PoolatoColors p) {
    Widget chip({
      required Key key,
      required VoidCallback onTap,
      required Widget child,
      required Color border,
      Color? background,
      bool? selected,
    }) =>
        Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              height: 32,
              padding: EdgeInsets.symmetric(horizontal: space(3)),
              decoration: BoxDecoration(
                color: background,
                border: Border.all(color: border),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [child]),
            ),
          ),
        );
    final style = PoolatoTypography.vLabelMedium;

    return LabeledField(
      label: 'تعداد اقساط مجاز',
      required: true,
      child: _column(1.5, [
        Wrap(
          spacing: space(2),
          runSpacing: space(2),
          children: [
            for (final count in _form.countOptions)
              () {
                final selected = _form.installment.counts.contains(count);
                return chip(
                  key: ValueKey('credit-count-$count'),
                  selected: selected,
                  onTap: () => _form.toggleCount(count),
                  border: selected ? p.onSurface : p['surface-outline-variant'],
                  background: selected ? p.surfaceContainerLow : null,
                  child: Text('$count ماه',
                      style: style.copyWith(
                        color: selected ? p.onSurface : p.onSurfaceVariant,
                        fontWeight: selected ? FontWeight.w700 : null,
                      )),
                );
              }(),
            if (_isAddingCount)
              Container(
                width: 64,
                height: 32,
                alignment: Alignment.center,
                padding: EdgeInsets.symmetric(horizontal: space(3)),
                decoration: BoxDecoration(
                  border: Border.all(color: p.primary),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: TextField(
                  key: const ValueKey('credit-count-input'),
                  controller: _newCount,
                  focusNode: _newCountFocus,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  onSubmitted: (_) => _addCount(),
                  inputFormatters: [LengthLimitingTextInputFormatter(2)],
                  style: style.copyWith(color: p.onSurface),
                  cursorColor: p.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'ماه',
                    hintStyle: style.copyWith(color: p['input-placeholder']),
                  ),
                ),
              )
            else
              chip(
                key: const ValueKey('credit-count-add'),
                onTap: _startAddingCount,
                border: p.primary,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BaseIcon('add', size: 14, color: p.primary),
                    SizedBox(width: space(1)),
                    Text('افزودن', style: style.copyWith(color: p.primary)),
                  ],
                ),
              ),
          ],
        ),
        if (_form.errorOf('counts').isNotEmpty) _error(p, _form.errorOf('counts')),
      ]),
    );
  }
}
