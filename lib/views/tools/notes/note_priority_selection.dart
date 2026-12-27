// Port of views/tools/notes/note-priority-selection.vue: a labelled box with
// the priority's flag, opening a sheet to pick another.
import 'package:flutter/material.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/shared/form_fields.dart';
import '../../../constants/note.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';

// no priority is an empty flag
Widget _flag(PoolatoColors p, String priority) =>
    BaseIcon(priority == NOTE_PRIORITIES['NONE'] ? 'flag.outline' : 'flag', size: 20, color: p.notePriority(priority));

Future<String?> showNotePrioritySheet(BuildContext context, String selected) => showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (sheetContext) {
        final p = sheetContext.palette;
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(space(5), space(4), space(5), space(2)),
                child: Text('انتخاب اولویت', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(space(5), space(1), space(5), space(6)),
                child: Column(
                  spacing: space(1),
                  children: [
                    for (final priority in NOTE_PRIORITIES.values)
                      Semantics(
                        inMutuallyExclusiveGroup: true,
                        checked: selected == priority,
                        child: GestureDetector(
                          key: ValueKey('note-priority-$priority'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(sheetContext).pop(priority),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 52),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: selected == priority ? p.surfaceContainerHigh : null,
                              borderRadius: BorderRadius.circular(Radii.r3x),
                            ),
                            child: Row(
                              children: [
                                _flag(p, priority),
                                SizedBox(width: space(3)),
                                Expanded(
                                  child: Text(
                                    NOTE_PRIORITY_MAPPER[priority]!,
                                    style: PoolatoTypography.bodyMedium.copyWith(
                                      fontWeight: selected == priority ? FontWeight.w700 : null,
                                      color: p.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );

class NotePrioritySelection extends StatelessWidget {
  const NotePrioritySelection({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => LabeledField(
        label: 'اولویت',
        child: FormSelectBox(
          key: const ValueKey('note-priority'),
          horizontalPadding: 3.5,
          leading: _flag(context.palette, value),
          text: NOTE_PRIORITY_MAPPER[value] ?? '',
          onTap: () async {
            final priority = await showNotePrioritySheet(context, value);
            if (priority != null) onChanged(priority);
          },
        ),
      );
}
