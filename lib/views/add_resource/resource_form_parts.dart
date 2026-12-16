// Pieces shared by add-bank-resource and add-non-bank-resource: the sheet
// frame (full height, square, no handle, not swipeable), the boxes that sit
// next to an input and match its height, and the submit row.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/general/loading_circle_tick.dart';
import '../../components/view_component/tools/resources/balance_adjustment_modal.dart';
import '../../components/view_component/tools/resources/resource_delete_button.dart';
import '../../composables/use_resource_form.dart';
import '../../modules/event_bus/event_bus.dart' show PremiumPurchaseError;
import '../../schemas/resource_schema.dart' show SchemaValidationError;
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

/// How a resource form sheet closed (the Vue emits).
enum ResourceFormResult { added, updated, deleted }

/// `<base-bottom-sheet initialSheetSize="full" :isRounded="false"
/// :hasHandle="false" :swipeToDismiss="false">`.
Future<ResourceFormResult?> showResourceFormSheet(BuildContext context, WidgetBuilder builder) {
  return showPoolatoSheet<ResourceFormResult>(
    context,
    size: const SheetSize.full(),
    isRounded: false,
    hasHandle: false,
    swipeToDismiss: false,
    builder: builder,
  );
}

/// A box with base-text-input-new's border, radius, padding and line height,
/// so it sits at the same height as the input next to it. The zero-width
/// text keeps a box with only an icon as tall as the input's line box.
class InputSideBox extends StatelessWidget {
  const InputSideBox({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.borderColor,
    this.backgroundColor,
    this.padding,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Color? borderColor;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: padding ?? EdgeInsets.all(space(3)),
          decoration: BoxDecoration(
            color: backgroundColor,
            border: Border.all(color: borderColor ?? p['surface-outline-variant']),
            borderRadius: BorderRadius.circular(Radii.r3x),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              child,
              Text('​', style: PoolatoTypography.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}

/// The down chevron after a picker box's value (arrow-left turned in CSS).
class PickerChevron extends StatelessWidget {
  const PickerChevron({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.only(start: space(2)),
        child: RotatedBox(
          quarterTurns: 3,
          child: BaseIcon('arrow-left', size: 18, color: context.palette['input-icon']),
        ),
      );
}

/// The form body: fields at the top, the submit row pushed to the bottom
/// (`margin-top: auto`), scrolling when the keyboard leaves too little room.
class ResourceFormScaffold extends StatelessWidget {
  const ResourceFormScaffold({super.key, required this.header, required this.fields, required this.actions});

  final Widget header;
  final List<Widget> fields;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.palette.surface,
      child: Column(
        children: [
          header,
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(space(4), space(6), space(4), space(8)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < fields.length; i++) ...[
                          if (i > 0) SizedBox(height: space(5)),
                          fields[i],
                        ],
                        SizedBox(height: space(5)),
                        const Spacer(),
                        Padding(padding: EdgeInsets.only(top: space(4)), child: actions),
                      ],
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
}

/// The submit button (with the loading tick), plus the delete button when
/// editing. A changed balance of an edited wallet is confirmed first.
class ResourceFormActions extends ConsumerWidget {
  const ResourceFormActions({super.key, required this.form, required this.onSave, required this.onDeleted});

  final ResourceForm form;

  final Future<void> Function() onSave;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: BaseButton(
            key: const ValueKey('resource-submit'),
            isBlock: true,
            isLoading: form.buttonLoading,
            prependIcon: form.isEditing ? null : 'add',
            loading: LoadingCircleTick(isLoadingComplete: form.isLoadingComplete),
            onPressed: onSave,
            child: Text(form.isEditing ? 'ویرایش کیف پول' : 'افزودن کیف پول'),
          ),
        ),
        if (form.isEditing) ...[
          SizedBox(width: space(4)),
          ResourceDeleteButton(resource: form.existingResource!, onDeleted: onDeleted),
        ],
      ],
    );
  }
}

/// submitResource with useResourceForm's confirmation step: a changed balance
/// of an edited wallet opens the balance-adjustment modal, and the save runs
/// from its confirm button.
Future<void> submitResourceWithConfirmation(
  BuildContext context,
  WidgetRef ref,
  ResourceForm form,
  Map<String, dynamic> payload, {
  Future<void> Function()? afterSave,
  required VoidCallback onDone,
}) async {
  final adjustment = form.balanceAdjustmentFor(payload);
  if (adjustment == null) {
    try {
      await form.submitResource(ref, payload, afterSave: afterSave, onDone: onDone);
    } on PremiumPurchaseError {
      // the paywall is already open
    } on SchemaValidationError {
      // already shown as a toast
    }
    return;
  }
  // onDone closes the form: run it once the modal on top of it has closed
  var isDone = false;
  await showBalanceAdjustmentModal(
    context,
    adjustment,
    onConfirm: () => form.submitResource(ref, payload, afterSave: afterSave, onDone: () => isDone = true),
  );
  if (isDone) onDone();
}

/// The balance label and whether it can be typed: an edited wallet's balance
/// is corrected with a مغایرت‌گیری transaction, available from Phase 5.
String balanceLabel(ResourceForm form) => form.isEditing ? 'موجودی فعلی' : 'موجودی اولیه';
bool isBalanceEditable(ResourceForm form) => !form.isEditing || ResourceFormHooks.canAdjustBalance;
