// Port of components/view-component/tools/contacts/contact-form-sheet.vue: a
// full page that adds a contact or, with [existingContact], edits it. Its face
// and colour, name, phone (checked, Persian digits allowed) and note. A
// half-typed phone isn't an error yet: errors show after the first save try.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../constants/icons.dart' as icon_sets;
import '../../../../plugins/toast/toast.dart';
import '../../../../plugins/vee_validate/rules.dart';
import '../../../../stores/contacts/contacts_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/error_reporter.dart';
import '../../../../utilities/user_facing_error.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../common/base/base_sheet_header.dart';
import '../../../common/base/base_text_input_new.dart';
import '../../../general/loading_circle_tick.dart';
import '../../../shared/form_fields.dart' show sheetKeyboardInset;
import '../../../shared/icon_palette_bottom_sheet_component.dart';

/// Resolves with the added contact (contact:added), or null when closed
/// without one or after an edit.
Future<Rec?> _showContactForm(BuildContext context, {Rec? existingContact}) => showPoolatoSheet<Rec>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => ContactFormSheet(existingContact: existingContact),
    );

Future<Rec?> showAddContact(BuildContext context) => _showContactForm(context);

Future<void> showEditContact(BuildContext context, Rec contact) =>
    _showContactForm(context, existingContact: contact);

class ContactFormSheet extends ConsumerStatefulWidget {
  const ContactFormSheet({super.key, this.existingContact});

  /// When given, the sheet edits this contact instead of adding one
  final Rec? existingContact;

  @override
  ConsumerState<ContactFormSheet> createState() => _ContactFormSheetState();
}

class _ContactFormSheetState extends ConsumerState<ContactFormSheet> {
  static String _orDefault(Object? value, String fallback) => value is String && value.isNotEmpty ? value : fallback;

  bool get _isEditing => widget.existingContact != null;

  late String _name = _orDefault(widget.existingContact?['name'], '');
  late String _phone = _orDefault(widget.existingContact?['phone'], '');
  late final TextEditingController _note =
      TextEditingController(text: _orDefault(widget.existingContact?['note'], ''));
  late String _icon = _orDefault(widget.existingContact?['icon'], 'face-1');
  late String _color = _orDefault(widget.existingContact?['color'], 'honeydew');

  bool _hasTriedToSave = false;
  bool _isSaving = false;
  bool _isSaveComplete = false;

  String? get _nameError => validate(_name, 'required|min:2', 'نام');
  String? get _phoneError => validate(_phone, 'phoneNumber', 'شماره همراه');

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _openAppearance() => showIconPaletteBottomSheet(
        context,
        title: 'شخصی سازی ظاهر مخاطب',
        icons: [for (final i in icon_sets.faces) i],
        selectedIcon: _icon,
        selectedColor: _color,
        onIcon: (v) => setState(() => _icon = v),
        onColor: (v) => setState(() => _color = v),
      );

  Future<void> _saveContact() async {
    if (_isSaving) return;
    setState(() => _hasTriedToSave = true);
    if (_nameError != null || _phoneError != null) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    try {
      final values = <String, dynamic>{
        'icon': _icon,
        'color': _color,
        'name': _name.trim(),
        'phone': _phone,
        'note': _note.text,
      };
      final store = ref.read(contactsProvider.notifier);
      Rec? addedContact;
      if (_isEditing) {
        await store.editContact({...widget.existingContact!, ...values});
      } else {
        addedContact = await store.addContact(values);
      }
      if (mounted) setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop(addedContact);
    } catch (error, stack) {
      // the store already told the user about a phone that's in use
      if (!isUserFacing(error)) {
        reportError(error, stackTrace: stack, context: {'where': 'contact-form-sheet.vue'});
        toast.error('ذخیره مخاطب ناموفق بود. لطفا دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isSaveComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final nameError = _hasTriedToSave ? _nameError : null;
    final phoneError = _hasTriedToSave ? _phoneError : null;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.r3x),
          borderSide: BorderSide(color: color),
        );

    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.only(bottom: sheetKeyboardInset(context)),
      child: Column(
        children: [
          BaseSheetHeader(
            title: _isEditing ? 'ویرایش مخاطب' : 'افزودن مخاطب',
            backgroundColor: p.surfaceContainer,
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(8)),
                  sliver: SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // looks like the contact does in the lists; the pen
                        // badge marks it as editable
                        Center(
                          child: Semantics(
                            button: true,
                            label: 'تغییر آیکون و رنگ',
                            child: GestureDetector(
                              key: const ValueKey('contact-appearance'),
                              onTap: _openAppearance,
                              child: SizedBox(
                                width: 72,
                                height: 72,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 300),
                                      width: 72,
                                      height: 72,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.iconOrPrimary(_color)),
                                      child: BaseIcon(_icon, size: 40, color: const Color(0xFFFAFAFA)),
                                    ),
                                    PositionedDirectional(
                                      start: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 28,
                                        height: 28,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: p.surfaceContainer,
                                          border: Border.all(color: p.primary),
                                        ),
                                        child: BaseIcon('pen-2.outline', size: 14, color: p.primary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: space(2)),
                        Text('تغییر آیکون و رنگ',
                            textAlign: TextAlign.center,
                            style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow)),
                        SizedBox(height: space(6)),
                        BaseTextInputNew(
                          name: 'contactName',
                          label: 'نام',
                          required: true,
                          clearable: true,
                          placeholder: 'مثلا علی رضایی',
                          value: _name,
                          onChanged: (v) => setState(() => _name = v),
                          hint: nameError ?? '',
                          isError: nameError != null,
                        ),
                        SizedBox(height: space(5)),
                        BaseTextInputNew(
                          name: 'contactPhone',
                          label: 'شماره همراه',
                          direction: TextDirection.ltr,
                          keyboardType: TextInputType.phone,
                          isNumber: true,
                          supportsPersianDigits: true,
                          clearable: true,
                          placeholder: '09123456789',
                          value: _phone,
                          onChanged: (v) => setState(() => _phone = v),
                          hint: phoneError ?? '',
                          isError: phoneError != null,
                        ),
                        SizedBox(height: space(5)),
                        Text('یادداشت', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                        SizedBox(height: space(1.5)),
                        TextField(
                          key: const ValueKey('contact-note'),
                          controller: _note,
                          minLines: 3,
                          maxLines: 3,
                          style: PoolatoTypography.bodyMedium.copyWith(color: p['input-text']),
                          decoration: InputDecoration(
                            hintText: 'مثلا همکار، شماره کارت یا آدرس',
                            hintStyle: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder']),
                            contentPadding: EdgeInsets.all(space(3)),
                            enabledBorder: border(p['surface-outline-variant']),
                            focusedBorder: border(p.primary),
                          ),
                        ),
                        SizedBox(height: space(6)),
                        const Spacer(),
                        SizedBox(height: space(4)),
                        BaseButton(
                          key: const ValueKey('contact-submit'),
                          isBlock: true,
                          isLoading: _isSaving,
                          disabled: _name.trim().isEmpty,
                          loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
                          onPressed: _saveContact,
                          child: Text(_isEditing ? 'ذخیره تغییرات' : 'افزودن مخاطب'),
                        ),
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
