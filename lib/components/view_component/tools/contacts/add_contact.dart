// Ports of components/view-component/tools/contacts/add-contact.vue and
// edit-contact.vue (95% sheets): a contact's name (with its face and
// colour), phone (checked, Persian digits allowed) and note. The two share
// [ContactForm]; the edit one starts from the contact and saves over it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../constants/icons.dart' as icon_sets;
import '../../../../plugins/toast/toast.dart';
import '../../../../plugins/vee_validate/rules.dart';
import '../../../../stores/contacts/contacts_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/user_facing_error.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_text_input.dart';
import '../../../general/loading_circle_tick.dart';
import '../../../shared/title_display_component.dart';

Future<void> showAddContact(BuildContext context) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.percent(95),
      title: 'افزودن مخاطب',
      builder: (_) => const ContactForm(),
    );

Future<void> showEditContact(BuildContext context, Map<String, dynamic> contact) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.percent(95),
      title: 'ویرایش مخاطب',
      builder: (_) => ContactForm(contact: contact),
    );

class ContactForm extends ConsumerStatefulWidget {
  const ContactForm({super.key, this.contact});

  /// the contact being edited; null adds one
  final Map<String, dynamic>? contact;

  @override
  ConsumerState<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<ContactForm> {
  late String _name = '${widget.contact?['name'] ?? ''}';
  late String _phone = '${widget.contact?['phone'] ?? ''}';
  late String _note = '${widget.contact?['note'] ?? ''}';
  late String _icon = _orDefault(widget.contact?['icon'], 'face-1');
  late String _color = _orDefault(widget.contact?['color'], 'honeydew');
  bool _phoneTouched = false;
  bool _isLoading = false;
  bool _isLoadingComplete = false;

  static String _orDefault(Object? value, String fallback) => value is String && value.isNotEmpty ? value : fallback;

  String? get _phoneError => validate(_phone, 'phoneNumber', 'شماره همراه');

  Future<void> _handleSubmit() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _phoneTouched = true;
    });
    final navigator = Navigator.of(context);
    try {
      final error = validate(_name, 'required|min:2', 'نام') ?? _phoneError;
      if (error != null) throw _FormError(error);

      final values = <String, dynamic>{
        'icon': _icon,
        'color': _color,
        'name': _name,
        'phone': _phone,
        'note': _note,
      };
      final store = ref.read(contactsProvider.notifier);
      if (widget.contact == null) {
        await store.addContact(values);
      } else {
        await store.editContact({...widget.contact!, ...values});
      }
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error) {
      // the store already told the user about its own refusals
      if (error is! UserFacingError) toast.error(error is _FormError ? error.message : '$error');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  Widget _row(PoolatoColors p, String label, Widget child) => Container(
        padding: EdgeInsets.all(space(5)),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
        child: Row(
          children: [
            Text(label, softWrap: false, style: TextStyle(fontFamily: kFontFamily, color: p.textOnMain10)),
            SizedBox(width: space(4)),
            Expanded(child: child),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phoneError = _phoneTouched || _phone.isNotEmpty ? _phoneError : null;
    return ColoredBox(
      color: p.surfaceContainer,
      child: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              children: [
                TitleDisplay(
                  name: _name,
                  onName: (v) => setState(() => _name = v),
                  icon: _icon,
                  onIcon: (v) => setState(() => _icon = v),
                  color: _color,
                  onColor: (v) => setState(() => _color = v),
                  dataLabel: 'نام',
                  iconSet: [for (final i in icon_sets.faces) i],
                ),
                _row(
                  p,
                  'شماره همراه:',
                  BaseTextInput(
                    key: const ValueKey('contact-phone'),
                    value: _phone,
                    onChanged: (v) => setState(() => _phone = v),
                    placeholder: 'شماره همراه را وارد نمایید',
                    keyboardType: TextInputType.phone,
                    isNumber: true,
                    supportsPersianDigits: true,
                    hint: phoneError ?? '',
                    isError: phoneError != null,
                  ),
                ),
                _row(
                  p,
                  'یادداشت:',
                  BaseTextInput(
                    key: const ValueKey('contact-note'),
                    value: _note,
                    onChanged: (v) => setState(() => _note = v),
                    placeholder: 'یادداشت را وارد نمایید',
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
                  child: BaseButton(
                    key: const ValueKey('contact-submit'),
                    isBlock: true,
                    isLoading: _isLoading,
                    loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                    onPressed: _handleSubmit,
                    child: Text(widget.contact == null ? 'ثبت مخاطب' : _editSubmitText),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const String _editSubmitText = 'ذخیره تغییرات';
}

class _FormError implements Exception {
  const _FormError(this.message);
  final String message;
}
