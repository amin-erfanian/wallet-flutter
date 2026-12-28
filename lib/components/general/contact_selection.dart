// Port of components/general/contact-selection.vue: a 95% sheet that picks
// one or more contacts, like the bank picker: a search (name, or phone with
// Persian digits too), an optional "new contact" row, outlined rows with a
// check, and تایید (n). Closes with the picked contacts, in the contacts
// page's order; an earlier pick can also be cleared (an empty list).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stores/contacts/contacts_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/js_values.dart';
import '../../utilities/persian_to_english_digits_utilities.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input_new.dart';
import '../view_component/tools/contacts/contact_form_sheet.dart' as contact_form;

/// [showAddContact] is for forms; a filter has no use for a contact without
/// any records.
Future<List<Rec>?> showContactSelection(
  BuildContext context, {
  String title = 'انتخاب مخاطب',
  bool showAddContact = false,
  List<Rec> selectedContacts = const [],
}) =>
    showPoolatoSheet<List<Rec>>(
      context,
      size: const SheetSize.percent(95),
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => ContactSelection(
        title: title,
        showAddContact: showAddContact,
        selectedContacts: selectedContacts,
      ),
    );

class ContactSelection extends ConsumerStatefulWidget {
  const ContactSelection({
    super.key,
    this.title = 'انتخاب مخاطب',
    this.showAddContact = false,
    this.selectedContacts = const [],
  });

  final String title;
  final bool showAddContact;
  final List<Rec> selectedContacts;

  @override
  ConsumerState<ContactSelection> createState() => _ContactSelectionState();
}

class _ContactSelectionState extends ConsumerState<ContactSelection> {
  late final List<Object?> _selectedIds = [for (final c in widget.selectedContacts) c['id']];
  String _searchTerm = '';

  bool _isSelected(Rec contact) => _selectedIds.contains(contact['id']);

  void _toggleContact(Rec contact) => setState(() {
        if (!_selectedIds.remove(contact['id'])) _selectedIds.add(contact['id']);
      });

  Future<void> _addContact() async {
    final contact = await contact_form.showAddContact(context);
    if (contact == null || !mounted) return;
    setState(() => _searchTerm = '');
    if (!_isSelected(contact)) _toggleContact(contact);
  }

  // an earlier pick can also be cleared
  bool get _canConfirm => _selectedIds.isNotEmpty || widget.selectedContacts.isNotEmpty;

  void _confirmSelection(List<Rec> contacts) =>
      Navigator.of(context).pop([for (final c in contacts) if (_isSelected(c)) c]);

  List<Rec> _search(List<Rec> contacts) {
    final query = _searchTerm.trim();
    if (query.isEmpty) return contacts;
    final phoneQuery = persianToEnglishDigits(query);
    return [
      for (final c in contacts)
        if ('${c['name'] ?? ''}'.contains(query) || '${c['phone'] ?? ''}'.contains(phoneQuery)) c,
    ];
  }

  Widget _row({
    required Key key,
    required VoidCallback onTap,
    required Color background,
    required Color border,
    required List<Widget> children,
    bool? toggled,
  }) =>
      Semantics(
        button: true,
        toggled: toggled,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.ease,
            constraints: const BoxConstraints(minHeight: 56),
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
            decoration: BoxDecoration(
              color: background,
              border: Border.all(color: border),
              borderRadius: BorderRadius.circular(Radii.r3x),
            ),
            child: Row(children: children),
          ),
        ),
      );

  Widget _contact(PoolatoColors p, Rec contact) {
    final checked = _isSelected(contact);
    return _row(
      key: ValueKey('contact-selection-${contact['id']}'),
      onTap: () => _toggleContact(contact),
      background: checked ? p['primary-container'] : Colors.transparent,
      border: checked ? p.primary : p['surface-outline-variant'],
      toggled: checked,
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(contact['color'] as String?)),
          child: BaseIcon('${contact['icon']}', size: 22, color: const Color(0xFFFAFAFA)),
        ),
        SizedBox(width: space(3)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${contact['name'] ?? ''}',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface),
              ),
              if (jsTruthy(contact['phone']))
                Text('${contact['phone']}',
                    style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
            ],
          ),
        ),
        SizedBox(width: space(3)),
        // an empty circle until picked
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: checked ? p.primary : null,
            border: Border.all(color: checked ? p.primary : p['surface-outline-variant'], width: 2),
          ),
          // --palette-on-primary isn't defined upstream, so the tick inherits on-surface
          child: BaseIcon('tick', size: 14, color: checked ? p.onSurface : Colors.transparent),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final contacts = ref.watch(sortedContactsProvider);
    final searched = _search(contacts);
    final emptyStyle = PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant);

    return Container(
      color: p.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(space(5), space(6), space(5), space(4)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                if (contacts.isNotEmpty) ...[
                  SizedBox(height: space(4)),
                  BaseTextInputNew(
                    name: 'contact-search',
                    value: _searchTerm,
                    placeholder: 'جستجوی نام یا شماره',
                    prependIcon: 'search.outline',
                    clearable: true,
                    onChanged: (v) => setState(() => _searchTerm = v),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: contacts.isEmpty
                ? Padding(
                    padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(5)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('هنوز مخاطبی ندارید.', textAlign: TextAlign.center, style: emptyStyle),
                        if (widget.showAddContact) ...[
                          SizedBox(height: space(5)),
                          BaseButton(
                            key: const ValueKey('contact-selection-add'),
                            isBlock: true,
                            onPressed: _addContact,
                            child: const Text('افزودن مخاطب جدید'),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.symmetric(horizontal: space(5)),
                    children: [
                      // dashed upstream, solid here
                      if (widget.showAddContact) ...[
                        _row(
                          key: const ValueKey('contact-selection-add'),
                          onTap: _addContact,
                          background: Colors.transparent,
                          border: p.primary,
                          children: [
                            SizedBox(
                              width: 36,
                              height: 36,
                              child: Center(child: BaseIcon('add', size: 22, color: p.primary)),
                            ),
                            SizedBox(width: space(3)),
                            Text('افزودن مخاطب جدید',
                                style: PoolatoTypography.vLabelLarge.copyWith(color: p.primary)),
                          ],
                        ),
                        SizedBox(height: space(4)),
                      ],
                      for (var i = 0; i < searched.length; i++) ...[
                        if (i > 0) SizedBox(height: space(2)),
                        _contact(p, searched[i]),
                      ],
                      if (searched.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: space(6)),
                          child: Text('مخاطبی پیدا نشد', textAlign: TextAlign.center, style: emptyStyle),
                        ),
                    ],
                  ),
          ),
          if (contacts.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(space(5), space(3), space(5), space(8)),
              child: BaseButton(
                key: const ValueKey('contact-selection-confirm'),
                isBlock: true,
                disabled: !_canConfirm,
                onPressed: () => _confirmSelection(contacts),
                child: Text(_selectedIds.isNotEmpty ? 'تایید (${_selectedIds.length})' : 'تایید'),
              ),
            ),
        ],
      ),
    );
  }
}
