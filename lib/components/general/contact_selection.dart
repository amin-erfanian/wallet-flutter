// Port of components/general/contact-selection.vue: the contacts (in the
// contacts page's order) with a search, picking one, or with [multiSelect]
// several (up to [selectionLimit]) and a tick to confirm. Closes with the
// picked contacts. The header's add button upstream calls a missing
// function (does nothing), so it is left out.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stores/contacts/contacts_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../common/base/base_bottom_sheet.dart';
import '../common/base/base_button.dart';
import '../common/base/base_icon.dart';
import '../common/base/base_text_input.dart';
import '../view_component/tools/contacts/add_contact.dart';

Future<List<Map<String, dynamic>>?> showContactSelection(
  BuildContext context, {
  String title = 'انتخاب مخاطب',
  bool multiSelect = false,
  bool showAddContact = false,
  int? selectionLimit,
  List<Map<String, dynamic>> selectedContacts = const [],
}) =>
    showPoolatoSheet<List<Map<String, dynamic>>>(
      context,
      size: const SheetSize.full(),
      title: title,
      builder: (_) => ContactSelection(
        multiSelect: multiSelect,
        showAddContact: showAddContact,
        selectionLimit: selectionLimit,
        selectedContacts: selectedContacts,
      ),
    );

class ContactSelection extends ConsumerStatefulWidget {
  const ContactSelection({
    super.key,
    this.multiSelect = false,
    this.showAddContact = false,
    this.selectionLimit,
    this.selectedContacts = const [],
  });

  final bool multiSelect;
  final bool showAddContact;
  final int? selectionLimit;
  final List<Map<String, dynamic>> selectedContacts;

  @override
  ConsumerState<ContactSelection> createState() => _ContactSelectionState();
}

class _ContactSelectionState extends ConsumerState<ContactSelection> {
  late final List<Object?> _selectedIds = [for (final c in widget.selectedContacts) c['id']];
  String _searchTerm = '';
  // the term the list is filtered by, half a second after typing stops
  String _appliedTerm = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _handleSearchInput(String value) {
    setState(() {
      _searchTerm = value;
      if (value.isEmpty) _appliedTerm = '';
    });
    _debounce?.cancel();
    if (value.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _appliedTerm = value);
    });
  }

  void _handleContactClick(Map<String, dynamic> contact) {
    if (!widget.multiSelect) {
      // Single select mode - closes with it right away
      Navigator.of(context).pop([contact]);
      return;
    }
    setState(() {
      if (_selectedIds.contains(contact['id'])) {
        _selectedIds.remove(contact['id']);
      } else if (widget.selectionLimit == null || _selectedIds.length < widget.selectionLimit!) {
        _selectedIds.add(contact['id']);
      }
    });
  }

  void _confirmSelection(List<Map<String, dynamic>> contacts) {
    if (_selectedIds.isEmpty) return;
    Navigator.of(context).pop([for (final c in contacts) if (_selectedIds.contains(c['id'])) c]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final contacts = ref.watch(sortedContactsProvider);
    final searched = _appliedTerm.isEmpty
        ? contacts
        : [
            for (final c in contacts)
              if ('${c['name'] ?? ''}'.contains(_appliedTerm) ||
                  (c['phone'] is String && (c['phone'] as String).contains(_appliedTerm)))
                c,
          ];

    final addButton = BaseButton(
      key: const ValueKey('contact-selection-add'),
      isBlock: true,
      backgroundColor: p.secondary,
      onPressed: () => showAddContact(context),
      child: const Text('افزودن مخاطب جدید'),
    );

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          if (contacts.isNotEmpty) ...[
            Padding(
              padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(8)),
              child: BaseTextInput(
                value: _searchTerm,
                onChanged: _handleSearchInput,
                placeholder: 'جستجو',
                prependIcon: 'search',
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: searched.length,
                separatorBuilder: (_, _) => SizedBox(height: space(2)),
                itemBuilder: (context, i) {
                  final contact = searched[i];
                  final isSelected = _selectedIds.contains(contact['id']);
                  return GestureDetector(
                    key: ValueKey('contact-selection-${contact['id']}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _handleContactClick(contact),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(6)),
                      decoration: BoxDecoration(
                        color: p.surfaceContainer,
                        border: Border.all(width: 2, color: isSelected ? p.secondary : Colors.transparent),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(contact['color'] as String?)),
                            child: BaseIcon('${contact['icon']}', size: 20, color: p['text-on-minor-10']),
                          ),
                          SizedBox(width: space(2)),
                          Expanded(
                            child: Text('${contact['name'] ?? ''}',
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: PoolatoTypography.titleSmall.copyWith(color: p['text-on-main-10'])),
                          ),
                          if (!widget.multiSelect)
                            const BaseIcon('arrow-left', size: 20, color: Color(0xFF999999)),
                          // Selection indicator for multi-select
                          if (widget.multiSelect && isSelected)
                            Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: p.secondary),
                              child: const BaseIcon('tick', size: 16, color: Color(0xFFFAFAFA)),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ] else
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('هیچ مخاطبی ندارید!', style: TextStyle(fontFamily: kFontFamily, color: p['text-on-main-20'])),
                    Text('لطفا برای ادامه حداقل یک مخاطب ایجاد کنید',
                        style: TextStyle(fontFamily: kFontFamily, color: p['text-on-main-20'])),
                  ],
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(space(6), space(3), space(6), space(8)),
            child: widget.multiSelect
                ? Row(
                    children: [
                      Semantics(
                        button: true,
                        enabled: _selectedIds.isNotEmpty,
                        child: GestureDetector(
                          key: const ValueKey('contact-selection-confirm'),
                          onTap: () => _confirmSelection(contacts),
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: _selectedIds.isEmpty ? 0.5 : 1,
                            child: Container(
                              width: 56,
                              height: 56,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: p.primary),
                              child: const BaseIcon('tick', size: 24, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                      if (widget.showAddContact) ...[SizedBox(width: space(6)), Expanded(child: addButton)],
                    ],
                  )
                : widget.showAddContact
                    ? addButton
                    : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
